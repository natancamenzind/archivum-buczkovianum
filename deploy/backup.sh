#!/usr/bin/env bash
# Daily database backup (ARC-73), run by cron on the server. Media are already in S3, so the
# database is all there is to back up. The dump stays on the server for 14 days and a copy goes
# to the media bucket under backups/production/, with the app's own S3 credentials.
# Restore: pg_restore --clean --if-exists -U archivum -d archivum < <dump>
set -euo pipefail
# Dumps hold password hashes: only the owner reads them.
umask 077

cd "$(dirname "$0")"
dir=/srv/archivum/backups
name="archivum-$(date -u +%Y%m%dT%H%M%SZ).dump"
compose=(docker compose -f compose.prod.yaml)

mkdir -p "$dir"
"${compose[@]}" exec -T db pg_dump -U archivum -d archivum --format=custom >"$dir/$name"

# The dump goes in on stdin: the app container runs as another user, which may not read the
# owner-only file from a mounted directory (ARC-75).
"${compose[@]}" run --rm --no-deps -T app python -c '
import os, sys, boto3
s3 = boto3.client(
    "s3",
    region_name=os.environ.get("AWS_S3_REGION_NAME") or None,
    endpoint_url=os.environ.get("AWS_S3_ENDPOINT_URL") or None,
)
s3.upload_fileobj(
    sys.stdin.buffer, os.environ["AWS_STORAGE_BUCKET_NAME"], f"backups/production/{sys.argv[1]}"
)
' "$name" <"$dir/$name"

find "$dir" -name 'archivum-*.dump' -mtime +14 -delete
echo "Backed up $name"
