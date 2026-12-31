# AWS deployment guide

To practise without an AWS account, see [LOCALSTACK.md](LOCALSTACK.md).

```
git push to main
   -> GitHub Actions: run tests
   -> SSH to EC2: back up MySQL to S3, update the code, restart the app
   -> check that the public site responds

Browser -> Nginx (port 80) -> Gunicorn -> Flask -> MySQL (same server)
```

Merge the deployment files into `main` before you start. The deploy job is
skipped until step 6, so merging is safe.

## 1. Create the S3 bucket

S3 > **Create bucket**. Choose a unique name and keep **Block all public access** on.

## 2. Create the IAM role

1. IAM > **Policies** > **Create policy** > **JSON**. Paste `deploy/iam-policy.json`
   and replace `YOUR_BUCKET_NAME`. Name it `library-app-backup`.
2. IAM > **Roles** > **Create role** > **AWS service** > **EC2**. Attach that policy.
   Name the role `library-app-ec2`.

The role lets the server upload backups without any AWS keys being stored.
It can't read or delete them.

If your account can't create roles, ask your instructor which existing role to use.

## 3. Launch the EC2 instance

- Image: **Ubuntu Server 24.04 LTS**
- Type: `t3.micro`, or whichever type your account marks as free-tier eligible
- Key pair: create one and download the `.pem` file. Never commit it.
- Security group: allow **HTTP (80)** and **SSH (22)** from anywhere
- Advanced details > IAM instance profile: `library-app-ec2`

SSH is open to anywhere because GitHub's runners don't have a fixed IP address.
Ubuntu's EC2 image accepts only SSH keys, not passwords.

The public IP changes if you stop and start the instance. Either update the
`EC2_HOST` secret afterwards or attach an Elastic IP. AWS may charge for public
IP addresses and running instances, so check your credits.

## 4. Set up the server

Select the instance > **Connect** > **EC2 Instance Connect**, then run:

```bash
sudo install -d -o ubuntu -g ubuntu /opt/library-app
git clone https://github.com/krishlohana/library-app /opt/library-app
cd /opt/library-app
bash deploy/setup.sh YOUR_BUCKET_NAME
```

This installs everything, generates a new database password on the server,
uploads a first backup and starts the site. Open `http://YOUR_PUBLIC_IP` to check it.
Copy the `library-app ssh-ed25519 ...` line it prints at the end.

## 5. Add the GitHub secrets

Repository **Settings** > **Secrets and variables** > **Actions** > **Secrets**:

| Secret | Value |
|---|---|
| `EC2_HOST` | The instance's public IP address |
| `EC2_SSH_KEY` | The whole `.pem` file, including the BEGIN and END lines |
| `EC2_HOST_KEY` | The line printed by `setup.sh` |

## 6. Turn on deployment

On the same page, open the **Variables** tab and set `DEPLOY_TARGET` to `aws`.

## 7. Test the pipeline

Change some visible text, such as the heading in `templates/index.html`, and push it
to `main`. Check that the test and deploy jobs pass in the **Actions** tab, the site shows the
change, and the bucket has a new file under `backups/`.

Good screenshots for the report: the passing workflow, the site before and after,
the S3 backups, the EC2 instance, the IAM role, and the secret names.

## If something fails

| Problem | Check |
|---|---|
| Deploy job is skipped | `DEPLOY_TARGET` is a variable, not a secret, and is exactly `aws` |
| SSH times out | Instance is running, `EC2_HOST` is current, port 22 is open |
| `Permission denied (publickey)` | `EC2_SSH_KEY` holds the whole `.pem` file |
| `Host key verification failed` | `EC2_HOST_KEY` matches the line from `setup.sh` |
| Backup says `Unable to locate credentials` | The IAM role is attached to the instance |
| Backup says `AccessDenied` | The bucket name in the IAM policy is correct |
| Site shows 502 | On the server: `sudo journalctl -u library-app -n 50` |

## After the course

Terminate the instance, release any Elastic IP, and empty and delete the bucket,
so they stop costing money.
