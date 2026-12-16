#!/bin/sh
# Drop the WLAN and Bluetooth radios while the tablet is suspended; both
# share the QCA6390 pwrseq rails, and an open hci0 keeps the PMU (and its
# parent SMPS rails) powered. Restore exactly the radios this hook changed
# on resume.
# Install as /usr/lib/systemd/system-sleep/50-elish-wifi-rfkill.sh (0755).
case "$1" in
pre)
	state=/run/elish-wifi-sleep
	: > "$state"
	for r in /sys/class/rfkill/rfkill*; do
		t=$(cat "$r/type" 2>/dev/null) || continue
		case "$t" in wlan|bluetooth) ;; *) continue;; esac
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
