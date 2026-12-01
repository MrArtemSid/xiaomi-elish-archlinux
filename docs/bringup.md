# Bring-up and current limitations

## Wi-Fi: restore scanning first

The cold-boot kernel log identified QCA6390 hw2.0. NetworkManager could scan with a randomized MAC, but activation failed in `prepare` on restoring `00:00:00:00:00:00`. Setting a locally administered connection MAC was tried on two profiles. Disabling scan randomization as part of the same change was followed by loss of visible networks. The latter is not a validated fix: a zero initial MAC can also prevent scan bring-up. Restore scan randomization first while retaining the profile MAC for a minimal A/B test:

```sh
sudo mv /etc/NetworkManager/conf.d/60-elish-wifi.conf /etc/NetworkManager/conf.d/60-elish-wifi.conf.disabled
sudo systemctl restart NetworkManager
nmcli device wifi list --rescan yes ifname wlp1s0
```

Run from the tablet terminal or independent transport: restarting NetworkManager drops SSH. If scanning returns but cold-boot activation still fails, compare the pinned upstream `wlp-mac.service`, `elish-wlan-mac` and `elish-mac-address`: initialize a per-device local MAC *before* NetworkManager manages the device. Never bake in a MAC from another tablet. `scripts/wifi-fix.sh` only applies the profile MAC, leaving scanning unchanged by default. Verify a fresh boot without suspending; read `journalctl -b -u NetworkManager -o short-monotonic`.

## Audio

ADSP is running, the `sm8250` ALSA card exists, UCM creates a HiFi Speaker sink, and playback reaches ALSA. None proves audible output. The eight CS35L41 amplifiers logged `Enable(1) failed: -110`. The per-channel `elish` coefficients `29.53.0` were read by the driver, while the generic Cirrus `.wmfw` expected `29.78.0`. A pinned device WMFW override was installed but audible sound was still absent after reboot. Capture a fresh kernel log after playback; confirm the actual loaded firmware and coefficient version before making further changes. Do not bypass speaker protection or increase gain to compensate.

```sh
wpctl status
journalctl -k -b -g 'cs35l41|Algorithm coefficient version|Tertiary TDM' --no-pager
```

## Recovery / desktop

On the test tablet, slot `a` enters existing Lineage recovery (`fastboot set_active a` followed by `fastboot reboot recovery`); slot `b` boots Mu-Silicium. Verify actual slots before using these commands elsewhere. Confirm root and resolve block devices by name in recovery; never assume partition numbers. If an old recovery refuses ext4 read-write with `orphan_present` or `needs_recovery`, use modern native ARM64 e2fsprogs to replay and verify the journal while it is unmounted; do not strip ext4 features from a live filesystem. For offline desktop setup bind `/dev`, mount `/proc`, set a valid clock in recovery, initialize the Arch Linux ARM keyring and stage signed packages with a coherent repository DB. Keep `/boot` unmounted and skip replacing the known-good kernel. Cleanly unmount before reboot.

## Black screen before GNOME

UEFI loading systemd-boot, booting Linux with the correct DTB, mounting root, and getting a graphical login are separate checkpoints. The generic ALARM 7.1.6 booted to initramfs but the working display was obtained using Magma 7.2.0 and early Adreno firmware. `earlycon=efifb` can give early screen logs. A separate generic-kernel diagnostic initramfs with a CDC ACM gadget exposed `/dev/ttyACM*` and streamed `/dev/kmsg`; it offered no login shell. Magma's release kernel does not enable `g_serial`; do not assume the same USB port is available there.
