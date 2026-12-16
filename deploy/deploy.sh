#!/usr/bin/env bash
# Deploy the current main to production (ARC-73). Run on the server from anywhere:
#   /srv/archivum/app/deploy/deploy.sh [git ref]
# Builds the new image while the old version keeps serving, runs migrations, then swaps
# containers. If the build or a migration fails, the old version keeps serving.
set -euo pipefail

# In braces: bash reads a script as it runs, and the checkout below may rewrite this file.
{
cd "$(dirname "$0")"
ref="${1:-origin/main}"

git fetch --quiet origin
git checkout --quiet --detach "$ref"
SENTRY_RELEASE="$(git rev-parse HEAD)"
export SENTRY_RELEASE

compose=(docker compose -f compose.prod.yaml)

"${compose[@]}" build app
"${compose[@]}" up -d --wait db
"${compose[@]}" run --rm app python manage.py migrate --noinput
"${compose[@]}" up -d --wait --remove-orphans
docker image prune -f >/dev/null

echo "Deployed ${SENTRY_RELEASE}"
exit
}
