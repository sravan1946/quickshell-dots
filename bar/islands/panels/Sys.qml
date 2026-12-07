import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs
import qs.islands

// The machine in two pictures. CPU: the load now, large, over two minutes of it, with the
// cores as a strip of cells along the bottom, each lit by its own load. Memory: a map of the
// RAM, laid out left to right as used | cache | free, where the used part splits into a block
// per app (all its processes summed), sized by what it holds and lit from the memory colour
// toward the cpu colour by how hard it's working. Hover a block for its numbers in the line
// under the map; click one to keep it there and get the button that ends it. The map holds
// still while the pointer is on it. Apps come from scripts/procs.py, which runs only while
// this is open (SysMon.watchers).
Panel {
    id: p
    implicitWidth: 320
    spacing: 12
    Component.onCompleted: { SysMon.watchers++; layout() }
    Component.onDestruction: SysMon.watchers--

    readonly property var info: SysMon.top
    readonly property bool frozen: mapHov.hovered || lineHov.hovered
    onInfoChanged: if (!frozen) layout()
    onFrozenChanged: if (!frozen) layout()

    property var byName: ({})       // app name -> [name, cpu %, rss KiB, pids]
    property string hovered: ""
    property string picked: ""
    readonly property string sel: hovered || picked

    function gb(kb) { return (kb / 1048576).toFixed(1) }
    function size(kb) { return kb >= 1000 * 1024 ? gb(kb) + " GB" : Math.round(kb / 1024) + " MB" }
    function since(t) {
        const d = Math.floor(t / 86400), h = Math.floor(t % 86400 / 3600), m = Math.floor(t % 3600 / 60)
        return (d ? d + "d " : "") + (d || h ? h + "h " : "") + m + "m"
    }
    function heat(base, v) { return v > 85 ? Look.alert : v > 65 ? Look.urgent : base }
    function mix(a, b, t) { return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t) }
    // an app with a window is named by it ("brave" runs "Brave" windows)
    function nameOf(r) {
        const w = Hyprland.toplevels.values.find(t => r[3].includes(t.lastIpcObject?.pid))
        // a bare process name loses its thread/flavour suffix ("node-MainThread", "bitwarden-app")
        const n = Apps.entry(w ? Apps.id(w) : r[0])?.name ?? r[0].split(/[-_:]/)[0]
        return n.length > 18 ? n.split(" ")[0] : n
    }
    // ending these takes the desktop with it
    readonly property var keep: ["Hyprland", "quickshell", "qs", "systemd", "Xwayland", "pipewire", "pipewire-pulse", "wireplumber", "dbus-broker", "sddm"]

    // ---- the memory map's layout ----
    ListModel { id: blocks }
    function layout() {
        const W = map.width, H = map.height, total = Math.max(1, SysMon.memTotal)
        const used = SysMon.memUsed, cache = SysMon.memCache
        const apps = (info.mem ?? []).filter(r => r[2] > total * 0.012)   // smaller is a sliver
        const sum = apps.reduce((a, r) => a + r[2], 0)
        // shortcut: RSS counts shared pages in every process, so the apps can add up past
        // "used"; they're squeezed into 90% of it. PSS (smaps_rollup) would fix it at a cost.
        const k = sum > used * 0.9 ? used * 0.9 / sum : 1
        const items = apps.map(r => ({ name: r[0], kind: "app", v: r[2] * k }))
        const rest = used - sum * k
        if (rest > total * 0.01) items.push({ name: "Everything else", kind: "rest", v: rest })
        const uw = W * used / total, cw = W * cache / total
        const out = {}
        split(items, 0, 0, uw, H, out)
        if (cw > 6) out["Cache"] = { kind: "cache", v: cache, x: uw, y: 0, w: cw, h: H }
        if (W - uw - cw > 6) out["Free"] = { kind: "free", v: total - used - cache, x: uw + cw, y: 0, w: W - uw - cw, h: H }

        const m = {}
        apps.forEach(r => m[r[0]] = r)
        byName = m
        if (picked && !out[picked]) picked = ""
        for (let i = blocks.count - 1; i >= 0; i--) if (!out[blocks.get(i).name]) blocks.remove(i)
        for (const n in out) {
            const b = out[n], e = { name: n, kind: b.kind, v: b.v, bx: b.x, by: b.y, bw: b.w, bh: b.h }
            let i = 0
            while (i < blocks.count && blocks.get(i).name !== n) i++
            i < blocks.count ? blocks.set(i, e) : blocks.append(e)
        }
    }
    // halves of about equal weight, cut across the longer side, until each block is one item
    function split(list, x, y, w, h, out) {
        if (!list.length) return
        if (list.length === 1) { out[list[0].name] = Object.assign({ x, y, w, h }, list[0]); return }
        const tot = list.reduce((a, i) => a + i.v, 0)
        let acc = list[0].v, n = 1
        while (n < list.length - 1 && acc + list[n].v <= tot / 2) acc += list[n++].v
        const f = acc / tot
        if (w >= h) { split(list.slice(0, n), x, y, w * f, h, out); split(list.slice(n), x + w * f, y, w * (1 - f), h, out) }
        else { split(list.slice(0, n), x, y, w, h * f, out); split(list.slice(n), x, y + h * f, w, h * (1 - f), out) }
    }

    // ---- header ----
    Item {
        width: parent.width
        height: 24
        T {
            anchors.verticalCenter: parent.verticalCenter
            x: 2
            width: parent.width - side.width - 10
            text: SysMon.model || "System"
            font.pixelSize: 15
            font.weight: Font.Bold
            elide: Text.ElideRight
        }
        Row {
            id: side
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 10
            T {
                anchors.verticalCenter: parent.verticalCenter
                visible: SysMon.temp > 0
                text: Math.round(SysMon.temp) + "°C"
                color: SysMon.temp > 90 ? Look.alert : SysMon.temp > 80 ? Look.urgent : Look.dim
                font.pixelSize: Look.small
                font.weight: Font.DemiBold
            }
            G {
                anchors.verticalCenter: parent.verticalCenter
                glyph: 0xF0EE0
                font.pixelSize: 15
                color: bt.hovered ? Look.text : Look.faint
                HoverHandler { id: bt; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: { p.ctl.hide(); Util.run("kitty -e htop") } }
            }
        }
    }

    // ---- cpu ----
    Rectangle {
        width: parent.width
        height: 104
        radius: 14
        color: Look.raise

        Trace {
            anchors { left: parent.left; right: parent.right; bottom: cores.top; bottomMargin: 6 }
            height: 56
            samples: 60
            floor: 25
            col: p.heat(Look.cpu, SysMon.cpu)
        }
        Column {
            x: 14; y: 10
            T { text: "CPU"; color: Look.faint; font.pixelSize: 10; font.weight: Font.DemiBold }
            T { text: Math.round(SysMon.cpu) + "%"; font.pixelSize: 22; font.weight: Font.Bold; color: p.heat(Look.text, SysMon.cpu) }
        }
        T {
            anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 12 }
            text: [p.info.mhz ? (p.info.mhz / 1000).toFixed(1) + " GHz" : "", "load " + (SysMon.load[0] ?? 0).toFixed(2)].filter(s => s).join("  ·  ")
            color: Look.faint
            font.pixelSize: 10
        }
        // a cell per core, lit by its load
        Row {
            id: cores
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
            height: 5
            spacing: 3
            Repeater {
                model: SysMon.cores.length
                Rectangle {
                    required property int index
                    readonly property real v: SysMon.cores[index] ?? 0
                    width: (cores.width - cores.spacing * (SysMon.cores.length - 1)) / SysMon.cores.length
                    height: cores.height
                    radius: 2
                    color: p.mix(Qt.alpha(Look.cpu, 0.14), p.heat(Look.cpu, v), Math.min(1, v / 60))
                    Behavior on color { Fade {} }
                }
            }
        }
    }

    // ---- memory ----
    Head {
        text: "Memory"
        T { text: `${p.gb(SysMon.memUsed)} of ${p.gb(SysMon.memTotal)} GB`; font.pixelSize: Look.small }
    }
    Item {
        id: map
        width: parent.width
        height: 132
        onWidthChanged: p.layout()
        HoverHandler { id: mapHov }
        T { visible: !blocks.count; anchors.centerIn: parent; text: "Measuring…"; color: Look.faint; font.pixelSize: Look.small }
        Repeater {
            model: blocks
            Rectangle {
                id: b
                required property string name
                required property string kind
                required property real v
                required property real bx
                required property real by
                required property real bw
                required property real bh
                readonly property var r: p.byName[name] ?? null
                readonly property real busy: r ? Math.min(1, r[1] / 25) : 0
                readonly property bool on: p.sel === name
                x: bx + 1.5; y: by + 1.5
                width: Math.max(0, bw - 3); height: Math.max(0, bh - 3)
                radius: 7
                color: kind === "app" ? p.mix(Qt.alpha(Look.ram, 0.2), Qt.alpha(Look.cpu, 0.62), busy)
                    : kind === "rest" ? Qt.alpha(Look.text, 0.07)
                    : kind === "cache" ? Qt.alpha(Look.ram, 0.08) : "transparent"
                border.width: on ? 1.5 : kind === "free" ? 1 : 0
                border.color: on ? Qt.alpha(Look.text, 0.7) : Look.line
                Behavior on x { Anim { type: "effects" } }
                Behavior on y { Anim { type: "effects" } }
                Behavior on width { Anim { type: "effects" } }
                Behavior on height { Anim { type: "effects" } }
                Behavior on color { Fade {} }

                Column {
                    x: 6; y: 5
                    width: b.width - 10
                    visible: b.width > 34 && b.height > 18
                    T {
                        width: parent.width
                        text: b.r ? p.nameOf(b.r) : b.name
                        color: b.kind === "app" ? Look.text : Look.dim
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    T {
                        visible: b.height > 36
                        width: parent.width
                        text: p.size(b.r ? b.r[2] : b.v)
                        color: Look.faint
                        font.pixelSize: 10
                        elide: Text.ElideRight
                    }
                }
                HoverHandler {
                    cursorShape: Qt.PointingHandCursor
                    onHoveredChanged: if (hovered) p.hovered = b.name; else if (p.hovered === b.name) p.hovered = ""
                }
                TapHandler { onTapped: p.picked = p.picked === b.name ? "" : b.name }
            }
        }
    }
    // what the pointer is on (or the click kept); otherwise who's busiest
    Item {
        width: parent.width
        height: 24
        HoverHandler { id: lineHov }
        readonly property var r: p.byName[p.sel] ?? null
        readonly property var busiest: p.info.cpu?.[0] ?? null
        T {
            anchors.verticalCenter: parent.verticalCenter
            x: 2
            width: parent.width - (end.visible ? end.width + 10 : 0) - 2
            elide: Text.ElideRight
            font.pixelSize: Look.small
            color: Look.dim
            text: {
                const r = parent.r, s = p.sel
                if (r) return `${p.nameOf(r)}  ·  ${p.size(r[2])}  ·  ${r[1].toFixed(1)}% CPU` + (r[3].length > 1 ? `  ·  ${r[3].length} processes` : "")
                if (s === "Cache") return `Cache  ·  ${p.gb(SysMon.memCache)} GB, handed back when apps need it`
                if (s === "Free") return `Free  ·  ${p.gb(SysMon.memTotal - SysMon.memUsed - SysMon.memCache)} GB untouched`
                if (s === "Everything else") return "Everything else  ·  smaller apps and the kernel"
                const b = parent.busiest
                return b ? `Busiest now: ${p.nameOf(b)}  ${b[1].toFixed(1)}%` : ""
            }
        }
        Rectangle {
            id: end
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            visible: !!parent.r && !p.keep.includes(parent.r[0])
            width: endT.implicitWidth + 18
            height: 22
            radius: 11
            color: endHov.hovered ? Look.alert : Qt.alpha(Look.alert, 0.18)
            Behavior on color { Fade {} }
            T { id: endT; anchors.centerIn: parent; text: "End"; color: endHov.hovered ? Look.accentInk : Look.alert; font.pixelSize: Look.small; font.weight: Font.DemiBold }
            HoverHandler { id: endHov; cursorShape: Qt.PointingHandCursor }
            TapHandler {
                onTapped: {
                    const r = end.parent.r
                    if (r) Quickshell.execDetached(["kill"].concat(r[3].map(String)))
                    p.picked = ""
                }
            }
        }
    }
    T {
        width: parent.width
        x: 2
        // pressure: the share of the last 10 s something waited on memory; only said when it's real
        text: [p.info.gpu >= 0 ? `GPU ${p.info.gpu}%` + (p.info.vram[0] ? ` · ${p.size(p.info.vram[0])} VRAM` : "") : "",
            SysMon.swapUsed > 0 ? `swap ${p.gb(SysMon.swapUsed)} GB` : "",
            p.info.psi[1] >= 1 ? `stalling ${Math.round(p.info.psi[1])}%` : "",
            "up " + p.since(SysMon.uptime)].filter(s => s).join("   ·   ")
        color: p.info.psi[1] >= 10 ? Look.urgent : Look.faint
        font.pixelSize: 10
        elide: Text.ElideRight
    }
}
