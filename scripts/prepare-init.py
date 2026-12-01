"""Adapt the pinned Magma initramfs to ext4 without development listeners."""
import sys
from pathlib import Path

p = Path(sys.argv[1])
s = p.read_text()
old = 'FS_TYPES=${INIT_FS_TYPES:-f2fs ext4}'
if s.count(old) != 1 or 'PARTLABEL=${INIT_PARTLABEL:-linux}' not in s or 'elish.noresize=1' not in s:
    raise SystemExit('Unexpected upstream init')
s = s.replace(old, 'FS_TYPES=${INIT_FS_TYPES:-ext4}')
start = s.index('setup_usb_net() {')
end = s.index('\nswitch_to_root() {', start)
s = s[:start] + 'setup_usb_net() { return 1; }\n' + s[end:]
s = '\n'.join(line for line in s.split('\n') if not any(flag in line for flag in ('elish.net=1', 'elish.usbnet=1')))
if any(token in s for token in ('telnetd', 'httpd', 'QUERY_STRING')):
    raise SystemExit('Unexpected network hook remains')
p.write_text(s)
