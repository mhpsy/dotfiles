#!/bin/bash
target=$1
# Close every special workspace currently shown on any monitor.
for sp in $(hyprctl monitors -j | jq -r '.[] | select(.specialWorkspace.name != "") | .specialWorkspace.name'); do
    hyprctl dispatch togglespecialworkspace "${sp#special:}"
done
hyprctl dispatch workspace "$target"
