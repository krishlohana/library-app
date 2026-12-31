#!/usr/bin/env bash
# Creates the S3 bucket, IAM role and EC2 instance in LocalStack, then deploys
# the pushed commit with the same scripts that are used on real AWS.
# Works in GitHub Actions and in a Codespace. Needs Docker and:
#   LOCALSTACK_AUTH_TOKEN  from https://app.localstack.cloud
set -euo pipefail
cd "$(dirname "$0")/../.."

: "${LOCALSTACK_AUTH_TOKEN:?Set LOCALSTACK_AUTH_TOKEN first}"
export LOCALSTACK_AUTH_TOKEN
commit="${GITHUB_SHA:-$(git rev-parse HEAD)}"
repo="https://github.com/${GITHUB_REPOSITORY:-krishlohana/library-app}"
bucket=library-app-backups
image=localstack-ec2/library-ubuntu:ami-000001
work="$(mktemp -d)"

# Runs the AWS CLI inside the LocalStack container. The credentials are dummies.
aws_local() {
  docker exec -e AWS_ENDPOINT_URL=http://127.0.0.1:4566 -e AWS_DEFAULT_REGION=us-east-1 \
    -e AWS_ACCESS_KEY_ID=test -e AWS_SECRET_ACCESS_KEY=test localstack-main aws "$@"
}
# Instances also join a second network for their VPC, so ask for the default one
container_ip() { docker inspect -f '{{.NetworkSettings.Networks.bridge.IPAddress}}' "$1"; }

echo "== Starting LocalStack"
docker build -q -t "$image" deploy/localstack
# Remove what an earlier run of this script left behind
docker ps -aq --filter "name=^localstack-ec2." | xargs -r docker rm -f > /dev/null
docker rm -f localstack-main > /dev/null 2>&1 || true
docker pull -q localstack/localstack:latest
docker run -d --name localstack-main \
  -p 127.0.0.1:4566:4566 \
  -v /var/run/docker.sock:/var/run/docker.sock \
  -e LOCALSTACK_AUTH_TOKEN -e ENFORCE_IAM=1 -e EC2_DOWNLOAD_DEFAULT_IMAGES=0 \
  localstack/localstack:latest > /dev/null
for attempt in {1..60}; do
  aws_local s3 ls > /dev/null 2>&1 && break
  if [[ "$attempt" == 60 || "$(docker inspect -f '{{.State.Running}}' localstack-main)" != true ]]; then
    docker logs --tail 40 localstack-main
    echo "LocalStack did not start. Check the token and plan in the log above." >&2
    exit 1
  fi
  sleep 2
done

echo "== Creating the S3 bucket and IAM role"
aws_local s3 mb "s3://$bucket"
aws_local iam create-role --role-name library-app-ec2 --query Role.Arn --output text \
  --assume-role-policy-document '{"Version":"2012-10-17","Statement":[{"Effect":"Allow","Principal":{"Service":"ec2.amazonaws.com"},"Action":"sts:AssumeRole"}]}'
aws_local iam put-role-policy --role-name library-app-ec2 --policy-name library-app-backup \
  --policy-document "$(sed "s/YOUR_BUCKET_NAME/$bucket/" deploy/iam-policy.json)"
aws_local iam create-instance-profile --instance-profile-name library-app-ec2 > /dev/null
aws_local iam add-role-to-instance-profile --instance-profile-name library-app-ec2 --role-name library-app-ec2

echo "== Launching the EC2 instance"
# SSH refuses keys that others can read, and Codespaces ignores umask in /tmp
install -m 600 /dev/null "$work/key.pem"
aws_local ec2 create-key-pair --key-name library-app --query KeyMaterial --output text > "$work/key.pem"
for port in 22 80; do
  aws_local ec2 authorize-security-group-ingress --group-name default \
    --protocol tcp --port "$port" --cidr 0.0.0.0/0 > /dev/null
done
instance="$(aws_local ec2 run-instances --image-id "${image##*:}" --instance-type t3.micro \
  --key-name library-app --iam-instance-profile Name=library-app-ec2 \
  --query 'Instances[0].InstanceId' --output text)"
aws_local ec2 wait instance-running --instance-ids "$instance"
ip="$(container_ip "localstack-ec2.$instance")"
echo "$instance is running at $ip"

on_server() {
  local user="$1"; shift
  ssh -i "$work/key.pem" -o BatchMode=yes -o ConnectTimeout=5 -o LogLevel=ERROR \
    -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile="$work/known_hosts" "$user@$ip" "$@"
}
for attempt in {1..30}; do
  on_server root true 2> "$work/ssh.log" && break
  [[ "$attempt" == 30 ]] && { cat "$work/ssh.log" >&2; exit 1; }
  sleep 2
done
# LocalStack gives the key to root. Real Ubuntu instances use the ubuntu user.
# The AWS CLI on the server also has to call LocalStack instead of AWS.
on_server root bash -s <<REMOTE
set -e
install -d -o ubuntu -g ubuntu -m 700 /home/ubuntu/.ssh /home/ubuntu/.aws
install -o ubuntu -g ubuntu -m 600 /root/.ssh/authorized_keys /home/ubuntu/.ssh/
cat > /home/ubuntu/.aws/config <<CONFIG
[default]
region = us-east-1
endpoint_url = http://$(container_ip localstack-main):4566
s3 =
  addressing_style = path
CONFIG
install -d -o ubuntu -g ubuntu /opt/library-app
REMOTE

echo "== Setting up the server over SSH"
# tini cleans up finished processes, which systemd does on a real server.
# Without it, the MySQL installer waits forever.
on_server ubuntu "git clone -q $repo /opt/library-app && cd /opt/library-app \
  && git fetch -q origin $commit && git checkout -q --detach $commit && tini -s -- bash deploy/setup.sh $bucket" \
  > "$work/setup.log" 2>&1 || { cat "$work/setup.log"; exit 1; }
sed -n '/== Creating the database/,$p' "$work/setup.log"

echo "== Checking the site"
curl -fsS "http://$ip/health"
curl -fsS -o /dev/null -d "title=Operating System Concepts&author=Silberschatz&year=2018" "http://$ip/add"

echo "== Deploying again, as a later push would"
on_server ubuntu "cd /opt/library-app && tini -s -- bash deploy/deploy.sh"
curl -fsS "http://$ip/" | grep -q "Operating System Concepts"
echo "The book is still there after the second deployment."

echo "== Checking that the IAM role can't delete backups"
backup="$(aws_local s3api list-objects-v2 --bucket "$bucket" --query 'Contents[0].Key' --output text)"
if on_server ubuntu "aws s3 rm s3://$bucket/$backup" > "$work/iam.log" 2>&1; then
  echo "The role was able to delete a backup." >&2
  exit 1
fi
grep AccessDenied "$work/iam.log" || { cat "$work/iam.log" >&2; exit 1; }

echo "== Result"
aws_local ec2 describe-instances --instance-ids "$instance" --output table \
  --query 'Reservations[].Instances[].{Id:InstanceId,Type:InstanceType,State:State.Name,Role:IamInstanceProfile.Arn}'
aws_local s3 ls "s3://$bucket/backups/"
port="$(docker port "localstack-ec2.$instance" 80/tcp | head -1 | sed 's/.*://')"
echo "Site: http://localhost:$port"
if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
  echo "url=http://localhost:$port" >> "$GITHUB_OUTPUT"
fi
