#!/usr/bin/env bash
set -euo pipefail
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
[[ $(id -u) == 0 && $# -ge 2 ]] || { echo "Usage (as root): $0 WORKING_LOCAL_MAC NM_PROFILE_UUID [...]" >&2; exit 2; }
mac=${1,,}; shift
[[ $mac =~ ^[0-9a-f][26ae](:[0-9a-f]{2}){5}$ ]] || { echo 'Expected a locally administered unicast MAC' >&2; exit 2; }
for uuid in "$@"; do
  [[ $(nmcli -g connection.type connection show uuid "$uuid") == 802-11-wireless ]]
done
# Keep scan randomization: a zero initial MAC may prevent scanning without it.
for uuid in "$@"; do
  nmcli connection modify uuid "$uuid" 802-11-wireless.cloned-mac-address "$mac"
  nmcli -g 802-11-wireless.cloned-mac-address connection show uuid "$uuid"
done
# Keep the current SSH link. A cold boot is the real acceptance test.
