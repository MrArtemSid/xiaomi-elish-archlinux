#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
[[ $# == 2 ]] || { echo "Usage: $0 ARCHLINUXARM_TAR OUTPUT_NEW_DIRECTORY" >&2; exit 2; }
base=$(realpath "$1"); mkdir -- "$2"; cd -- "$2"; out=$PWD
check() { printf '%s  %s\n' "$1" "$2" | sha256sum -c; }
check 42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319 "$base"
url=https://github.com/Magma-71453/xiaomi-mipad5pro-archlinuxarm/releases/download/26%2F11%2F05
curl -fLSs "$url/boot.img" -o boot.img
curl -fLSs "$url/modules.tar.zst" -o modules.tar.zst
check 4c960ad36911b9f5f231aff984b31091a1d9e1d5db0830a6a7ac4d6705092368 boot.img
check 399d617bb01cfaebd0911b340c6985db8b6fce17e4cedeaac6bb46b3e3dc49d5 modules.tar.zst
unpack_bootimg --boot_img boot.img --out unpack
mkdir -p esp/{magma,EFI/BOOT,loader/entries} rd
python3 "$repo/scripts/split-kernel.py" unpack/kernel esp/magma
(cd rd; gzip -dc ../unpack/ramdisk | cpio -id --quiet)
python3 "$repo/scripts/prepare-init.py" rd/init
(cd rd; printf '%s\n' 'df79fa8482fcc7587bb239b9c9e2b24bce4729893b990fe3f82b30da8175b01c  lib/firmware/qcom/a650_gmu.bin' 'c863ceac3a823af215205d7803776bfdc68098c2c2a5d2fd05b4aa77cd336b4b  lib/firmware/qcom/a650_sqe.fw' 'eafea874e09a0f3a12050d34590ba6c9b787cdee1c9df2fefa468c740dc8e2ad  lib/firmware/qcom/sm8250/xiaomi/elish/a650_zap.mbn' | sha256sum -c; sh -n init; find . -print0 | LC_ALL=C sort -z | cpio --null -o --quiet -H newc --owner=0:0 | gzip -n -3) > esp/magma/initramfs.img
bsdtar -xOf "$base" ./usr/lib/systemd/boot/efi/systemd-bootaa64.efi > esp/EFI/BOOT/BOOTAA64.EFI
file esp/EFI/BOOT/BOOTAA64.EFI | grep ARM64
llvm-objdump -p esp/magma/Image | grep 'EFI application'
fdtget -ts esp/magma/elish-csot.dtb / model | grep -Fx 'Xiaomi Mi Pad 5 Pro (CSOT)'
cp "$repo/config/loader.conf" esp/loader/
cp "$repo/config/arch-elish-magma.conf" esp/loader/entries/
mkfs.vfat -C -F 32 -S 4096 -s 1 -i 4E4C8250 -n ARCH_EFI cust-esp.img 393216
mcopy -si cust-esp.img esp/* ::/
LC_ALL=C fsck.vfat -vn cust-esp.img > fat-check.log 2>&1
! grep -qi warning fat-check.log
mtype -i cust-esp.img ::/loader/entries/arch-elish-magma.conf | cmp - "$repo/config/arch-elish-magma.conf"
uuid=$(uuidgen)
truncate -s 5G root.ext4
mke2fs -F -t ext4 -b 4096 -m 0 -O ^orphan_file -U "$uuid" -L ARCH_ELISH -E root_owner=0:0,lazy_itable_init=0,lazy_journal_init=0 -d "$base" root.ext4
printf 'UUID=%s / ext4 defaults,x-systemd.growfs 0 1\nUUID=4E4C-8250 /boot vfat umask=0077,nofail,x-systemd.device-timeout=5s 0 2\n' "$uuid" > fstab
# e2fsprogs command paths are relative to the build directory (which may contain spaces).
printf 'rm /etc/fstab\nwrite fstab /etc/fstab\nrm /etc/systemd/system/multi-user.target.wants/sshd.service\n' | debugfs -w -f /dev/stdin root.ext4
debugfs -R 'cat /etc/fstab' root.ext4 | cmp - fstab
tar -xf modules.tar.zst
[[ -s lib/modules/7.2.0/modules.dep.bin ]]
{
  printf 'mkdir /usr/lib/modules/7.2.0\n'
  find lib/modules/7.2.0 -mindepth 1 -type d -printf 'mkdir /usr/%p\n'
  find lib/modules/7.2.0 -type f -printf 'write %p /usr/%p\n'
} > modules.debugfs
LC_ALL=C debugfs -w -f modules.debugfs root.ext4 > modules.log 2>&1
! grep -E '^write:|^mkdir:' modules.log
debugfs -R 'dump /usr/lib/modules/7.2.0/modules.dep.bin modules.dep.check' root.ext4
cmp modules.dep.check lib/modules/7.2.0/modules.dep.bin
e2fsck -fn root.ext4
img2simg root.ext4 linux.simg 4096
simg2img linux.simg root.roundtrip
cmp root.ext4 root.roundtrip
sha256sum linux.simg cust-esp.img > SHA256SUMS
