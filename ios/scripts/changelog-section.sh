#!/bin/bash
# Prints the CHANGELOG.md section of one version (without its heading). Usage: changelog-section.sh <version>
set -euo pipefail
version="${1:?usage: changelog-section.sh <version>}"
file="$(dirname "$0")/../CHANGELOG.md"
out="$(awk -v v="$version" '
  /^## / { if (on) exit; on = ($2 == "[" v "]" || $2 == v) ; next }
  on { print }
' "$file")"
if [ -z "$(printf '%s' "$out" | tr -d '[:space:]')" ]; then
  echo "No changelog section for version ${version}" >&2
  exit 1
fi
printf '%s\n' "$out"
