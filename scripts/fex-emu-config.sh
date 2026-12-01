#!/usr/bin/env bash
# Write ~/.fex-emu/Config.json so the FEX-Emu compatibility tool (appid 3127680)
# can start the x86-64 Steam Linux Runtime and x86-64 Proton.
#
# The tool only writes compatdata/<appid>/fex-emu/Config.json, while FEX itself
# reads $HOME/.fex-emu/Config.json. With the bundled rootfs depot empty (the
# OS-provided FEX/Mesa layout) FEX aborts with
# "Invalid or Unsupported elf file ... Current RootFS path set to ''".
set -euo pipefail
rootfs=${1:-$HOME/.local/share/fex-emu/RootFS/ArchLinux}
fex=$HOME/.local/share/Steam/steamapps/common/FEX-Emu
[[ -d $rootfs/usr/lib ]] || { echo "No x86-64 rootfs at $rootfs (FEXRootFSFetcher downloads one)" >&2; exit 1; }
[[ -d $fex/usr/bin ]] || { echo "FEX-Emu compat tool is not installed under $fex" >&2; exit 1; }
install -d "$HOME/.fex-emu"
printf '{\n  "Config": {\n    "X87ReducedPrecision": "1",\n    "RootFS": "%s/",\n    "ThunkHostLibs": "%s/usr/lib/aarch64-linux-gnu/fex-emu/HostThunks",\n    "ThunkGuestLibs": "%s/usr/share/fex-emu/GuestThunks",\n    "ProfileStats": "1"\n  }\n}\n' "$rootfs" "$fex" "$fex" > "$HOME/.fex-emu/Config.json"
cat "$HOME/.fex-emu/Config.json"
FEX_PORTABLE=1 "$fex/usr/bin/FEXBash" -c 'uname -m'
