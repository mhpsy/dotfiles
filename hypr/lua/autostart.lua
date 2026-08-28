hl.on("hyprland.start", function()
    -- Polkit
    hl.exec_cmd("/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1")

    -- Wallpaper (restore whatever waypaper currently points at)
    hl.exec_cmd("swww-daemon")
    hl.exec_cmd("bash -c 'for i in {1..30}; do swww query >/dev/null 2>&1 && break; sleep 0.2; done; waypaper --restore'")
    -- Re-apply wallpaper when an external monitor is hotplugged
    hl.exec_cmd("~/.config/hypr/scripts/wallpaper-hotplug.sh")

    -- Idle management
    hl.exec_cmd("hypridle")

    -- Clipboard history
    hl.exec_cmd("wl-paste --watch cliphist store")

    -- StatusNotifierWatcher (tray support)
    hl.exec_cmd("dbus-send --session --print-reply --dest=org.kde.kded6 /kded org.kde.kded6.loadModule string:statusnotifierwatcher")

    -- Status bar — quickshell-native, top-anchored. Folds in all the standalone
    -- islands (weather, word) and replaces waybar entirely.
    hl.exec_cmd("qs -c bar")
    -- Legacy (kept commented for one release cycle in case rollback is needed):
    -- hl.exec_cmd("~/.config/waybar/launch.sh")
    -- hl.exec_cmd("qs -c word-island")       -- folded into bar (Quotes pill + WordCard popup)
    -- hl.exec_cmd("qs -c weather-island")    -- folded into bar (Weather pill + WeatherCard popup)

    -- Input method
    hl.exec_cmd("fcitx5 -d")
end)
