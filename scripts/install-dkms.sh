#!/usr/bin/env bash
# Install every elish DKMS package (or just the ones named on the command line).
#   sudo scripts/install-dkms.sh              # all, in dependency order
#   sudo scripts/install-dkms.sh cs35l41      # one package
set -euo pipefail

[[ $(id -u) == 0 ]] || { echo 'run as root' >&2; exit 1; }
here=$(cd "$(dirname "$0")/.." && pwd)

# Order matters: the codec stack and the machine driver before anything that
# binds to the card, the panel before the touchscreen that follows it.
default_order=(cs35l41 elish-audio panel-nt36523 nt36523-ts backlight-ktz8866 bq27xxx)
if (($#)); then order=("$@"); else order=("${default_order[@]}"); fi

for pkg in "${order[@]}"; do
	src=$here/dkms/$pkg
	[[ -f $src/dkms.conf ]] || { echo "no such package: $pkg" >&2; exit 1; }
	name=$(sed -n 's/^PACKAGE_NAME="\(.*\)"$/\1/p' "$src/dkms.conf")
	ver=$(sed -n 's/^PACKAGE_VERSION="\(.*\)"$/\1/p' "$src/dkms.conf")
	dst=/usr/src/$name-$ver

	echo "== $name $ver"
	rm -rf "$dst"
	install -d "$dst"
	cp -a "$src/." "$dst/"
	dkms add -m "$name" -v "$ver" 2>/dev/null || true
	if ! dkms build -m "$name" -v "$ver"; then
		echo "build failed: $name $ver" >&2
		exit 1
	fi
	dkms install -m "$name" -v "$ver"
done

echo
dkms status
echo 'reboot to load the new modules'
