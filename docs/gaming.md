# Games on Adreno 650 (Turnip) under ARM64 Steam

The tablet has no x86 CPU: Windows titles run through the ARM64 Steam client, and
what limits the catalogue far more than the emulation layer is the GPU feature set.

## What is verified

Steam ARM64 plus the automatic compatibility mapping `proton_experimental_arm64`
(`Proton Experimental (ARM64)` inside `SteamLinuxRuntime_4-arm64`) does start
x86-64 Windows builds - the ARM64 Proton carries its own FEX integration. With
Lobotomy Corporation (appid 568220) the prefix was created, DXVK initialised, the
game kept a live process (60 threads, ~110% CPU) and then exited with code 0.

## The blocker: DXVK 3.x versus Turnip

Host Vulkan is fine - `vulkaninfo --summary` reports one device,
`Turnip Adreno (TM) 650`, apiVersion 1.3 - but Turnip does not expose
`storageBuffer8BitAccess`, which DXVK 2.x/3.x treats as mandatory for every
adapter. The game dies in this exact sequence:

```
info: Found device: Turnip Adreno (TM) 650 (turnip Mesa driver 26.2.0)
info:   Skipping: Device does not support required feature 'storageBuffer8BitAccess'
info: Found device: llvmpipe (LLVM 22.1.8, 256 bits)
info:   Skipping: Software driver
warn: DXVK: No adapters found. Please check your device filter settings
err:  Failed to initialize DXVK
```

The player sees the game close instantly: Proton starts, the prefix is set up, then
the renderer is refused. Confirm the hardware limit before blaming Steam:

```sh
vulkaninfo | grep storageBuffer8BitAccess     # storageBuffer8BitAccess = false
```

## Fallback: DXVK 1.10.3 beside the game

1.10.3 still carries the fallback for that feature, and app-local native DLLs are
picked up by the game process without any launch options:

```sh
scripts/dxvk-fallback.sh "$HOME/.local/share/Steam/steamapps/common/<GameDir>"
```

Verify which build is actually live in the running game:

```sh
grep -oE '/[^ ]*(d3d11|dxgi|d3d9)\.dll' /proc/$(pgrep -f '<Game>.exe' | head -1)/maps | sort -u
```

Steam file validation and game updates delete these files; re-run the script
afterwards. Keep a copy outside the game directory if you expect updates.

## The separate FEX compatibility tool

Forcing the x86-64 `Proton Experimental` (`proton_experimental`) instead of the
ARM64 build routes everything through the `FEX` tool (appid 3127680). That tool
writes `compatdata/<appid>/fex-emu/Config.json`, but FEX reads only
`$HOME/.fex-emu/Config.json`, and its bundled rootfs depot is empty in the
OS-provided FEX/Mesa layout, so every launch aborts with:

```
Invalid or Unsupported elf file. This is likely due to a misconfigured x86-64 RootFS
Current RootFS path set to ''
```

`scripts/fex-emu-config.sh [rootfs]` writes the missing config and checks that
FEX can execute an x86-64 binary. Note that the Steam-provided app config
(`FEX_APP_CONFIG`, an empty `Config` object) merges on top and does not clear
`RootFS`. This path is only needed when the ARM64 Proton build is not used; it is
also the only way to reach a specific x86-64 Proton version.

## Kernel limits

Proton titles want a far larger map count than the Arch default of 1048576
(`/usr/lib/sysctl.d/10-arch.conf`):

```sh
sudo install -Dm644 config/99-max-map-count.conf /etc/sysctl.d/99-max-map-count.conf
sudo sysctl --system
```

`sysctl --system` prints the old value while applying `10-arch.conf` and the new
one last from the `99-` file; check the final value with `sysctl -n vm.max_map_count`.

## Limits

- One title is verified. Games that require DXVK 2.x/3.x features, native Vulkan,
  or 8-bit storage buffers in their own shaders will still fail on this GPU.
- Software rendering (`llvmpipe`) is present in the container but DXVK skips it,
  and it is far too slow for anything interactive.
- The sensor proxy must stay masked while SLPI crash-loops; see
  [bring-up notes](bringup.md#sensors).
