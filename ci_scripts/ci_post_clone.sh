#!/bin/sh
# Xcode Cloud clones the repo without the gitignored Secrets.plist.
# Copy the checked-in template so the Humidor target can bundle the resource.
set -eu

ROOT="${CI_PRIMARY_REPOSITORY_PATH:-}"
if [ -z "$ROOT" ]; then
  ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
fi

exec "$ROOT/Scripts/ensure_secrets_plist.sh"
