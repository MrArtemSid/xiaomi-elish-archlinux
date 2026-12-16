# Bring-up and current limitations

## Wi-Fi: restore scanning first

The cold-boot kernel log identified QCA6390 hw2.0. NetworkManager could scan with a randomized MAC, but activation failed in `prepare` on restoring `00:00:00:00:00:00`. Setting a locally administered connection MAC was tried on two profiles. Disabling scan randomization as part of the same change was followed by loss of visible networks. The latter is not a validated fix: a zero initial MAC can also prevent scan bring-up. Restore scan randomization first while retaining the profile MAC for a minimal A/B test:

```sh
sudo mv /etc/NetworkManager/conf.d/60-elish-wifi.conf /etc/NetworkManager/conf.d/60-elish-wifi.conf.disabled
sudo systemctl restart NetworkManager
nmcli device wifi list --rescan yes ifname wlp1s0
```

Run from the tablet terminal or independent transport: restarting NetworkManager drops SSH. If scanning returns but cold-boot activation still fails, compare the pinned upstream `wlp-mac.service`, `elish-wlan-mac` and `elish-mac-address`: initialize a per-device local MAC *before* NetworkManager manages the device. Never bake in a MAC from another tablet. `scripts/wifi-fix.sh` only applies the profile MAC, leaving scanning unchanged by default. Verify a fresh boot without suspending; read `journalctl -b -u NetworkManager -o short-monotonic`.

After restoring scan randomization and keeping the profile MAC, the test tablet connected to Wi-Fi during boot without a suspend/resume cycle.

## USB NCM (SSH without Wi-Fi)

Install from an administrative shell on the tablet (or into the mounted Arch root via recovery):

```sh
install -Dm755 scripts/elish-usb-ncm /usr/local/sbin/elish-usb-ncm
install -Dm644 config/elish-usb-ncm.service /etc/systemd/system/elish-usb-ncm.service
install -Dm644 config/61-elish-usb-ncm.conf /etc/NetworkManager/conf.d/61-elish-usb-ncm.conf
systemctl enable elish-usb-ncm.service sshd.service
```

In recovery, prefix the paths with the mounted root and use its `multi-user.target.wants` symlinks. Boot Magma 7.2.0. On the host, identify the new `cdc_ncm` interface with `lsusb -t` and `ip -br link`; set `10.11.12.1/24` on that interface, no gateway. Connect to `alarm@10.11.12.2`; verify the SSH host key against the tablet's known key before trusting the new address. The service and SSH connection over USB were verified on hardware.

## Audio

