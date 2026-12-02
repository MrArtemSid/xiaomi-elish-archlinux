#!/bin/sh
# Route TERTIARY_TDM_RX_0 into the eight CS35L41 amps.
#
# Magma 7.2.0 fallback: on that kernel `alsaucm ... set _enadev Speaker` returns 0
# without touching the mixer (the verb is already current, so ALSA skips the
# EnableSequence) and the amps stay on ASP/zero. This writes the same controls
# directly with elish-ctl-set. On the Arch 7.3.7 kernel use the alsaucm unit
# instead - see config/elish-audio-ucm.service and docs/mainline-audio.md.
set -u

CTL=/usr/local/bin/elish-ctl-set
AMPS="TLH TLL TRH TRL BLH BLL BRH BRL"

log() { echo "elish-audio-route: $*"; }

# wait for the card (module load order varies)
i=0
while [ ! -e /proc/asound/card0/id ] && [ $i -lt 30 ]; do
	sleep 1
	i=$((i + 1))
done
[ -e /proc/asound/card0/id ] || { log "no card0, giving up"; exit 1; }
log "card: $(cat /proc/asound/card0/id)"

fail=0
run() {
	"$CTL" hw:0 "$@" >/dev/null 2>&1 || { log "failed: $*"; fail=$((fail + 1)); }
}

# front-end -> TDM backend
run "TERT_TDM_RX_0 Audio Mixer MultiMedia1" 1

for a in $AMPS; do
	run "$a PCM Source" DSP
	run "$a ASP TX1 Source" DSPTX1
	run "$a DSP RX1 Source" ASPRX1
	run "$a DSP RX2 Source" Zero
	run "$a Digital PCM Volume" 817
	run "$a Analog PCM Volume" 18
	run "$a PCM Soft Ramp" 15ms
	run "$a DRE Switch" 0
	run "$a DSP1 Preload Switch" 1
done

log "done, failures: $fail"
exit 0
