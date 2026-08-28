#!/bin/bash
# Relative workspace switch for the keyboard knob.
# Closes ALL open special workspaces first (like Super+1), then switches.
# Arg: +1 (next) or -1 (prev)
# NOTE: Lua config (Hyprland 0.55+) 下 hyprctl dispatch 的参数是 Lua 表达式。
dir=$1

# Close every special workspace currently shown on any monitor.
for sp in $(hyprctl monitors -j | jq -r '.[] | select(.specialWorkspace.name != "") | .specialWorkspace.name'); do
    hyprctl dispatch "hl.dsp.workspace.toggle_special(\"${sp#special:}\")"
done

hyprctl dispatch "hl.dsp.focus({ workspace = \"e${dir}\" })"
