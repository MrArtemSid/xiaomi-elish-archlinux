#!/usr/bin/env bash
# Build and install the msm.ko override for the tablet's running kernel:
# Arch's linux-aarch64 source + the patches in patches/drm-msm/.
#
#   HOST=alarm@elish scripts/build-msm.sh            # build + install + depmod
#   HOST=alarm@elish scripts/build-msm.sh --build    # build only
#
# msm is a module in Arch (CONFIG_DRM_MSM=m) but it cannot be DKMS'd: the patches
# touch drivers/gpu/drm/msm as a whole, so the build needs a real kernel tree.
# Re-run after every kernel update - unlike the dkms/ packages nothing does it
# automatically.
set -euo pipefail

HOST=${HOST:?set HOST=user@tablet}
HERE=$(cd "$(dirname "$0")/.." && pwd)
SCRATCH=${SCRATCH:-$HOME/.cache/elish-kbuild}
CROSS=${CROSS:-aarch64-linux-gnu-}
INSTALL=1
[ "${1:-}" = "--build" ] && INSTALL=0

say() { printf '\n== %s\n' "$*"; }

KREL=$(ssh -o BatchMode=yes "$HOST" 'uname -r')
KVER=${KREL%%-*}
KMAJ=${KVER%.*}
KV=${KMAJ%%.*}
echo "kernel on $HOST: $KREL (upstream $KVER)"

SRC=$SCRATCH/linux-$KVER
if [ ! -d "$SRC" ]; then
	say "fetching linux-$KMAJ + patch-$KVER"
	mkdir -p "$SCRATCH"
	base=$SCRATCH/linux-$KMAJ.tar.xz
	[ -f "$base" ] || curl -fL --retry 3 -o "$base" \
		"https://cdn.kernel.org/pub/linux/kernel/v$KV.x/linux-$KMAJ.tar.xz"
	rm -rf "$SCRATCH/linux-$KMAJ"
	tar -xf "$base" -C "$SCRATCH"
	if [ "$KMAJ" != "$KVER" ]; then
		p=$SCRATCH/patch-$KVER.xz
		[ -f "$p" ] || curl -fL --retry 3 -o "$p" \
			"https://cdn.kernel.org/pub/linux/kernel/v$KV.x/patch-$KVER.xz"
		xz -dc "$p" | patch -d "$SCRATCH/linux-$KMAJ" -p1 -s
	fi
	mv "$SCRATCH/linux-$KMAJ" "$SRC"
fi

say "config + localversion from the tablet"
ssh -o BatchMode=yes "$HOST" 'zcat /proc/config.gz' > "$SRC/.config"
rest=${KREL#"$KVER"}
printf '%s\n' "${rest%%-*}" > "$SRC/localversion.10-pkgrel"
pkgname=$(printf '%s\n' "${rest#*-}" | sed 's/-ARCH$//')
printf '%s\n' "-$pkgname" > "$SRC/localversion.20-pkgname"
scp -q -o BatchMode=yes "$HOST:/usr/lib/modules/$KREL/build/Module.symvers" "$SRC/Module.symvers"

say "prepare"
make -C "$SRC" -s ARCH=arm64 CROSS_COMPILE="$CROSS" olddefconfig
make -C "$SRC" -s -j"$(nproc)" ARCH=arm64 CROSS_COMPILE="$CROSS" modules_prepare
got=$(cat "$SRC/include/config/kernel.release")
[ "$got" = "$KREL" ] || { echo "release mismatch: built=$got want=$KREL"; exit 1; }

say "apply patches from patches/drm-msm"
for p in "$HERE"/patches/drm-msm/*.patch; do
	echo "  $(basename "$p")"
	patch -d "$SRC" -p1 -s < "$p" || {
		echo "patch did not apply - is the tree already patched?" >&2
		exit 1
	}
done

say "build"
make -C "$SRC" -s -j"$(nproc)" ARCH=arm64 CROSS_COMPILE="$CROSS" M=drivers/gpu/drm/msm modules
ko=$SRC/drivers/gpu/drm/msm/msm.ko
modinfo -F vermagic "$ko" | grep -q "^$KREL " || { echo "vermagic mismatch"; exit 1; }
printf '%-40s %s bytes\n' "$ko" "$(stat -c %s "$ko")"

if [ "$INSTALL" = 0 ]; then
	say "built only: $ko"
	exit 0
fi

say "install on the tablet"
M=/usr/lib/modules/$KREL/kernel/drivers/gpu/drm/msm
scp -q -o BatchMode=yes "$ko" "$HOST:~/elish-stage/msm.ko"
ssh -o BatchMode=yes "$HOST" "
	set -e
	sudo cp -an $M/msm.ko $M/msm.ko.stock 2>/dev/null || true
	sudo install -m644 ~/elish-stage/msm.ko $M/msm.ko
	sudo depmod -a $KREL
	modinfo -F vermagic $M/msm.ko
"
say "done - reboot to load it; the stock module stays in msm.ko.stock"
