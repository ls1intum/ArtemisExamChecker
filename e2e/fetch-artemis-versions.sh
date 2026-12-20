#!/bin/bash
# Writes the PostgreSQL version that Artemis uses on develop to e2e/.env, which docker compose reads for
# deployment/docker/postgres.yml of ls1intum/Artemis.
set -euo pipefail

target="$(dirname "$0")/.env"
versions="$(curl -fsSL https://raw.githubusercontent.com/ls1intum/Artemis/develop/.env | grep -E '^POSTGRES_(VERSION|IMAGE_VARIANT)=')"
if [ "$(printf '%s\n' "$versions" | wc -l | tr -d ' ')" -ne 2 ]; then
    echo "error: The Artemis .env no longer defines POSTGRES_VERSION and POSTGRES_IMAGE_VARIANT." >&2
    exit 1
fi
printf '%s\n' "$versions" > "$target"
cat "$target"
