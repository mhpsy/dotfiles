#!/bin/bash
# Relative workspace switch for the keyboard knob.
# Closes ALL open special workspaces first (like Super+1), then switches.
# Arg: +1 (next) or -1 (prev)
dir=$1

# Close every special workspace currently shown on any monitor.
for sp in $(hyprctl monitors -j | jq -r '.[] | select(.specialWorkspace.name != "") | .specialWorkspace.name'); do
    hyprctl dispatch togglespecialworkspace "${sp#special:}"
done

hyprctl dispatch workspace "e${dir}"
