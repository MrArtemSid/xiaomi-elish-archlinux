# Arch Linux ARM on Xiaomi Mi Pad 5 Pro (elish CSOT)

Mu-Silicium → ARM64 systemd-boot → Magma Linux 7.2.0 EFI stub + CSOT DTB (`acpi=off`) → ext4 `linux` → GNOME. This is not the Android ABL installation path. Do not flash Magma's Android `boot.img` over Mu-Silicium. BOE is not supported by these scripts.

## Kernel modules Arch does not build

Six DKMS packages (codec stack, TDM machine driver, panel, touchscreen, backlight,
gauge) live in [dkms/](dkms/README.md); `sudo scripts/install-dkms.sh` installs all
of them in dependency order and they rebuild automatically on kernel updates.
Mainline audio bring-up and its pitfalls: [docs/mainline-audio.md](docs/mainline-audio.md).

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

## Desktop and applications

With working connectivity, run `scripts/postinstall.sh` as root. It enables GDM, NetworkManager, PipeWire/WirePlumber, password-required wheel sudo and zram (`ram / 2`, `zstd`). This uses current signed ALARM repositories, not a frozen package mirror. `manifests/gnome-transaction.txt` records the historical package plan, not a guarantee of continued availability. For offline installation, supply packages and detached signatures from one coherent snapshot and install in a native ARM64 chroot; see the bring-up notes.

Run `scripts/audio-firmware.sh` as root and `scripts/audio-ucm.sh` as the desktop user. The latter enables the HiFi speaker route with the CS35L41 DSP protection active, 0 dB digital gain (`817`), and analog gain `18` as in the Lineage device configuration. A cold boot then leaves all eight amplifiers latched, so also install `scripts/amp-powercycle.sh` with `config/elish-amp-powercycle.service` to bring them up once per boot. Speaker output was confirmed during gain tuning and after a cold boot with that unit; see the [audio notes](docs/bringup.md#audio) for the remaining verification limits.

Run `scripts/install-apps.sh` as the desktop user (optionally specify `firefox vscode onlyoffice steam`). Firefox, VS Code and ONLYOFFICE started on the original tablet. Steam bootstrap/update works; the client needed `libgtk-x11-2.0.so.0` before `steamui.so` would load. Sign-in and one x86-64 title were then verified: `Proton Experimental (ARM64)` starts x86-64 Windows builds through its own FEX integration, but DXVK 2.x/3.x refuses Turnip on Adreno 650 (no `storageBuffer8BitAccess`), so a DXVK 1.10.3 fallback and a raised `vm.max_map_count` are required — see [the gaming notes](docs/gaming.md). Do not install x86 packages into the ARM64 host; use a trusted ARM64 GTK2 provider if available. A native Vulkan ICD for Adreno (Turnip) is separate from the Steam client, and game translation/runtime is another step.
