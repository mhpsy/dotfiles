#!/usr/bin/env bash
# Dump network status for NetworkData.qml.
#
# Output (two lines):
#   line 1: <type>|<ifname>|<ipv4>|<wifi-signal>
#   line 2: <hasWifi:0|1>|<wifiEnabled:0|1>|<wifiDevice>
#
# Empty <type> on line 1 when no device is in the "connected" state.
set -u

# ---- line 1: active connection ----
row=$(nmcli -t -f DEVICE,TYPE,STATE device status 2>/dev/null | awk -F: '$3=="connected" {print; exit}')
if [ -z "$row" ]; then
    echo "|||"
else
    dev=$(echo "$row" | cut -d: -f1)
    type=$(echo "$row" | cut -d: -f2)
    ip=$(ip -4 -o addr show "$dev" 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -1)
    sig=""
    if [ "$type" = "wifi" ]; then
        sig=$(nmcli -t -f IN-USE,SIGNAL device wifi list 2>/dev/null | awk -F: '$1=="*" {print $2; exit}')
    fi
    echo "${type}|${dev}|${ip:-}|${sig:-0}"
fi

# ---- line 2: wifi capability ----
wifiDev=$(nmcli -t -f DEVICE,TYPE device 2>/dev/null | awk -F: '$2=="wifi" {print $1; exit}')
hasWifi=0
[ -n "$wifiDev" ] && hasWifi=1
wifiEnabled=0
[ "$(nmcli radio wifi 2>/dev/null)" = "enabled" ] && wifiEnabled=1
echo "${hasWifi}|${wifiEnabled}|${wifiDev:-}"
