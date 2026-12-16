#!/bin/sh
# Mask USB wakeup across system sleep so dwc3 takes its core_exit path and
# phy_exit() releases the SNPS HS PHY "ref" RPMH XO clock (bi_tcxo); without
# this the XO sleep vote (xo.lvl) stays on and power collapse never happens.
# Also mask wakeup on the USB devices themselves (hub + attached keyboard),
# which otherwise stay runtime-active and can keep the controller awake.
# The pre-existing wakeup state is restored on resume.
# Install as /usr/lib/systemd/system-sleep/40-elish-usb-wakeup.sh (0755).
case "$1" in
pre)
	state=/run/elish-usb-wakeup
	: > "$state"
	for d in /sys/bus/platform/devices/a600000.usb \
		 /sys/bus/platform/devices/a6f8800.usb \
		 /sys/bus/platform/devices/a800000.usb \
		 /sys/bus/platform/devices/a8f8800.usb \
		 /sys/bus/usb/devices/*; do
		[ -r "$d/power/wakeup" ] || continue
		v=$(cat "$d/power/wakeup" 2>/dev/null) || continue
		[ "$v" = disabled ] && continue
		printf '%s %s\n' "$d" "$v" >> "$state"
		echo disabled > "$d/power/wakeup" 2>/dev/null || true
	done
	;;
post)
	state=/run/elish-usb-wakeup
	[ -f "$state" ] || exit 0
	while read -r d v; do
		[ -n "$d" ] || continue
		[ -w "$d/power/wakeup" ] && echo "$v" > "$d/power/wakeup" 2>/dev/null
	done < "$state"
	rm -f "$state"
	;;
esac
exit 0
