#!/usr/bin/env bash
set -euo pipefail
[[ $(id -u) != 0 ]] || { echo 'Run as the GNOME desktop user' >&2; exit 1; }
ref=613ef4d239c72cc192d5dc07a205769553da0313
url=https://raw.githubusercontent.com/Magma-71453/xiaomi-mipad5pro-archlinuxarm/$ref/configs/rootfs/usr/share/alsa/ucm2/Xiaomi/elish
u=$HOME/.local/share/elish/ucm2
mkdir -p "$u" "$HOME/.config/systemd/user/wireplumber.service.d"
[[ -f $u/ucm.conf ]] || cp -as /usr/share/alsa/ucm2/. "$u/"
mkdir -p "$u/Xiaomi/elish" "$u/conf.d/sm8250"
d=$(mktemp -d); trap 'rm -rf -- "$d"' EXIT
for f in elish.conf HiFi.conf; do curl -fLSs "$url/$f" -o "$d/$f"; done
# CS35L41: 817 is 0 dB digital gain; 18 matches the Lineage analog setting.
sed -i -E '/Digital PCM Volume.* 913"$/s/ 913"$/ 817"/; /Analog PCM Volume.* 20"$/s/ 20"$/ 18"/' "$d/HiFi.conf"
[[ $(grep -c "Digital PCM Volume' 817" "$d/HiFi.conf") == 8 ]]
[[ $(grep -c "Analog PCM Volume' 18" "$d/HiFi.conf") == 8 ]]
[[ $(grep -c "PCM Source' DSP" "$d/HiFi.conf") == 8 ]]
for f in elish.conf HiFi.conf; do rm -f -- "$u/Xiaomi/elish/$f"; install -m644 "$d/$f" "$u/Xiaomi/elish/$f"; done
for n in 'Xiaomi Mi Pad 5 Pro' XiaomiInc-Pad6-pipa; do ln -sfn ../../Xiaomi/elish/elish.conf "$u/conf.d/sm8250/$n.conf"; done
printf '[Service]\nEnvironment=ALSA_CONFIG_UCM2=%%h/.local/share/elish/ucm2\n' > "$HOME/.config/systemd/user/wireplumber.service.d/30-elish-ucm.conf"
systemctl --user daemon-reload
systemctl --user restart wireplumber
