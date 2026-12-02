#!/usr/bin/env python3
"""Strip `power-supplies` from the elish fuel-gauge nodes in a device tree blob.

Magma's DTB wires each bq27z561 to the charger's power_supply (`power-supplies`).
Mainline has no bq2597x driver, so that supplier never appears, bq27xxx_battery
sits in `deferred probe pending: failed to register battery` forever, and the
battery silently disappears from UPower/GNOME.

    scripts/dtb-drop-gauge-supply.py /boot/magma/elish-csot.dtb out.dtb

Needs dtc and python3 on the machine that runs it.
"""
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: dtb-drop-gauge-supply.py <in.dtb> <out.dtb>", file=sys.stderr)
        return 2
    src, dst = Path(sys.argv[1]), Path(sys.argv[2])
    for tool in ("dtc",):
        if not shutil.which(tool):
            print(f"missing {tool}", file=sys.stderr)
            return 1
    if not src.is_file():
        print(f"no such file: {src}", file=sys.stderr)
        return 1

    with tempfile.TemporaryDirectory() as tmp:
        dts_in = Path(tmp) / "in.dts"
        dts_out = Path(tmp) / "out.dts"
        subprocess.run(["dtc", "-I", "dtb", "-O", "dts", "-o", str(dts_in), str(src)],
                       check=True, stderr=subprocess.DEVNULL)

        text = dts_in.read_text()
        # Only inside the gauge nodes: the charger block's own power-supplies
        # describes a different relationship and must stay.
        text, removed = re.subn(
            r"(\t*fuel-gauge@55 \{(?:.|\n)*?)\t*power-supplies = <0x[0-9a-f]+>;\n",
            r"\1",
            text,
        )
        if removed == 0:
            print("no power-supplies found on fuel-gauge nodes - already patched?",
                  file=sys.stderr)
        dts_out.write_text(text)

        # dtc warns about the decompiled tree's idiosyncrasies; that is expected.
        subprocess.run(["dtc", "-I", "dts", "-O", "dtb", "-o", str(dst), str(dts_out)],
                       check=True, stderr=subprocess.DEVNULL)

    print(f"wrote {dst} ({dst.stat().st_size} bytes), removed {removed} property(ies)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
