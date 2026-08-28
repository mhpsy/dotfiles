#!/bin/bash
target=$1
# Close every special workspace currently shown on any monitor.
# NOTE: Lua config (Hyprland 0.55+) 下 hyprctl dispatch 的参数是 Lua 表达式。
for sp in $(hyprctl monitors -j | jq -r '.[] | select(.specialWorkspace.name != "") | .specialWorkspace.name'); do
    hyprctl dispatch "hl.dsp.workspace.toggle_special(\"${sp#special:}\")"
done
hyprctl dispatch "hl.dsp.focus({ workspace = $target })"
