# DKMS packages for the elish kernel modules Arch does not build

Arch's `linux-aarch64` either misses these drivers entirely or ships them built
for hardware this tablet does not have. All six packages build against the
headers package and land in `/usr/lib/modules/<kver>/updates/dkms/`, so
`pacman -Syu` rebuilds them through `70-dkms-install.hook` instead of silently
dropping back to the stock modules.

| package | modules | why |
| --- | --- | --- |
| `cs35l41` | `cs_dsp`, `snd-soc-wm-adsp`, `snd-soc-cs35l41`, `-lib`, `-i2c` | Arch disables `SND_SOC_CS35L41_I2C`, which also disables the DSP and firmware loaders the eight amplifiers need |
| `elish-audio` | `snd-soc-sm8250`, `q6asm-dai` | mainline `sm8250` has no TDM support and `q6asm` advertises formats that lose ~36 dB here - see [its README](elish-audio/README.md) and [../../docs/mainline-audio.md](../../docs/mainline-audio.md) |
| `panel-nt36523` | `panel-novatek-nt36523` | CSOT panel driver, mainline only has the binding |
| `nt36523-ts` | `nt36523_ts` | touchscreen; it is a panel follower, so it needs `panel-nt36523` |
| `backlight-ktz8866` | `ktz8866` | backlight controller |
| `bq27xxx` | `bq27xxx_battery`, `bq27xxx_battery_i2c` | gauge; Arch builds no `bq27xxx` at all |

## Install

```sh
sudo scripts/install-dkms.sh            # all of them, in dependency order
sudo scripts/install-dkms.sh cs35l41    # or one by name
```

The script copies each package to `/usr/src/<name>-<version>`, runs
`dkms add`/`build`/`install` and prints `dkms status`. Reboot afterwards: the
modules are loaded at boot and `modprobe -r` will refuse while the card or the
panel is in use.

Check what actually got loaded:

```sh
dkms status
modinfo -n snd-soc-sm8250     # .../updates/dkms/snd-soc-sm8250.ko
ls /sys/class/backlight/      # ktz8866
cat /sys/class/power_supply/*/uevent | grep -E 'POWER_SUPPLY_(NAME|CAPACITY)'
```

## Provenance

The sources are the upstream/mainline files plus the device's DT glue; the
touchscreen, panel and `sm8250` TDM code come from the postmarketOS fork
(`gitlab.nura.eco/soc/qualcomm-sm8250/linux`, branch `7.3.0-dev`), the audio
fixes from [`lgs3137/xiaomi-elish-linux`](https://github.com/lgs3137/xiaomi-elish-linux/tree/main).
Nothing here is Xiaomi's proprietary code: the vendor blobs stay in
`linux-firmware` / the device's own partitions.

`msm.ko` is deliberately absent - the display patch needs the whole
`drivers/gpu/drm/msm` subtree and cannot be built against headers. It stays a
manual override of the stock module.
