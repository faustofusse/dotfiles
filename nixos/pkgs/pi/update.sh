#!/usr/bin/env bash
# Update pi (+ nixpkgs, so its Node) and the plannotator release, then upgrade the profile.
# Usage: ./update.sh [plannotator-version]
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO="backnotprop/plannotator"
cd "$SCRIPT_DIR"

if [[ $# -ge 1 ]]; then
    VERSION="${1#v}"
else
    VERSION=$(curl -fsSL "https://api.github.com/repos/$REPO/releases/latest" | jq -r .tag_name)
    VERSION="${VERSION#v}"
fi
[[ -n "$VERSION" && "$VERSION" != null ]] || { echo "ERROR: could not get plannotator version" >&2; exit 1; }

echo "==> plannotator $(jq -r .version plannotator.json) -> $VERSION"
hashes='{}'
for p in darwin-arm64 darwin-x64 linux-x64 linux-arm64; do
    # The release publishes "<sha256>  <file>" next to each binary; no need to download it.
    hex=$(curl -fsSL "https://github.com/$REPO/releases/download/v$VERSION/plannotator-$p.sha256" | cut -d' ' -f1)
    sri=$(nix hash convert --hash-algo sha256 --to sri "$hex")
    echo "    $p $sri"
    hashes=$(jq --arg p "$p" --arg h "$sri" '. + {($p): $h}' <<<"$hashes")
done
jq -n --arg v "$VERSION" --argjson h "$hashes" '{version: $v, hashes: $h}' > plannotator.json

echo "==> Updating flake inputs (nixpkgs, pi)..."
nix flake update

# git+file flakes only see tracked files.
git add flake.nix flake.lock plannotator.json update.sh

echo "==> Building..."
nix build --no-link "$SCRIPT_DIR#default"

NAME=$(nix profile list --json | jq -r '.elements | to_entries[] | select((.value.originalUrl // "") | contains("dir=nixos/pkgs/pi")) | .key' | head -n1)
if [[ -n "$NAME" ]]; then
    echo "==> Upgrading profile element '$NAME'..."
    nix profile upgrade "$NAME"
else
    echo "==> Not in nix profile; install with: nix profile install $SCRIPT_DIR"
fi
