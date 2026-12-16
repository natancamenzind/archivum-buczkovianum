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

"${compose[@]}" run --rm --no-deps -T -v "$dir:/backups:ro" app python -c '
import os, sys, boto3
name = sys.argv[1]
boto3.client("s3").upload_file(
    f"/backups/{name}", os.environ["AWS_STORAGE_BUCKET_NAME"], f"backups/production/{name}"
)
' "$name"

find "$dir" -name 'archivum-*.dump' -mtime +14 -delete
echo "Backed up $name"
