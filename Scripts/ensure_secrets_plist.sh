#!/bin/sh
# Create a placeholder Secrets.plist when the gitignored local file is absent.
# Never overwrite an existing Secrets.plist, and never print its contents.
set -eu

ROOT="${SRCROOT:-}"
if [ -z "$ROOT" ]; then
  ROOT="${CI_PRIMARY_REPOSITORY_PATH:-}"
fi
if [ -z "$ROOT" ]; then
  ROOT="$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)"
fi

SECRETS="$ROOT/Humidor/Config/Secrets.plist"
EXAMPLE="$ROOT/Humidor/Config/Secrets.example.plist"

if [ -f "$SECRETS" ]; then
  echo "Secrets.plist already present; leaving it unchanged."
  exit 0
fi

if [ ! -f "$EXAMPLE" ]; then
  echo "error: $EXAMPLE is missing, so a placeholder Secrets.plist cannot be created." >&2
  exit 1
fi

cp "$EXAMPLE" "$SECRETS"
echo "Created placeholder Secrets.plist from Secrets.example.plist."
