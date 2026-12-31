#!/usr/bin/env bash
# Runs on the EC2 server for every deployment. Any failed step stops it.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== Backing up the database to S3"
bash deploy/backup.sh

echo "== Installing dependencies"
[[ -d venv ]] || python3 -m venv venv
venv/bin/pip install -q --disable-pip-version-check -r requirements.txt

echo "== Creating any missing tables"
venv/bin/python -c "from app import create_app; create_app()"

echo "== Restarting the app"
sudo systemctl restart library-app

# The home page reads from MySQL, so this checks Nginx, the app and the database
if ! curl -fsS -o /dev/null --retry 10 --retry-delay 2 --retry-all-errors http://127.0.0.1/; then
  sudo journalctl -u library-app -n 30 --no-pager
  exit 1
fi
echo "Deployed $(git rev-parse --short HEAD)"
