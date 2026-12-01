#!/usr/bin/env bash
set -euo pipefail
[[ $(id -u) == 0 && $(tr -d '\0' </proc/device-tree/model) == 'Xiaomi Mi Pad 5 Pro (CSOT)' ]]
d=$(mktemp -d); trap 'rm -rf -- "$d"' EXIT
fw=51e9ac8cd91d88de43fb016530b9421a2713467a
curl -fLSs "https://codeload.github.com/lujianhua/xiaomi-elish-firmware/tar.gz/$fw" -o "$d/fw.tar.gz"
tar -xf "$d/fw.tar.gz" -C "$d"
src="$d/xiaomi-elish-firmware-$fw"
f=cs35l41-dsp1-spk-prot.wmfw
printf 'd1bea27e41001024eb3878276292b5bcc0cda4484ffced0880e12c03ec9bac2c  %s\n' "$src/cirrus/$f" | sha256sum -c
# Override only for this device, without replacing the package-owned generic file.
install -Dm644 "$src/cirrus/$f" "/usr/lib/firmware/updates/cirrus/$f"
cmp "$src/cirrus/$f" "/usr/lib/firmware/updates/cirrus/$f"
for ch in tlh tll trh trl blh bll brh brl; do
  f=cs35l41-dsp1-spk-prot-$ch.bin
  install -Dm644 "$src/cirrus/$f" "/usr/lib/firmware/cirrus/$f"
  cmp "$src/cirrus/$f" "/usr/lib/firmware/cirrus/$f"
done
for f in a650_zap.mbn adsp.mbn adspr.jsn adspua.jsn cdsp.mbn cdspr.jsn slpi.mbn slpir.jsn slpius.jsn venus.mbn; do
  install -Dm644 "$src/sm8250/$f" "/usr/lib/firmware/qcom/sm8250/xiaomi/elish/$f"
done
install -Dm644 "$src/novatek/nt36523-csot.bin" /usr/lib/firmware/novatek/nt36523-csot.bin
