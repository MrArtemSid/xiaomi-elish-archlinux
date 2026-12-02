# Audio on the Arch 7.3.7 kernel

The tablet normally runs Magma 7.2.0, where the vendor audio stack works. Arch's
`linux-aarch64` (7.3.7 at the time of writing) boots the same hardware, but its
`sm8250` machine driver never starts the TERTIARY_TDM port, so nothing reaches the
amplifiers. This document records what was wrong and what makes 7.3.7 audibly
play through all eight CS35L41s.

## Symptom

`journalctl -k -b | grep -c 'AFE enable for port'` returned 270 per boot, and every
playback attempt logged:

```
qcom-q6afe aprsvc:service:4:4: AFE enable for port 0x9020 failed -22
q6afe-dai ...: fail to start AFE port 38
ASoC error (-22) at snd_soc_dai_prepare() on TERTIARY_TDM_RX_0
```

The card, the eight amplifiers, the DSP firmware and the UCM tree were all fine:
`hw_params` failed only at port start, and the ALSA mixer showed the amps powered
and routed as UCM requested.

## Root cause

In mainline only `sound/soc/qcom/sc8280xp.c` calls
`qcom_snd_apply_dai_tdm_slots()`; `sm8250.c` does not, and it also never calls
`snd_soc_dai_set_tdm_slot()`. The `q6afe` TDM port therefore keeps
`nslots_per_frame = 0` and `slot_width = 0`, and the ADSP rejects the port with
`EINVAL`.

Adding `dai-tdm-slot-num = <8>; dai-tdm-slot-width = <32>;` to the dai-link `cpu`
node is necessary — the parser only reads the slot geometry from the device tree —
but not sufficient, because nothing applies it. The fork used by postmarketOS
carries the whole machine-driver side, which is why TDM works there and not on a
stock Arch kernel.

## Fix

`dkms/elish-audio` ships the two modules Arch's kernel lacks: the fork's
`sm8250.c` (TDM support plus the per-corner amplifier slot map) and a `q6asm-dai`
restricted to `S16_LE`. See [its README](../dkms/elish-audio/README.md) for the
sources, the patches and the install steps. After installing and rebooting:

```sh
journalctl -k -b | grep -c 'AFE enable for port'    # 0
cat /proc/asound/cards                              # 0 [Pro]: sm8250 - Xiaomi Mi Pad 5 Pro
```

## Routing

`config/elish-audio-ucm.service` runs the upstream project's one-liner:

```sh
alsaucm -c hw:0 set _verb HiFi set _enadev Speaker
```

It applies the amplifier routing on this kernel, even mid-stream: breaking
`PCM Source`, `ASP TX1 Source` and `DSP RX1 Source` by hand and restarting the
unit restores all three on all eight amplifiers. What does *not* happen on its
own is a re-apply: a running stream does not re-run the enable sequence, so
`PCM Source` stays `ASP` if nothing asks UCM to enable the device again. Hence
the unit at boot and the `ExecStartPost` drop-in for
`elish-amp-powercycle.service` in `config/` - the codec registers reset when the
amps hibernate.

The routing itself, in UCM terms:

```
PCM Source         DSP
ASP TX1 Source     DSPTX1
DSP RX1 Source     ASPRX1
DSP RX2 Source     Zero
Digital PCM Volume 800
Analog PCM Volume  18
PCM Soft Ramp      15ms
DRE Switch         Off
+ TERT_TDM_RX_0 Audio Mixer MultiMedia1 = 1
```

`scripts/audio-ucm.sh` rewrites those values (they differ from the upstream
file, which uses `DRE 1`, `4ms`, `817`) before installing the UCM tree; the
DRE/gain settings exist because of the click described below.

`scripts/audio-route.sh` + `elish-ctl-set` are the Magma 7.2.0 fallback: there
`alsaucm` reports success without changing the mixer, because the verb is
already current and ALSA skips its `EnableSequence`. Keep them only if that
kernel is still booted.

## Volume ceiling

Above roughly 90% the sound distorts - and the threshold tracks the *sink
percentage*, not the output level: cutting the amplifier by 5 dB
(`Digital PCM Volume` 817 -> 776) leaves the distortion starting at the same UI
percentage, and at 100% the codec register is unchanged from 50%
(`ctl-get hw:0 "TLH Digital PCM Volume"` stays at its set value whatever the
slider does). So PipeWire at 100% hands the stream over without software
attenuation and the ADSP's S16 path colours it - the same conversion weakness the
`q6asm` S16-only patch works around.

The fix therefore lives in the stream, not in the amplifier:
`scripts/volume-cap.sh` (unit `config/elish-volume-cap.service`) watches
`pactl subscribe` and clamps the sink to 82% (-5.17 dB), the highest value the
owner confirmed clean. The amplifier stays at the driver default
(`Digital PCM Volume = 817`, `Analog PCM Volume = 18`): cutting gain there only
makes the tablet quieter without moving the threshold, so the whole margin lives
in the cap.

A cap is a wall, not a ramp: pushing the slider past it snaps back immediately,
which is audible as steps while audio plays. That is expected - do not "fix" it
by loosening the cap, the alternative is distortion.

## Verification without playing loud audio

Reading `hw_params` proves nothing: `channels: 2, format: S16_LE, RUNNING` only
means the stream reached the DSP. Build the small helpers from `scripts/` on the
tablet (`gcc *.c -lasound`) and use them:

- `ctl-get hw:0 "TLH "` — read back what is really on the hardware, during a
  stream, without touching volume;
- `pcm-probe hw:0,0` — channel/format constraints (this PCM wants 8 channels at
  the backend and accepts only `S16_LE`);
- `pcm-tone hw:0,0 <ch> <s> <rate> s16 <amp>` — direct ALSA tone, bypassing
  PipeWire; stop `pipewire` first (`pkill -x pipewire`), otherwise
  `hw_params: Cannot allocate memory` just means the PCM is still held.

The device owner is in the room: ask before playing anything at or near full
scale, and prefer silence or a low-amplitude probe for verification.

## Known limits

- Full-scale stereo playback still clicks in the ADSP on this kernel; the 90% cap
  exists because of it.
- The amps' internal `DSP1` firmware does not load on 7.3.7
  (`Legacy support not available`), so speaker protection and DRE are not usable;
  `PCM Source = DSP` is kept only because it matches the vendor routing.
- `msm.ko` (display) is unaffected by all of the above and remains a manual
  override that must be rebuilt after each kernel update.

## Sources

- [`lgs3137/xiaomi-elish-linux`](https://github.com/lgs3137/xiaomi-elish-linux/tree/main) —
  the source of the `sm8250` TDM patches and of the S16 / channel-map fixes used
  here (`kernel/patches/0001`-`0003`), plus the UCM parameters this routing was
  compared against.
- [`gitlab.nura.eco/soc/qualcomm-sm8250/linux`](https://gitlab.nura.eco/soc/qualcomm-sm8250/linux),
  branch `7.3.0-dev` — the `sm8250.c` with TDM support.
- [`web1n/android_device_xiaomi_elish`](https://github.com/web1n/android_device_xiaomi_elish/tree/lineage-23.2/audio) —
  stock `mixer_paths.xml`, the per-corner amplifier slot map.
