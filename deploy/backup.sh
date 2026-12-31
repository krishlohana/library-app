#!/usr/bin/env bash
# Uploads a compressed database dump to S3, using the instance's IAM role.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$PATH:/snap/bin"

bucket="$(sed -n 's/^S3_BUCKET=//p' .env)"
file="$(mktemp)"
trap 'rm -f "$file"' EXIT

sudo mysqldump --single-transaction library_db | gzip > "$file"
aws s3 cp --only-show-errors "$file" "s3://$bucket/backups/library_db-$(date -u +%Y%m%dT%H%M%SZ).sql.gz"
echo "Backup uploaded to s3://$bucket/backups/"
