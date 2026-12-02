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
# CS35L41 levels and anti-click settings. 18 matches the Lineage analog setting;
# Digital 800 and a 15ms soft ramp keep the ADSP away from full scale, and DRE is
# off because its gain switching is audible as a click on the right channel.
sed -i -E '
	/Digital PCM Volume.* 913"$/s/ 913"$/ 800"/
	/Digital PCM Volume.* 817"$/s/ 817"$/ 800"/
	/Analog PCM Volume.* 20"$/s/ 20"$/ 18"/
	/DRE Switch.* 1"$/s/ 1"$/ 0"/
	/PCM Soft Ramp.* (2ms|4ms|8ms|15ms)"$/s/ (2ms|4ms|8ms|15ms)"$/ 15ms"/
' "$d/HiFi.conf"
[[ $(grep -c "Digital PCM Volume' 800" "$d/HiFi.conf") == 8 ]]
[[ $(grep -c "Analog PCM Volume' 18" "$d/HiFi.conf") == 8 ]]
[[ $(grep -c "PCM Source' DSP" "$d/HiFi.conf") == 8 ]]
[[ $(grep -c "DRE Switch' 0" "$d/HiFi.conf") -ge 8 ]]
[[ $(grep -c "PCM Soft Ramp' 15ms" "$d/HiFi.conf") == 8 ]]
for f in elish.conf HiFi.conf; do rm -f -- "$u/Xiaomi/elish/$f"; install -m644 "$d/$f" "$u/Xiaomi/elish/$f"; done
for n in 'Xiaomi Mi Pad 5 Pro' XiaomiInc-Pad6-pipa; do ln -sfn ../../Xiaomi/elish/elish.conf "$u/conf.d/sm8250/$n.conf"; done
printf '[Service]\nEnvironment=ALSA_CONFIG_UCM2=%%h/.local/share/elish/ucm2\n' > "$HOME/.config/systemd/user/wireplumber.service.d/30-elish-ucm.conf"
systemctl --user daemon-reload
systemctl --user restart wireplumber
