#!/usr/bin/env bash
# Dump current wallpaper + list of wallpapers in one call.
#
# Output:
#   line 1: <current-wallpaper-absolute-path>   (empty if config missing)
#   lines 2..N: <wallpaper-path>                (one per line, sorted)
#
# Usage: wallpaper-list.sh [<folder>]
#   default folder: $HOME/.config/hypr/wallpapers
set -u

dir="${1:-$HOME/.config/hypr/wallpapers}"

# Read the currently-set wallpaper from waypaper's config file.
cur=$(awk -F= '/^wallpaper[[:space:]]*=/ {sub(/^[[:space:]]+/,"",$2); print $2; exit}' \
    "$HOME/.config/waypaper/config.ini" 2>/dev/null)
# Expand leading ~ since waypaper writes the path unexpanded.
case "$cur" in "~/"*) cur="$HOME/${cur#\~/}";; esac
echo "$cur"

# Enumerate image files (jpg/jpeg/png/webp), one absolute path per line.
find "$dir" -maxdepth 1 -type f \
    -iregex '.*\.\(jpg\|jpeg\|png\|webp\)$' 2>/dev/null | sort
