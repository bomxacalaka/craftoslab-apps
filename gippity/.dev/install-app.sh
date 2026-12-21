#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 1 || ! -d $1 ]]; then
    echo "Usage: $0 MINECRAFT_PROFILE_DIRECTORY" >&2
    exit 2
fi
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
destination="$1/cc-apps/apps/gippity"
mkdir -p -- "$destination"
install -m 644 -- "$project/main.lua" "$project/icon.png" "$destination/"
install -m 644 -- "$project/cc-appstore.json" "$destination/app.json"
echo "Installed Gippity at $destination"
