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

## Recovery / desktop

On the test tablet, slot `a` enters existing Lineage recovery (`fastboot set_active a` followed by `fastboot reboot recovery`); slot `b` boots Mu-Silicium. Verify actual slots before using these commands elsewhere. Confirm root and resolve block devices by name in recovery; never assume partition numbers. If an old recovery refuses ext4 read-write with `orphan_present` or `needs_recovery`, use modern native ARM64 e2fsprogs to replay and verify the journal while it is unmounted; do not strip ext4 features from a live filesystem. For offline desktop setup bind `/dev`, mount `/proc`, set a valid clock in recovery, initialize the Arch Linux ARM keyring and stage signed packages with a coherent repository DB. Keep `/boot` unmounted and skip replacing the known-good kernel. Cleanly unmount before reboot.

## Black screen before GNOME

UEFI loading systemd-boot, booting Linux with the correct DTB, mounting root, and getting a graphical login are separate checkpoints. The generic ALARM 7.1.6 booted to initramfs but the working display was obtained using Magma 7.2.0 and early Adreno firmware. `earlycon=efifb` can give early screen logs. A separate generic-kernel diagnostic initramfs with a CDC ACM gadget exposed `/dev/ttyACM*` and streamed `/dev/kmsg`; it offered no login shell. Magma's release kernel does not enable `g_serial`; do not assume the same USB port is available there.
