"""Split Magma's Android kernel payload without writing to a device."""
import struct
import sys
import zlib
from pathlib import Path

src, out = map(Path, sys.argv[1:])
z = zlib.decompressobj(31)
image = z.decompress(src.read_bytes())
dtb = z.unused_data
if not z.eof or not image.startswith(b'MZ') or dtb[:4] != bytes.fromhex('d00dfeed'):
    raise SystemExit('Expected ARM64 EFI Image followed by an appended DTB')
size = struct.unpack_from('>I', dtb, 4)[0]
if not 40 <= size <= len(dtb) or any(dtb[size:]):
    raise SystemExit('Invalid FDT length or trailing bytes')
(out / 'Image').write_bytes(image)
(out / 'elish-csot.dtb').write_bytes(dtb[:size])
