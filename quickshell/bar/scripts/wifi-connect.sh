#!/usr/bin/env bash
# Connect to a wifi network.
#
# Usage: wifi-connect.sh <ssid> [<password>]
#
# If <ssid> already exists as a saved connection name, bring it up.
# Otherwise run a fresh `nmcli dev wifi connect`. On failure with a
# password, delete the freshly-saved (likely broken) connection so a
# retry creates a clean one — nmcli persists even failed attempts.
#
# stdout / stderr are forwarded to the caller; exit code is nmcli's.
set -u

ssid=${1:-}
pwd=${2:-}

if [ -z "$ssid" ]; then
    echo "usage: $0 <ssid> [<password>]" >&2
    exit 2
fi

# Saved connection? Bring it up.
if nmcli -t -f NAME connection show 2>/dev/null | grep -Fxq "$ssid"; then
    exec nmcli con up id "$ssid"
fi

# Fresh connect.
if [ -n "$pwd" ]; then
    if ! nmcli dev wifi connect "$ssid" password "$pwd"; then
        # Wipe the broken saved connection so a retry is clean.
        nmcli connection delete "$ssid" >/dev/null 2>&1 || true
        exit 1
    fi
else
    nmcli dev wifi connect "$ssid"
fi
