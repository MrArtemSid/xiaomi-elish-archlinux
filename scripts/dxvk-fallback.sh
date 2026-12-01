#!/usr/bin/env bash
# Install the DXVK 1.10.3 x64 DLLs into one game directory.
#
# DXVK 2.x/3.x (the build Proton 10/11 ships) refuses every adapter on Adreno 650
# because Turnip cannot expose storageBuffer8BitAccess, so the game dies with
# "DXVK: No adapters found". 1.10.3 still has the fallback for that feature.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 /path/to/game/dir" >&2; exit 2; }
target=$1
[[ -d $target ]] || { echo "No such directory: $target" >&2; exit 1; }
d=$(mktemp -d); trap 'rm -rf -- "$d"' EXIT
fetch() { curl -fLSs --retry 2 "$1" -o "$2"; }
fetch https://github.com/doitsujin/dxvk/releases/download/v1.10.3/dxvk-1.10.3.tar.gz "$d/dxvk.tar.gz"
printf '%s  %s\n' 8d1a3c912761b450c879f98478ae64f6f6639e40ce6848170a0f6b8596fd53c6 "$d/dxvk.tar.gz" | sha256sum -c
tar -xzf "$d/dxvk.tar.gz" -C "$d"
install -m 644 "$d/dxvk-1.10.3/x64/d3d9.dll" "$d/dxvk-1.10.3/x64/d3d11.dll" "$d/dxvk-1.10.3/x64/dxgi.dll" "$target"/
sha256sum "$target/d3d9.dll" "$target/d3d11.dll" "$target/dxgi.dll"
echo "DXVK 1.10.3 installed into $target."
echo "Steam file validation or a game update removes these DLLs; run this script again afterwards."
