#!/usr/bin/env bash
# Install the userspace half of the sleep fix on the tablet (run as root from
# a checkout of this repository):
#   - block WLAN rfkill across suspend and restore the radios on resume
#   - keep the crash-looping SLPI remoteproc stopped
#   - mask iio-sensor-proxy if it is installed
#
# The kernel half is patches/sm8250-s2idle/README.md (applies to the 7.2.0
# sm8250 kernel tree; Arch's 7.3.7 kernel has to be rebased).
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
HERE=$(cd "$(dirname "$0")/.." && pwd)

install -Dm755 "$HERE/scripts/sleep-usb-wakeup.sh" \
	/usr/lib/systemd/system-sleep/40-elish-usb-wakeup.sh
install -Dm755 "$HERE/scripts/sleep-wifi-rfkill.sh" \
	/usr/lib/systemd/system-sleep/50-elish-wifi-rfkill.sh
install -Dm755 "$HERE/scripts/slpi-off.sh" /usr/local/sbin/elish-slpi-off
install -Dm644 "$HERE/config/elish-slpi-off.service" \
	/etc/systemd/system/elish-slpi-off.service
install -Dm644 "$HERE/config/elish-bt-idle.service" \
	/etc/systemd/system/elish-bt-idle.service

systemctl daemon-reload
systemctl enable elish-slpi-off.service
systemctl restart elish-slpi-off.service
systemctl enable elish-bt-idle.service
systemctl restart elish-bt-idle.service

if [ -e /usr/lib/systemd/system/iio-sensor-proxy.service ] || \
   [ -e /lib/systemd/system/iio-sensor-proxy.service ] || \
   [ -e /etc/systemd/system/iio-sensor-proxy.service ]; then
	systemctl mask --now iio-sensor-proxy.service || true
fi

echo "installed:"
ls -l /usr/lib/systemd/system-sleep/40-elish-usb-wakeup.sh \
      /usr/lib/systemd/system-sleep/50-elish-wifi-rfkill.sh \
      /usr/local/sbin/elish-slpi-off \
      /etc/systemd/system/elish-slpi-off.service
for r in /sys/class/remoteproc/remoteproc*; do
	[ -r "$r/name" ] || continue
	printf '%s name=%s state=%s recovery=%s\n' "$r" \
		"$(cat "$r/name" 2>/dev/null || true)" \
		"$(cat "$r/state" 2>/dev/null || true)" \
		"$(cat "$r/recovery" 2>/dev/null || true)"
done
