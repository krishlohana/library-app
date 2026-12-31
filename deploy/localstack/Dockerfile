# Stands in for the Ubuntu 24.04 AMI. LocalStack runs EC2 instances as Docker
# containers, so this adds the parts of a real server that the base image lacks.
FROM ubuntu:24.04
RUN apt-get update -q \
 && DEBIAN_FRONTEND=noninteractive apt-get install -yq --no-install-recommends \
      ca-certificates curl git iproute2 openssh-server openssl sudo systemctl tini unzip \
 && curl -fsS https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip -o /tmp/aws.zip \
 && unzip -q /tmp/aws.zip -d /tmp && /tmp/aws/install && rm -rf /tmp/aws* \
 && sed -i '1s|python3$|python3 -Wignore|' /usr/bin/systemctl \
 && mkdir -p /run/sshd \
 && echo "ubuntu ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ubuntu
ENTRYPOINT ["tini", "--"]
CMD ["sleep", "infinity"]
