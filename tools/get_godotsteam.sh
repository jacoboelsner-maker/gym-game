#!/usr/bin/env bash
# Downloads the GodotSteam add-on (the free plugin that lets Godot talk to
# Steam) into addons/godotsteam/. The builds run this automatically; it is
# not stored in the repo. Without it the game still works, it just uses
# "type the host's address" co-op instead of Steam friend invites.
set -euo pipefail
VERSION="${GODOTSTEAM_VERSION:-4.24}"
URL="https://codeberg.org/godotsteam/godotsteam/releases/download/v${VERSION}-gde/godotsteam-${VERSION}-gdextension-plugin-4.4.zip"
cd "$(dirname "$0")/.."
if [ -f addons/godotsteam/godotsteam.gdextension ]; then
  echo "GodotSteam already here"; exit 0
fi
tmp="$(mktemp -d)"
for attempt in 1 2 3; do
  if curl -fsSL --retry 2 -o "$tmp/gs.zip" "$URL"; then break; fi
  echo "download attempt $attempt failed"; sleep $((attempt * 5))
  [ "$attempt" = 3 ] && exit 1
done
unzip -q "$tmp/gs.zip" -d "$tmp/x"
src="$(dirname "$(find "$tmp/x" -name godotsteam.gdextension | head -1)")"
mkdir -p addons
rm -rf addons/godotsteam
cp -r "$src" addons/godotsteam
echo "GodotSteam ${VERSION} installed:"; ls addons/godotsteam
