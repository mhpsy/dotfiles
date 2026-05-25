pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Shared wallpaper state.
//
//   current     absolute path of the currently-set wallpaper ("" if unknown)
//   wallpapers  [{path, name}] -- sorted enumeration of the wallpaper folder
//
// Methods:
//   refresh()              re-run wallpaper-list.sh
//   setWallpaper(path)     waypaper --wallpaper <path>; refresh on exit
//   randomWallpaper()      waypaper --random; refresh on exit
//
// Switching goes through waypaper CLI so its post_command
// (~/.config/waybar/wallpaper-post.sh -> matugen image) runs and the
// Theme Singleton's FileView watcher auto-picks up the new colors.json.
Singleton {
    id: root

    property string current: ""
    property var    wallpapers: []   // [{path, name}]

    function refresh() { if (!listProc.running) listProc.running = true }

    function setWallpaper(path) {
        setProc.command = ["waypaper", "--wallpaper", path]
        setProc.running = false
        setProc.running = true
    }
    function randomWallpaper() {
        setProc.command = ["waypaper", "--random"]
        setProc.running = false
        setProc.running = true
    }

    Process {
        id: setProc
        // waypaper runs post_command synchronously (matugen), so by the
        // time we exit, colors.json is updated and config.ini has the
        // new wallpaper. refresh() re-reads both.
        onExited: root.refresh()
    }

    Process {
        id: listProc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/bar/scripts/wallpaper-list.sh"]
        stdout: StdioCollector {
            id: listOut
            waitForEnd: true
            onStreamFinished: {
                const lines = listOut.text.split('\n').filter((l) => l.length > 0)
                if (lines.length === 0) {
                    root.current    = ""
                    root.wallpapers = []
                    return
                }
                root.current = lines[0]
                const wps = []
                for (let i = 1; i < lines.length; i++) {
                    const p = lines[i]
                    const slash = p.lastIndexOf('/')
                    wps.push({ path: p, name: slash >= 0 ? p.substring(slash + 1) : p })
                }
                root.wallpapers = wps
            }
        }
    }

    Component.onCompleted: root.refresh()
}
