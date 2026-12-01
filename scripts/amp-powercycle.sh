#!/usr/bin/env bash
# Keep the CS35L41 speaker amps audible across reboots on Xiaomi elish.
#
# After a cold boot the eight CS35L41 amplifiers log "Enable(1) failed: -110"
# plus "ASoC: PRE_PMU: <amp> Main AMP event failed: -110" and nothing is
# audible, while ALSA, UCM, PipeWire and the pinned DSP firmware are all
# correct. cs35l41_global_enable() polls CS35L41_IRQ1_STATUS1 for PUP_DONE with
# a 100 ms timeout, and an amp that was powered up before it ever entered
# hibernate never raises it.
#
# A real codec power cycle with the card released recovers it: the amps go
# through runtime suspend, and the next power-up re-runs the DSP firmware and
# enables cleanly. Anything holding the sink (a monitor stream from an open
# GNOME Sound panel, a browser PCM) keeps the codec awake and blocks that
# cycle, so the per-user audio stack is stopped first.
#
# Every attempt is verified with an inaudible all-zero playback, so "success"
# means a real enable without a timeout, not the absence of log lines. Speaker
# protection firmware is never bypassed and the UCM gain is not touched.
set -euo pipefail
[[ $(id -u) == 0 ]] || { echo 'Run as root' >&2; exit 1; }

user=${ELISH_AUDIO_USER:-alarm}
attempts=${ELISH_AMP_ATTEMPTS:-4}
amps=(/sys/bus/i2c/devices/{1,3}-004{0,1,2,3})
services=(pipewire.socket pipewire-pulse.socket wireplumber.service)

if (( ${#amps[@]} != 8 )); then
  echo "expected eight CS35L41 amps, found ${#amps[@]}" >&2
  exit 1
fi
id -u "$user" >/dev/null 2>&1 || { echo "no such user: $user" >&2; exit 1; }
runtime=/run/user/$(id -u "$user")

if [[ ! -d $runtime ]]; then
  echo "elish-amp-powercycle: $user has no running session yet; rerun with 'systemctl restart elish-amp-powercycle' after login"
  exit 0
fi

as_user() { runuser -u "$user" -- env XDG_RUNTIME_DIR="$runtime" "$@"; }

user_units() {
  local action=$1 manager
  for manager in gdm "$user"; do
    systemctl --user -M "$manager@.host" "$action" "${services[@]}" >/dev/null 2>&1 || :
  done
}

timeouts_since() {
  journalctl -k -b --no-pager | tail -n +"$(($1 + 1))" | grep -c 'Enable(1) failed' || :
}

speaker_sink() { as_user pactl list short sinks 2>/dev/null | grep -q 'HiFi__Speaker__sink'; }

# Raw silence keeps the verification inaudible while still exercising the amp
# enable path; speaker protection sees a normal, quiet signal.
silence() {
  as_user timeout 2 pw-cat --playback --raw --rate 48000 --channels 2 \
    --format s16 /dev/zero >/dev/null 2>&1 || :
}

enable_ok() {
  local mark
  mark=$(journalctl -k -b --no-pager | wc -l)
  silence
  sleep 1
  [[ $(timeouts_since "$mark") == 0 ]]
}

cycle() {
  local d i
  for d in "${amps[@]}"; do printf '0\n' >"$d/power/autosuspend_delay_ms" 2>/dev/null || :; done
  user_units stop
  sleep 2
  for d in "${amps[@]}"; do printf '3000\n' >"$d/power/autosuspend_delay_ms" 2>/dev/null || :; done
  user_units start
  for i in {1..20}; do speaker_sink && break; sleep 1; done
}

for ((attempt = 1; attempt <= attempts; attempt++)); do
  if speaker_sink && enable_ok; then
    echo "elish-amp-powercycle: amplifier enable OK on attempt $attempt ($(timeouts_since 0) timeouts in this boot)"
    exit 0
  fi
  echo "elish-amp-powercycle: amplifier enable still failing (attempt $attempt/$attempts), cycling the codec"
  cycle
done

echo "elish-amp-powercycle: giving up after $attempts attempts ($(timeouts_since 0) timeouts in this boot)"
exit 1