ADSP is running, the `sm8250` ALSA card exists, UCM creates a HiFi Speaker sink, and playback reaches ALSA. None proves audible output. The eight CS35L41 amplifiers logged `Enable(1) failed: -110`. The per-channel `elish` coefficients `29.53.0` were read by the driver, while the generic Cirrus `.wmfw` expected `29.78.0`. A pinned device WMFW override loaded the matching DSP firmware. The original UCM gain of `200` made playback nearly silent; output became audible when it was raised, and the user confirmed it became louder after raising analog gain to `14`. The final profile uses digital `817` (0 dB) and analog `18`, matching the analog setting in [Lineage's mixer XML](https://github.com/web1n/android_device_xiaomi_elish/blob/7635d7a6496f3077c7a91ccdfa607462c9e540ab/audio/mixer_paths_overlay_static.xml#L66-L247). The XML does not establish Android's amplifier digital gain. The final low-level playback test showed an active speaker sink and no new enable timeouts; cold-boot reliability and full-volume playback were not verified. Do not bypass speaker protection or exceed stock analog gain to compensate.

```sh
wpctl status
journalctl -k -b -g 'cs35l41|Algorithm coefficient version|Tertiary TDM' --no-pager
```

### Boot the Arch kernel with the 7.2.0 device tree

The device tree matters more than expected. Booting `linux-aarch64` with the
DTB built from the `7.3.0-dev` fork sources gives `DSI PLL(0) lock failed`
during probe and a SLPI crash-recovery loop, and the machine hard-hangs about a
minute after Steam starts (no trace: interrupts stop before any watchdog can
fire). The very same kernel booted with Magma's `elish-csot.dtb` logs zero PLL
failures, zero SLPI crashes, and Steam ran for minutes with the display, touch,
Wi-Fi, Venus and audio all working.

```sh
sudo cp /boot/magma/elish-csot.dtb /boot/elish/sm8250-xiaomi-elish-magma.dtb
sudo install -Dm644 config/arch-elish-mainline-magmadts.conf /boot/loader/entries/
```

`config/arch-elish-mainline-magmadts.conf` is the entry; keep the Magma kernel
entry next to it as a fallback. The DTS sources of the two fork branches differ
only in charging, USB and regulator nodes - not in `dsi`, `mdss`, `gpu`,
`opp-table` or `thermal` - so the win comes from the compiled 7.2.0 tree
(its fastrpc heap covered `0x80000000`+, no `simple-framebuffer` node), not from
a source-level display change.

### msm.ko: the display patch, as a patch

The display override is a kernel module (`CONFIG_DRM_MSM=m`), but it cannot be a
DKMS package: the patch touches `drivers/gpu/drm/msm` as a whole, so the build
needs a real kernel tree. `patches/drm-msm/0001-drm-msm-dsi-fix-PLL-init-in-bonded-mode.patch`
is the fork's commit `09e4c23` ("Reapply drm/msm: dsi: fix PLL init in bonded
mode") - it drops the early return in `dsi_pll_enable_pll_bias()` and the
`pll_enable_cnt = 1` / `= 0` assignments, so a second bonded link can re-arm the
shared PLL while a disable from either link cannot switch it off underneath the
other one.

```sh
HOST=alarm@elish scripts/build-msm.sh          # fetch source, patch, build, install
```

The script reads the running kernel version from the tablet, downloads the
matching kernel.org tree, takes `.config` and `Module.symvers` from the device,
applies everything in `patches/drm-msm/`, builds `drivers/gpu/drm/msm` and
installs over the stock module (backup: `msm.ko.stock`). Re-run it after every
kernel update - DKMS does not cover this one.

With the 7.2.0 device tree (see above) the stock module may already be enough;
the tablet currently runs the patched one.

### Battery: the gauge needs its charger link removed

With Magma's device tree the fuel gauges sit in
`i2c 0-0055: deferred probe pending: bq27xxx-battery: failed to register battery`
(and the same on `13-0055`), `/sys/class/power_supply` is empty and GNOME shows no
battery at all. The DTB wires each `bq27z561` to the charger's power_supply via
`power-supplies`, and mainline ships no `bq2597x` driver, so that supplier never
registers and the probe defers forever.

```sh
scripts/dtb-drop-gauge-supply.py /boot/magma/elish-csot.dtb /tmp/elish-magma.dtb
sudo install -m644 /tmp/elish-magma.dtb /boot/elish/sm8250-xiaomi-elish-magma.dtb
```

The script decompiles the blob, removes `power-supplies` from the two
`fuel-gauge@55` nodes only (the charger block keeps its own) and recompiles.
After a reboot both gauges register:

```
bq27z561-0  Discharging  88%  4.228 V
bq27z561-1  Discharging  87%  4.229 V
```

### CPU frequency on the mainline kernel

`linux-aarch64` ships `CONFIG_CPU_FREQ_DEFAULT_GOV_PERFORMANCE=y`, so every boot
pins all three clusters at their maximum (`1804800`, `2419200`, `2841600`) and
`schedutil` is never used even though it is built in. `qcom-cpufreq-hw` supports
it fine:

```sh
cat /sys/devices/system/cpu/cpufreq/policy0/scaling_available_governors
# conservative ondemand userspace powersave performance schedutil
echo schedutil | sudo tee /sys/devices/system/cpu/cpufreq/policy*/scaling_governor
```

Make it stick from the boot entry instead of a service - `config/arch-elish-mainline.conf`
already carries `cpufreq.default_governor=schedutil`. The GPU is not affected: it
runs `simple_ondemand` on `3d00000.gpu` (305 MHz idle of 670 MHz max), and so does
UFS.

### Arch's own 7.3.7 kernel

Magma 7.2.0 is not the only option: the stock `linux-aarch64` kernel boots this
tablet, but its `sm8250` machine driver has no TDM support at all, so the ADSP
refuses the port (`AFE enable for port 0x9020 failed -22`). The two missing ASoC
modules ship as a DKMS package, and the amplifier routing has to be forced by
hand. Symptoms, root cause, volume ceiling and verification helpers:
[mainline-audio.md](mainline-audio.md).

### Amps silent after a reboot

A cold boot still leaves all eight amplifiers latched: the card powers them up before they have ever entered hibernate, `cs35l41_global_enable()` times out waiting for `PUP_DONE` during that first enable, and every later playback keeps failing. ALSA routing, UCM, PipeWire and the pinned firmware are correct at that point — the boot log holds 24 `Enable(1) failed: -110` lines and there is no sound. Userspace cannot talk the amps out of it: cycling the card profile (`pactl set-card-profile … off` → `HiFi`), `pactl suspend-sink`, and unbinding/rebinding the eight `cs35l41` I²C devices all return to the same failing state.

What recovers them is one real codec power cycle with the card released: the amps go through runtime suspend, the next power-up re-runs the DSP firmware, and `PUP_DONE` is finally raised. `scripts/amp-powercycle.sh` automates exactly that — it stops the per-user PipeWire/WirePlumber services, drops `autosuspend_delay_ms` to 0 so the amps actually hibernate, restarts the stack, and verifies the result with an inaudible all-zero playback, retrying up to four times. Anything holding the sink (a monitor stream from an open GNOME Sound panel, a browser PCM) keeps the codec awake and blocks the cycle, which is why the stop/start step is not optional.

```sh
install -Dm755 scripts/amp-powercycle.sh /usr/local/sbin/elish-amp-powercycle
install -Dm644 config/elish-amp-powercycle.service /etc/systemd/system/elish-amp-powercycle.service
systemctl daemon-reload
systemctl enable --now elish-amp-powercycle
```

The unit runs 20 s after `gdm`, so a boot still logs its 24 timeouts and then reports `amplifier enable OK on attempt 2`; judge the fix by that line plus audible playback, not by the absence of boot-time timeouts. Rerun it in a live session with `systemctl restart elish-amp-powercycle`. If it reports `giving up after 4 attempts`, close whatever holds the sink and run it again. With no logged-in desktop session the script changes nothing and must be rerun after login.

## Sensors

`iio-sensor-proxy` holds one CPU core at ~99% from boot while serving nothing: `net.hadess.SensorProxy` reports `HasAccelerometer: false`, `HasAmbientLight: false` and `HasProximity: false`, and the only IIO devices are PMIC ADCs. The accelerometer and light sensor sit behind SLPI, which crash-loops (`PDM: service 'sensor_process' crash ... dog_virtual_user`, `remoteproc0: crash detected in slpi`, 32 times in 20 minutes on the test unit), so the daemon endlessly reconnects to the fastrpc devices that pull it in (`WantedBy=sys-devices-virtual-misc-fastrpc-*.device`).

Auto-rotate and auto-brightness are already dead in that state, so masking the unit costs nothing:

```sh
sudo systemctl mask --now iio-sensor-proxy
```

The unit is `static`, so `disable` does nothing. The stop may hang past its timeout — the daemon ignores SIGTERM while blocked in a fastrpc call — and ends in state `failed` with the process gone, which is the expected result. Revert with `sudo systemctl unmask --now iio-sensor-proxy` once SLPI and the sensors work again. Diagnose with:

```sh
gdbus call --system --dest net.hadess.SensorProxy --object-path /net/hadess/SensorProxy --method org.freedesktop.DBus.Properties.GetAll net.hadess.SensorProxy
journalctl -b -g 'crash detected in slpi|sensor_process' --no-pager | tail
```

## Sleep

Mainline on SM8250 only offers `s2idle` (`cat /sys/power/mem_sleep` shows
`[s2idle]`; the firmware does not advertise PSCI `SYSTEM_SUSPEND`). The tablet
still drains fast asleep because several drivers keep votes in the RPMh sleep
set, so the SoC never reaches XO shutdown or DDR self-refresh. The stock 4.19
kernel does not have this problem: its `qcom,lpm-levels` (cluster `llcc-off`,
psci-mode `0xC24`), `CONFIG_QCOM_SMP2P_SLEEPSTATE`, and `CONFIG_CNSS2` /
`CONFIG_PCI_MSM` Wi-Fi handoff release everything properly.

The kernel blockers are collected in
[`patches/sm8250-s2idle/`](../patches/sm8250-s2idle/README.md): camcc, the
DSI PHY and the UFS lane-clock APIs hold `bi_tcxo` (XO) prepares, the
CPU→DDR interconnect votes stay in the sleep set, q6afe leaks LPASS core
votes, `dwc3-qcom-legacy` keeps its DDR vote after resume, PCIe PARF
interrupts block collapse, and the LPASS LPI pinctrl stays runtime-active.
The set is built into the tablet's `/boot/Image-sleep` (Arch 7.3.7 kernel
with the rebased patches; the boot DTB has the CPU interconnect tags set to
3); the same set applies to `linux-sm8250-7.2.0_git20261010`.

