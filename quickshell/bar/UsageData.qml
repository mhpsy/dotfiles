pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// AI usage from `ccusage`. Polls `ccusage daily --json` (covering ~31 days),
// derives today / this-week / this-month cost, a 7-day weekly cost series,
// and today's per-model cost breakdown. `ccusage daily` emits one row per
// date (agent "all" aggregate), so summing rows never double-counts.
Singleton {
    id: root

    property real todayCost:   0
    property real todayTokens: 0
    property real weekCost:    0
    property real monthCost:   0
    property var  weekSeries:  []   // [{ label, date, cost, isToday }] Mon..Sun
    property var  models:      []   // [{ name, cost }] today, desc

    // human-readable token count: 1234 -> "1.2K", 3.5e8 -> "350.0M"
    function abbrev(n) {
        n = n || 0
        if (n < 1000)       return "" + Math.round(n)
        if (n < 1000000)    return (n / 1000).toFixed(1) + "K"
        if (n < 1000000000) return (n / 1000000).toFixed(1) + "M"
        return (n / 1000000000).toFixed(1) + "B"
    }

    function _ymd(d) {
        return d.getFullYear() + "-"
             + ("0" + (d.getMonth() + 1)).slice(-2) + "-"
             + ("0" + d.getDate()).slice(-2)
    }

    function refresh() { if (!proc.running) proc.running = true }

    Process {
        id: proc
        // `mise exec` resolves `ccusage` from mise's node regardless of the
        // launching env. A bare `bash -lc ccusage` fails when qs is started
        // with a minimal PATH (Hyprland exec): non-interactive login bash
        // doesn't activate mise, so `ccusage` is not found and the pill freezes.
        command: ["bash", "-lc", root._cmd()]
        stdout: StdioCollector {
            id: out
            waitForEnd: true
            onStreamFinished: root._parse(out.text)
        }
    }

    function _cmd() {
        const since = new Date(Date.now() - 31 * 86400000)
        const s = "" + since.getFullYear()
                + ("0" + (since.getMonth() + 1)).slice(-2)
                + ("0" + since.getDate()).slice(-2)
        return "mise exec -- ccusage daily --json --offline -s " + s
    }

    function _parse(text) {
        let j
        try { j = JSON.parse(text) } catch (e) { return }
        if (!j || !Array.isArray(j.daily)) return

        // date -> { cost, tokens, models: { name -> cost } }
        const byDate = ({})
        for (let i = 0; i < j.daily.length; i++) {
            const e = j.daily[i]
            const d = e.period
            if (!d) continue
            if (!byDate[d]) byDate[d] = { cost: 0, tokens: 0, models: ({}) }
            byDate[d].cost   += e.totalCost   || 0
            byDate[d].tokens += e.totalTokens || 0
            if (Array.isArray(e.modelBreakdowns)) {
                for (let k = 0; k < e.modelBreakdowns.length; k++) {
                    const m = e.modelBreakdowns[k]
                    const nm = m.modelName || "?"
                    byDate[d].models[nm] = (byDate[d].models[nm] || 0) + (m.cost || 0)
                }
            }
        }

        const now = new Date()
        const today = root._ymd(now)
        const td = byDate[today] || { cost: 0, tokens: 0, models: ({}) }
        root.todayCost   = td.cost
        root.todayTokens = td.tokens

        // Monday 00:00 of this week, and the 1st of this month
        const monday = new Date(now)
        monday.setHours(0, 0, 0, 0)
        monday.setDate(monday.getDate() - ((now.getDay() + 6) % 7))
        const month1 = new Date(now.getFullYear(), now.getMonth(), 1)

        let wc = 0, mc = 0
        for (const d in byDate) {
            const dt = new Date(d + "T00:00:00")
            if (dt >= monday) wc += byDate[d].cost
            if (dt >= month1) mc += byDate[d].cost
        }
        root.weekCost  = wc
        root.monthCost = mc

        const labels = ["一", "二", "三", "四", "五", "六", "日"]
        const series = []
        for (let i = 0; i < 7; i++) {
            const dd = new Date(monday)
            dd.setDate(monday.getDate() + i)
            const key = root._ymd(dd)
            series.push({
                label:   labels[i],
                date:    key,
                cost:    byDate[key] ? byDate[key].cost : 0,
                isToday: key === today
            })
        }
        root.weekSeries = series

        const arr = []
        for (const nm in td.models) arr.push({ name: nm, cost: td.models[nm] })
        arr.sort((a, b) => b.cost - a.cost)
        root.models = arr
    }

    Timer {
        interval: 5 * 60 * 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Component.onCompleted: root.refresh()
}
