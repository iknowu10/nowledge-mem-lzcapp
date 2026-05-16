#!/bin/bash
# Upgrade Nowledge Mem lzc-app to a new .deb version.
#
# Usage:
#   ./upgrade.sh <new-deb-path> [revision-suffix]
#
# Example:
#   ./upgrade.sh ~/Downloads/Nowledge\ Mem_0.9.0_amd64.deb
#   ./upgrade.sh ~/Downloads/Nowledge\ Mem_0.9.0_amd64.deb r2   # for hotfix re-roll

set -euo pipefail
cd "$(dirname "$0")"

DEB="${1:?usage: $0 <new-deb-path> [revision-suffix]}"
REV="${2:-}"

[ -f "$DEB" ] || { echo "deb not found: $DEB" >&2; exit 1; }

# Extract version from filename (Nowledge Mem_X.Y.Z_amd64.deb)
VER=$(basename "$DEB" | sed -E 's/.*_([0-9.]+)_.*\.deb/\1/')
[ -n "$REV" ] && VER="${VER}-${REV}"
TAG="localhost:5000/nowledge-mem:${VER}"
LOCAL_TAG="nowledge-mem:${VER}"

echo "→ version: $VER"
echo "→ image:   $TAG"

# 1. Stage .deb into build context
cp "$DEB" ./nowledge-mem.deb

# 2. Build image
echo "→ docker build (5–8 min)"
docker build --platform linux/amd64 -t "$LOCAL_TAG" .

# 3. Push to lazycat registry
# Set LZC_BOX to your lazycat box's SSH host alias (e.g. in ~/.ssh/config).
LZC_BOX="${LZC_BOX:-lazycat-box}"
echo "→ save → ssh pipe → load → push (2–4 min)"
docker save "$LOCAL_TAG" | gzip | ssh "$LZC_BOX" \
  "lzc-docker load && lzc-docker tag $LOCAL_TAG $TAG && lzc-docker push $TAG"

# 4. Update manifest
sed -i '' "s|^version:.*|version: $VER|" lzc-manifest.yml
sed -i '' "s|image: localhost:5000/nowledge-mem:.*|image: $TAG|" lzc-manifest.yml

# 5. Build lpk
PKG_ID="$(awk '/^package:/ {print $2}' package.yml)"
rm -f "${PKG_ID}"-v*.lpk
lzc-cli project build
LPK="${PKG_ID}-v${VER}.lpk"
[ -f "$LPK" ] || { echo "lpk not produced"; exit 1; }

# 6. Install
scp "$LPK" "$LZC_BOX":/tmp/
ssh "$LZC_BOX" "/lzcsys/bin/lpk-manager install /tmp/$LPK"

# 7. Wait for healthcheck (schema migration may take a few min on first boot)
CONTAINER_PREFIX="$(echo "$PKG_ID" | tr -d '.')-nowledge-mem"
echo "→ waiting for container healthy"
until ssh "$LZC_BOX" "lzc-docker ps -a --filter name=${CONTAINER_PREFIX} --format '{{.Status}}'" | grep -q "Up.*healthy"; do
  sleep 10
done

echo
echo "✓ Upgraded to $VER"
ssh "$LZC_BOX" "lzc-docker exec ${CONTAINER_PREFIX}-1 nmem stats" | tail -8