Three things have a userspace fix:

- **USB wakeup**: with USB wakeup enabled, the DWC3 host suspend path skips
  `dwc3_core_exit()` and the SNPS HS PHYs keep their RPMH XO (`bi_tcxo`)
  prepare across suspend, so the RPMh sleep TCS never gets
  `xo.lvl=0` (`addr 0x300a0`). The hook disables USB wakeup for the four
  `a600000/a6f8800/a800000/a8f88000` platform devices before suspend and
  restores it after resume; then `bi_tcxo` reaches prepare count 0 and the
  suspend trace shows `rpmh_send_msg ... tcs(m): 2 [sleep] addr: 0x300a0
  data: 0x0`.

- **Wi-Fi and Bluetooth**: QCA6390 keeps drawing during s2idle. Keeping it
  associated needs the ADSP PCIe handoff that stock has (`cnss2` +
  `pci-msm`), which mainline lacks. The hook blocks the `wlan` and `bluetooth`
  rfkill radios before suspend and restores exactly those it changed after
  resume; an open `hci0` keeps the shared `qca6390-pmu` pwrseq rails and their
  parent SMPS rails enabled. On a Retroid Pocket 5 (same SM8250/QCA6390) the
  Wi-Fi hook alone measured 104 → 52 mA; Wi-Fi reconnects a few seconds after
  wake.
