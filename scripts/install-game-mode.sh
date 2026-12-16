#!/bin/sh
# Install the elish gaming profile helper and Steam wrapper (root).
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
install -m 755 -o root -g root "$here/elish-game-mode" /usr/local/sbin/elish-game-mode
install -m 755 -o root -g root "$here/elish-game-wrapper" /usr/local/bin/elish-game-wrapper
