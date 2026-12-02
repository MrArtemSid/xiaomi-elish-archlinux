# elish-audio: the two ASoC modules Arch's kernel is missing

Mainline has no TDM support in the `sm8250` machine driver, and its `q6asm`
playback DAI advertises formats that lose about 36 dB on this ADSP. Without
these two modules the ADSP refuses the TERTIARY_TDM port
(`AFE enable for port 0x9020 failed -22`) and the eight CS35L41 amplifiers stay
silent no matter what userspace does.

The modules are a DKMS package so that a `pacman -Syu` of `linux-aarch64`
rebuilds them instead of silently reverting to the stock, silent ones.

| module | source | change |
| --- | --- | --- |
| `snd-soc-sm8250` | `sm8250.c` | fork `7.3.0-dev` version: `TDM_BCLK_RATE`, `tdm_slot_offset[8]`, `sm8250_tdm_snd_hw_params()` with `set_tdm_slot(8 slots, 32 bit)` + channel maps, `TERTIARY_TDM_RX_0` / `PRIMARY_TDM_RX_0` cases, plus the stock per-corner amp slot map (TL 0/4, TR 1/5, BL 2/6, BR 3/7) |
| `q6asm-dai` | `q6asm-dai.c` | playback restricted to `S16_LE`; the S24/S32 conversion path on this ADSP is ~36 dB quieter |

Vendored headers (`common.h`, `sdw.h`, `usb_offload_utils.h`, `qdsp6/*.h`) are
the in-tree local headers these sources include — Arch's `linux-aarch64-headers`
ships only `include/`, so an out-of-tree build cannot find them otherwise.

## Install

```sh
sudo mkdir -p /usr/src/elish-audio-1.0
sudo cp -a dkms/elish-audio/. /usr/src/elish-audio-1.0/
sudo dkms add -m elish-audio -v 1.0
sudo dkms build -m elish-audio -v 1.0
sudo dkms install -m elish-audio -v 1.0
```

`dkms install` writes to `/usr/lib/modules/<kver>/updates/dkms/`, which depmod
prefers over the stock tree, so nothing under `kernel/` is touched. Reboot to
load them; `modprobe -r snd_soc_sm8250` fails with `Module ... is in use` while
the sound card is bound.

```sh
sudo dkms status
modinfo -n snd-soc-sm8250        # must point at .../updates/dkms/...
journalctl -k -b | grep -c 'AFE enable for port'   # 0 after the fix
```

`70-dkms-install.hook` and `70-dkms-upgrade.hook` come with the `dkms` package
and rebuild for every new kernel version automatically.

## Not covered here

`msm.ko` (the display patch for the bonded-DSI PLL) needs the whole
`drivers/gpu/drm/msm` subtree and cannot be built against headers; it stays a
manual override of the stock module and must be rebuilt by hand after a kernel
update.

## Provenance

- `sm8250.c` from `gitlab.nura.eco/soc/qualcomm-sm8250/linux`, branch `7.3.0-dev`.
- `q6asm-dai.c` patch and the amp channel map from
  [`lgs3137/xiaomi-elish-linux`](https://github.com/lgs3137/xiaomi-elish-linux/tree/main),
  `kernel/patches/0001` and `0002`.
- Stock slot mapping cross-checked against LineageOS
  `android_device_xiaomi_elish`, `audio/mixer_paths.xml`, path `speaker1`.