- **QCA6390 Bluetooth bring-up (boot race + BD address)**: two independent
  issues kept Bluetooth from working. First, `pwrseq-qcom-wcn`'s `wlan` target
  only raised `WLAN_EN`; on elish the QCA6390 PCIe link only trains with
  `BT_EN` also high, so if `pci_pwrctrl` probed before `hci_uart` the link came
  up as `Device not found`, the failure path powered `WLAN_EN` back down, and
  the later BT firmware read timed out (`command 0xfc00 tx timeout`). Patch
  `1200` makes the QCA6390 `wlan` target depend on the `bluetooth-enable`
  unit, so PCIe power-on asserts both enables and the boot order no longer
  matters. Second, the controller reports a zero/default BD address; with no
  `local-bd-address` in DT the kernel sets `HCI_UNCONFIGURED` and BlueZ never
  creates `/org/bluez/hci0`. Patch `1201` adds a locally administered address
  (`02:42:45:4c:49:53`, DT bytes `[53 49 4c 45 42 02]`); the same property was
  added to the boot DTB `/boot/elish/sm8250-xiaomi-elish-magma-s2idle.dtb`
  (backup `.bak` kept alongside). With both in place `QCA setup on UART is
  completed` is followed by a `Powered=true` `/org/bluez/hci0` adapter and the
  `qca6390` PCIe endpoint/`ath11k` probe succeeds at boot.
