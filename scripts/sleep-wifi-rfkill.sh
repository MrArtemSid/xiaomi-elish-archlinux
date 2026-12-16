#!/bin/sh
# Drop the WLAN radio while the tablet is suspended; restore exactly the
# radios this hook changed on resume.  Bluetooth is left untouched.
# Install as /usr/lib/systemd/system-sleep/50-elish-wifi-rfkill.sh (0755).
case "$1" in
pre)
	state=/run/elish-wifi-sleep
	: > "$state"
	for r in /sys/class/rfkill/rfkill*; do
		[ "$(cat "$r/type" 2>/dev/null)" = wlan ] || continue
		[ "$(cat "$r/soft" 2>/dev/null)" = 1 ] && continue
		basename "$r" >> "$state"
		echo 1 > "$r/soft"
	done
	;;
post)
	state=/run/elish-wifi-sleep
	[ -f "$state" ] || exit 0
	while read -r n; do
		[ -n "$n" ] || continue
		[ -w "/sys/class/rfkill/$n/soft" ] && echo 0 > "/sys/class/rfkill/$n/soft"
	done < "$state"
	rm -f "$state"
	;;
esac
exit 0
