#!/usr/bin/env bash
# Keep the sensor DSP (SLPI) powered down.
#
# On mainline the SLPI firmware crash-loops every ~40 s (sensor_process
# USER-PD DOG) and nothing in this system uses it, so disable its recovery
# and stop the remoteproc. Retries briefly in case the remoteproc is not
# registered yet when sysinit finishes.
set -euo pipefail

for _ in $(seq 1 50); do
	found=0
	for r in /sys/class/remoteproc/remoteproc*; do
		[ -r "$r/name" ] || continue
		[ "$(cat "$r/name" 2>/dev/null || true)" = slpi ] || continue
		found=1
		echo disabled > "$r/recovery" 2>/dev/null || true
		echo stop > "$r/state" 2>/dev/null || true
	done
	if [ "$found" = 1 ]; then
		exit 0
	fi
	sleep 0.2
done
exit 0