- **Gaming profile**: `scripts/elish-game-mode` (root helper) and
  `scripts/elish-game-wrapper` (user wrapper) reduce contention from the
  x86→ARM FEX + Proton stack. Wrapper keeps CPU on `schedutil` (Pocknix-style
  scx_lavd option; `--cpu performance` is available for A/B) and leaves GPU on
  `simple_ondemand` by default (`--gpu performance` pins the GPU at 670 MHz),
  stops `localsearch-3`, `gnome-software`, `waydroid-container` and lowers
  `steamwebhelper` priority while the game runs, restores governors/priority
  on exit, and defaults `DXVK_FRAME_RATE=60` (override with an environment
  variable). Install both, then use Steam launch option (`sudo
  scripts/install-game-mode.sh`):
  (The game profile also lifts the GPU `min_freq` to the first OPP >= 75% of
  max while active, mirroring Pocknix's `gpu_min = 0.75` floor for
  `simple_ondemand` under FEX on A650 — 525 MHz on elish's 670 MHz top OPP.)
  It also runs an affinity watcher: all game threads are constrained to the
  big+prime cluster (`CPU4-7`) and the main game thread is pinned to the prime
  core (`CPU7`), leaving little cores `0-3` to GNOME/Steam. On the test tablet
  the main thread moved from big CPU4 at 2.42 GHz to CPU7 at 2.84 GHz, render
  and DXVK threads stayed on CPU4-6, and the game became visibly smoother
  (CPU7 was previously idling at 844 MHz). The watcher re-applies every 2 s
  because threads created by the pinned main thread inherit CPU7 only.

  ```text
  elish-game-wrapper %command%
  ```

  To test a less aggressive CPU profile, keep `schedutil` and only pin the GPU
  at 670 MHz (the GPU has only `simple_ondemand`/`performance`/`powersave`/
  `userspace`; `performance` removes the 50 ms `simple_ondemand` ramp):
  ```text
  elish-game-wrapper --cpu schedutil --gpu performance %command%
  ```
  The wrapper accepts `--cpu <governor>` and `--gpu <governor>`, saves the
  active governors in `/run/elish-game-mode` and restores them on exit.

  Or for an explicit 1080p→2560×1600 60 fps gamescope presentation path:

  ```text
  elish-game-wrapper --gamescope %command%
  ```

  Also disable the Steam in-game overlay in Steam settings; it preloads
  `gameoverlayrenderer` into Proton/FEX. The panel remains 120 Hz; capping the
  game at 60 fps halves the translated render workload on Adreno 650.
- **Backlight (KTZ8866)**: an attempt to drop LCD bias, the enable GPIO and
  both ±5.5 V rails at brightness 0 left the panel dark on resume (backlight
  on, no image) because the bias was restored too late before `drm_panel` prepare. It was reverted; keep ktz8866 untouched unless the bias is
  restored in a panel follower before `panel_prepare()`.
- **CS35L41 speaker amps**: runtime suspend now hibernates the amps with
  `IRQ1_MASK1..4` masked and the runtime IRQ disabled, so the DSP mailbox
  ping-pong stops (all eight amps `runtime_status=suspended`, cs35l41 IRQ count
  stays flat). Runtime resume exits hibernate whenever `hibernated` is set, even
  when DAPM cleared `cs_dsp.running/booted` during system sleep, restores the
  IRQ masks, syncs the register cache and reloads the protection DSP firmware
  through `wm_adsp_power_up()` if DAPM powered it down. System sleep uses
  `pm_runtime_force_suspend/resume`. Verified on 7.3.7 `#3`: an s2idle cycle
  leaves all amps suspended, `DSP1 running=Y booted=Y`, no cs35l41/Enable
  errors on wake, and a forced runtime resume clears `hibernating`. The LPASS
  VA macro `1142` runtime-PM clock patch remains reverted; re-evaluate it
  separately for sleep current.
- **RPMhPD/ICC `sync_state()` clamp**: `qcom-rpmhpd` never ran `sync_state()`
  because the enabled DT nodes `ad00000.clock-controller` (camcc, driver not
  built), `1dfa000.crypto` (QCE), `ac6a000.camss` and `793000.rng` had no
  bound driver. Until `sync_state()` completes, `rpmhpd_aggregate_corner()`
  clamps every power domain's sleep corner to the maximum, and ICC keeps
  `init_avg/init_peak = INT_MAX` floors. Adding
  `fw_devlink.sync_state=timeout` to the kernel command line forces
  `sync_state()` after the deferred-probe timeout (`state_synced=1`, no
  `2147483647` entries in `interconnect_summary`); measured drain fell from
  ~100 mA to ~60 mA. The proper fix is to enable `CONFIG_SM_CAMCC_8250` (with
  patch 1097), `CONFIG_CRYPTO_DEV_QCE` (with patch 1148) and
  `CONFIG_HW_RANDOM_QCOM`, or disable the unused camcc/camss/crypto/rng DT
  nodes.
- **SLPI**: its firmware crash-loops every ~40 s on mainline (see Sensors), so
  keep the remoteproc stopped. The service disables recovery and stops the
  `slpi` remoteproc at boot; verify every remoteproc ends as
  `state=offline recovery=disabled`.

Install the hooks and service on the tablet from a checkout (root):

```sh
sudo scripts/install-sleep-fixes.sh
```

That installs `/usr/lib/systemd/system-sleep/40-elish-usb-wakeup.sh`,
`/usr/lib/systemd/system-sleep/50-elish-wifi-rfkill.sh`,
`/usr/local/sbin/elish-slpi-off` with `config/elish-slpi-off.service`, enables
the service, and masks `iio-sensor-proxy` if present.

Verify with a timed suspend and the battery gauge:

```sh
cat /sys/power/mem_sleep
sudo rtcwake -m no -s 120 && sudo systemctl suspend
# before/after: charge_now in /sys/class/power_supply/*/
```

Once the kernel patches are built into the running kernel, the clock votes
should also be gone during suspend:

```sh
cat /sys/kernel/debug/clk/cam_cc_xo_clk_src/clk_prepare_count   # 0
cat /sys/kernel/debug/clk/disp_cc_mdss_ahb_clk/clk_prepare_count
cat /sys/kernel/debug/clk/bi_tcxo/clk_prepare_count
cat /sys/kernel/debug/wakeup_sources
# trace clk:clk_unprepare + rpmh:rpmh_send_msg: [sleep] addr 0x300a0 data 0x0
```

Reference numbers from pocknix on SM8250: the full s2idle stack 62.7 → 47.9 mA
(Flip 2); the Wi-Fi rfkill hook alone 104 → 52 mA (RP5).

## Recovery / desktop

On the test tablet, slot `a` enters existing Lineage recovery (`fastboot set_active a` followed by `fastboot reboot recovery`); slot `b` boots Mu-Silicium. Verify actual slots before using these commands elsewhere. Confirm root and resolve block devices by name in recovery; never assume partition numbers. If an old recovery refuses ext4 read-write with `orphan_present` or `needs_recovery`, use modern native ARM64 e2fsprogs to replay and verify the journal while it is unmounted; do not strip ext4 features from a live filesystem. For offline desktop setup bind `/dev`, mount `/proc`, set a valid clock in recovery, initialize the Arch Linux ARM keyring and stage signed packages with a coherent repository DB. Keep `/boot` unmounted and skip replacing the known-good kernel. Cleanly unmount before reboot.

## Black screen before GNOME

UEFI loading systemd-boot, booting Linux with the correct DTB, mounting root, and getting a graphical login are separate checkpoints. The generic ALARM 7.1.6 booted to initramfs but the working display was obtained using Magma 7.2.0 and early Adreno firmware. `earlycon=efifb` can give early screen logs. A separate generic-kernel diagnostic initramfs with a CDC ACM gadget exposed `/dev/ttyACM*` and streamed `/dev/kmsg`; it offered no login shell. Magma's release kernel does not enable `g_serial`; do not assume the same USB port is available there.
