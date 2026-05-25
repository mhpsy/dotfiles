#!/usr/bin/env bash
# Enumerate visible wifi networks merged with known (saved) connections.
#
# Output: one record per line, pipe-separated:
#   <ssid>|<signal:0..100>|<security>|<inUse:0|1>|<known:0|1>
#
# - Hidden SSIDs (empty) are dropped.
# - When the same SSID appears multiple times (band / BSSID dup), the
#   strongest signal wins, in-use OR known is sticky.
# - SSIDs containing '|' are a known sharp edge -- see spec risk register.
set -u

# Build a known-SSID set from saved 802-11-wireless connections.
declare -A known
while IFS=: read -r nm tp; do
    [ "$tp" = "802-11-wireless" ] || continue
    [ -z "$nm" ] && continue
    known["$nm"]=1
done < <(nmcli -t -f NAME,TYPE connection show 2>/dev/null)

# Accumulate per-SSID best entry.
declare -A bestSig
declare -A bestSec
declare -A bestUse

while IFS=: read -r use ssid sig sec; do
    [ -z "$ssid" ] && continue
    # IN-USE field is "*" when active, empty otherwise.
    inUse=0
    [ "$use" = "*" ] && inUse=1
    # Default security label.
    [ -z "$sec" ] && sec="--"
    # Pick best signal across duplicate rows.
    prev="${bestSig[$ssid]:-}"
    if [ -z "$prev" ] || [ "$sig" -gt "$prev" ]; then
        bestSig[$ssid]=$sig
        bestSec[$ssid]=$sec
    fi
    # in-use is sticky.
    if [ "${bestUse[$ssid]:-0}" -eq 0 ] && [ "$inUse" -eq 1 ]; then
        bestUse[$ssid]=1
    elif [ -z "${bestUse[$ssid]:-}" ]; then
        bestUse[$ssid]=0
    fi
done < <(nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list --rescan no 2>/dev/null)

# Emit. Sort: in-use first, then known, then signal desc.
for ssid in "${!bestSig[@]}"; do
    k=${known[$ssid]:-0}
    printf '%s|%s|%s|%s|%s\n' \
        "$ssid" "${bestSig[$ssid]}" "${bestSec[$ssid]}" "${bestUse[$ssid]:-0}" "$k"
done | sort -t'|' -k4,4nr -k5,5nr -k2,2nr
