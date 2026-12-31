#!/usr/bin/env bash
# One-time setup for a new Ubuntu 24.04 EC2 instance. Safe to run again.
# Usage, as the ubuntu user: bash deploy/setup.sh YOUR_BUCKET_NAME
set -euo pipefail
cd "$(dirname "$0")/.."

bucket="${1:?Usage: bash deploy/setup.sh YOUR_BUCKET_NAME}"
if [[ "$PWD" != /opt/library-app ]]; then
  echo "Clone the repository to /opt/library-app first." >&2
  exit 1
fi

echo "== Installing packages"
sudo apt-get update -q
sudo DEBIAN_FRONTEND=noninteractive apt-get install -yq python3-venv mysql-server nginx curl
if ! command -v aws > /dev/null && [[ ! -x /snap/bin/aws ]]; then
  sudo snap install aws-cli --classic
fi

echo "== Creating the database"
# The password is generated here and never leaves the server
if [[ ! -f .env ]]; then
  password="$(openssl rand -hex 24)"
  (umask 077; echo "DATABASE_URL=mysql+pymysql://library_user:$password@localhost/library_db" > .env)
fi
password="$(sed -n 's|^DATABASE_URL=.*library_user:\(.*\)@localhost/.*|\1|p' .env)"
sudo systemctl start mysql
sudo mysql <<SQL
CREATE DATABASE IF NOT EXISTS library_db CHARACTER SET utf8mb4;
CREATE USER IF NOT EXISTS 'library_user'@'localhost';
ALTER USER 'library_user'@'localhost' IDENTIFIED BY '$password';
GRANT ALL PRIVILEGES ON library_db.* TO 'library_user'@'localhost';
SQL
sed -i '/^S3_BUCKET=/d' .env
echo "S3_BUCKET=$bucket" >> .env

echo "== Configuring the services"
sudo cp deploy/library-app.service /etc/systemd/system/
sudo cp deploy/nginx.conf /etc/nginx/sites-available/library-app
sudo ln -sf /etc/nginx/sites-available/library-app /etc/nginx/sites-enabled/library-app
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t
sudo systemctl daemon-reload
sudo systemctl enable mysql nginx library-app
sudo systemctl reload-or-restart nginx

bash deploy/deploy.sh

echo
echo "Setup finished. Save this whole line as the EC2_HOST_KEY secret on GitHub:"
echo "library-app $(cut -d' ' -f1,2 /etc/ssh/ssh_host_ed25519_key.pub)"
