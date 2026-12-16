# Arch Linux ARM on Xiaomi Mi Pad 5 Pro (elish CSOT)

Mu-Silicium → ARM64 systemd-boot → Arch Linux ARM with the distro's own
`linux-aarch64` kernel (7.3.7) + DKMS modules for the hardware mainline does not
cover → ext4 `linux` → GNOME. The Magma 7.2.0 kernel is still installed as a
fallback boot entry, and it is what the bootstrap image installs. This is not the
Android ABL installation path. Do not flash Magma's Android `boot.img` over
Mu-Silicium. BOE is not supported by these scripts.

## Kernel modules Arch does not build

Six DKMS packages (codec stack, TDM machine driver, panel, touchscreen, backlight,
gauge) live in [dkms/](dkms/README.md); `sudo scripts/install-dkms.sh` installs all
of them in dependency order and they rebuild automatically on kernel updates.
`msm.ko` (display) is not among them - it needs the whole `drivers/gpu/drm/msm`
subtree, so it stays a patch plus `scripts/build-msm.sh` instead.

Mainline audio - why the ADSP refuses the TDM port, the amplifier routing, the
volume ceiling and the verification helpers: [docs/mainline-audio.md](docs/mainline-audio.md).
The CPU governor also needs a look after switching kernels: Arch boots with
`performance` and pins every cluster at its maximum - see
[docs/bringup.md](docs/bringup.md#cpu-frequency-on-the-mainline-kernel).

Sleep drains fast on mainline because SM8250 stays in s2idle with leaked RPMh
sleep votes; the patch set and the Wi-Fi/SLPI userspace fixes are in
[docs/bringup.md](docs/bringup.md#sleep).

## Build and install

1. Start with a bootable Mu-Silicium slot and independent recovery with root ADB. This guide assumes existing `linux` and `cust` partitions; it does not create, resize, or discover safe boundaries for them. Replacing either partition destroys its previous contents. Back up data and both GPT tables before changing anything.
2. On a Linux host with `curl`, `unpack_bootimg`, `python3`, `cpio`, `bsdtar`, `llvm-objdump`, `dtc`, `dosfstools`, `mtools`, `e2fsprogs` (libarchive-enabled), `uuidgen` and Android sparse tools, run:

   ```sh
   scripts/build-images.sh /path/to/ArchLinuxARM-aarch64-latest.tar.gz ./out-elish
   (cd out-elish && sha256sum -c SHA256SUMS)
   ```

   The exact ALARM archive is SHA-256 pinned. The mutable `latest` URL may no longer serve this version; keep the original archive. Magma inputs are pinned to release `26/11/05`, with the kernel config/patches compared against commit `613ef4d239c72cc192d5dc07a205769553da0313`. Third-party binaries and firmware are fetched or supplied locally, not redistributed here. The script writes image files, never block devices.
3. In recovery inspect the live GPT and confirm `cust` is ESP type `c12a7328-f81f-11d2-ba4b-00a0c93ec93b`. If converting `cust`, back up both GPT copies and change **only its type**, keeping label, partition GUID and boundaries. Use a GPT tool that understands the device's logical-sector size (4096 on the test tablet); read back both tables. Never reuse raw sector offsets from another tablet. Confirm that the kernel sees `PARTNAME=linux`; the Magma initramfs locates the root by that name. Do not touch `userdata`.
4. From bootloader fastboot check `getvar product`, `current-slot`, `partition-size:linux`, `partition-size:cust` and `max-download-size`. Pass the tablet's actual serial (`SERIAL`). Flash only after confirming identity and sizes, and verify all chunks report `Writing ... OKAY`:

   ```sh
   fastboot -s "$SERIAL" -S 128M flash linux out-elish/linux.simg
   fastboot -s "$SERIAL" flash cust out-elish/cust-esp.img
   ```

   FAT32 uses a 384 MiB image, 4 KiB sectors and 98,080 data clusters. A 256 MiB FAT image with 4 KiB sectors can be too small for the EDK II FAT32 driver's minimum. The loader is `EFI/BOOT/BOOTAA64.EFI`. The root mounts it as `/boot`; keep fallback entries when applying later updates to a working tablet. `build-images.sh` produces a clean ESP, not a byte-for-byte clone of the live ESP with prior diagnostic entries.
5. Boot the Mu-Silicium slot. Change any default passwords locally. Network and audio troubleshooting: [docs/bringup.md](docs/bringup.md).

## Switching from Magma to the Arch kernel

The bootstrap image boots Magma 7.2.0, which needs no DKMS. The daily driver is
Arch's own kernel, because it is the one pacman upgrades:

```sh
sudo pacman -S --needed linux-aarch64 linux-aarch64-headers dkms
sudo scripts/install-dkms.sh                 # from a checkout of this repository
```

`linux-aarch64` writes `/Image` and `/initramfs-linux.img` to the ESP. Add the
device tree and the boot entry, keeping the Magma entry as a fallback:

```sh
sudo install -Dm644 sm8250-xiaomi-elish-csot-dkms.dtb /boot/elish/
sudo install -Dm644 config/arch-elish-mainline.conf /boot/loader/entries/
printf 'default arch-elish-mainline.conf\ntimeout 3\neditor no\n' | sudo tee /boot/loader/loader.conf
sudo bootctl list
```

The ESP is only 384 MiB: drop `/boot/dtbs` (the other platforms' device trees)
and any stale kernels before adding a second one. After every `pacman -Syu` that
bumps the kernel, DKMS rebuilds its twelve modules by itself; `msm.ko` has to be
rebuilt and reinstalled by hand.

## Desktop and applications

With working connectivity, run `scripts/postinstall.sh` as root. It enables GDM, NetworkManager, PipeWire/WirePlumber, password-required wheel sudo and zram (`ram / 2`, `zstd`). This uses current signed ALARM repositories, not a frozen package mirror. `manifests/gnome-transaction.txt` records the historical package plan, not a guarantee of continued availability. For offline installation, supply packages and detached signatures from one coherent snapshot and install in a native ARM64 chroot; see the bring-up notes.

Run `scripts/audio-firmware.sh` as root and `scripts/audio-ucm.sh` as the desktop user; the latter installs the UCM tree with the amplifier values this device needs (`Digital 800`, `Analog 18`, `PCM Soft Ramp 15ms`, `DRE off`). Install `config/elish-audio-ucm.service` to apply the routing at boot and after the codec powers down, and `config/elish-volume-cap.service` with `scripts/volume-cap.sh` to keep the sink at 90%: at full scale the ADSP clips and the right channel clicks. `scripts/amp-powercycle.sh` + `config/elish-amp-powercycle.service` still bring the eight amplifiers up after a cold boot. Details, including what is not verified yet: [docs/mainline-audio.md](docs/mainline-audio.md).

Run `scripts/install-apps.sh` as the desktop user (optionally specify `firefox vscode onlyoffice steam`). Firefox, VS Code and ONLYOFFICE started on the original tablet. Steam bootstrap/update works; the client needed `libgtk-x11-2.0.so.0` before `steamui.so` would load. Sign-in and one x86-64 title were then verified: `Proton Experimental (ARM64)` starts x86-64 Windows builds through its own FEX integration, but DXVK 2.x/3.x refuses Turnip on Adreno 650 (no `storageBuffer8BitAccess`), so a DXVK 1.10.3 fallback and a raised `vm.max_map_count` are required — see [the gaming notes](docs/gaming.md). Do not install x86 packages into the ARM64 host; use a trusted ARM64 GTK2 provider if available. A native Vulkan ICD for Adreno (Turnip) is separate from the Steam client, and game translation/runtime is another step.
