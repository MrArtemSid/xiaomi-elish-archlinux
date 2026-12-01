#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
[[ $(id -u) == 0 && $(uname -m) == aarch64 ]] || { echo 'Run as root on the ARM64 tablet' >&2; exit 1; }
[[ $(tr -d '\0' </proc/device-tree/model) == 'Xiaomi Mi Pad 5 Pro (CSOT)' ]] || { echo 'Wrong device/panel' >&2; exit 1; }
# Use a coherent upgrade, leaving the known-good ESP kernel files untouched.
pacman -Syu --needed --ignore linux-aarch64 gdm gnome-shell gnome-session gnome-control-center gnome-settings-daemon gnome-keyring xdg-desktop-portal-gnome gnome-console nautilus networkmanager pipewire pipewire-pulse wireplumber sudo zram-generator
systemctl enable gdm NetworkManager
systemctl disable systemd-networkd.service systemd-networkd.socket
systemctl set-default graphical.target
systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service
# Do not install passwordless sudo. Validate the fragment and full policy.
sudoers_tmp=$(mktemp)
trap 'rm -f -- "$sudoers_tmp"' EXIT
printf '%%wheel ALL=(ALL:ALL) ALL\n' > "$sudoers_tmp"
visudo -cf "$sudoers_tmp"
install -d -m750 /etc/sudoers.d
install -m440 "$sudoers_tmp" /etc/sudoers.d/60-elish-wheel
visudo -c
install -Dm644 "$repo/config/zram.conf" /etc/systemd/zram-generator.conf.d/60-elish.conf
systemctl daemon-reload
systemctl start dev-zram0.swap
swapon --show
zramctl
pacman -Dk
