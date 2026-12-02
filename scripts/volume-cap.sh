#!/bin/sh
# Keep the elish speaker sink at or below MAX percent.
#
# Why: at 100% PipeWire passes the stream without software attenuation and the
# ADSP S16 path distorts, regardless of the amplifier's Digital PCM Volume - the
# threshold tracks the UI percentage, not the output level. A cap here is the
# only place that helps.
SINK=alsa_output.platform-sound.HiFi__Speaker__sink
MAX=${MAX:-88}

cur_vol() {
	pactl get-sink-volume "$SINK" 2>/dev/null |
		sed -n 's|.*/ *\([0-9]\+\)%.*|\1|p' | head -1
}

clamp() {
	cur=$(cur_vol)
	[ -n "$cur" ] || return 0
	[ "$cur" -gt "$MAX" ] && pactl set-sink-volume "$SINK" "$MAX%" >/dev/null
	return 0
}

clamp
pactl subscribe 2>/dev/null | while IFS= read -r line; do
	case "$line" in
	*"'change'"*) clamp ;;
	esac
done
