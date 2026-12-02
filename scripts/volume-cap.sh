#!/bin/sh
# Keep the elish speaker sink at or below MAX percent.
# Digital clipping happens in the ADSP before the amp gain, so the cap has to
# sit in the stream (PipeWire volume), not in the codec.
SINK=alsa_output.platform-sound.HiFi__Speaker__sink
MAX=${MAX:-90}

clamp() {
	cur=$(pactl get-sink-volume "$SINK" 2>/dev/null |
		sed -n 's|.*/ *\([0-9]\+\)%.*|\1|p' | head -1)
	[ -n "$cur" ] || return 0
	[ "$cur" -gt "$MAX" ] && pactl set-sink-volume "$SINK" "$MAX%" >/dev/null
	return 0
}

clamp
pactl subscribe 2>/dev/null | while read -r line; do
	case "$line" in
	*"'change'"*) clamp ;;
	esac
done
