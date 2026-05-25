#!/usr/bin/env bash
# Dump bluetooth state for BluetoothData.qml.
#
# Emits every PAIRED device (a superset of connected). The 4th field
# is 1 if the device is currently connected, 0 otherwise — the popup
# uses this to choose between a [断开] and a [连接] button.
#
# Battery info comes from UPower first (what waybar uses — many headsets
# / mice expose battery via UPower's BLE GATT integration but NOT via
# bluetoothctl's "Battery Percentage" field, which is often 0/missing).
# bluetoothctl is the fallback.
#
# Format (one record per line):
#   __POWER__ {yes|no}
#   <mac>|<alias>|<battery-int-or-empty>|<connected:0|1>
set -u

powered=$(bluetoothctl show 2>/dev/null | awk '/Powered/{print $2; exit}')
echo "__POWER__ ${powered:-no}"

# Build a MAC -> percentage map from UPower's enumeration.
declare -A upmap
while read -r path; do
    [ -z "$path" ] && continue
    case "$path" in *DisplayDevice) continue ;; esac
    info=$(upower -i "$path" 2>/dev/null)
    serial=$(printf '%s' "$info" | grep -m1 -E '^\s*serial:'     | sed -E 's/^\s*serial:\s*//')
    pct=$(printf '%s'    "$info" | grep -m1 -E '^\s*percentage:' | sed -E 's/^\s*percentage:\s*//' | tr -d ' %')
    [ -z "$serial" ] && continue
    [ -z "$pct" ]    && continue
    key=$(printf '%s' "$serial" | tr 'a-f' 'A-F')
    upmap[$key]=$pct
done < <(upower -e 2>/dev/null)

# Build a connected-MAC set.
declare -A connmap
for mac in $(bluetoothctl devices Connected 2>/dev/null | awk '{print $2}'); do
    connmap["$mac"]=1
done

# Emit one record per PAIRED device.
for mac in $(bluetoothctl devices Paired 2>/dev/null | awk '{print $2}'); do
    info=$(bluetoothctl info "$mac" 2>/dev/null)
    name=$(printf '%s' "$info" | awk -F': ' '/Alias:/{print $2; exit}')
    macKey=$(printf '%s' "$mac" | tr 'a-f' 'A-F')
    bat="${upmap[$macKey]:-}"
    if [ -z "$bat" ]; then
        bat=$(printf '%s' "$info" | awk -F': ' '/Battery Percentage/{print $2; exit}' | grep -oE '[0-9]+' | head -1)
    fi
    conn=${connmap[$mac]:-0}
    echo "${mac}|${name:-Unknown}|${bat:-}|${conn}"
done
