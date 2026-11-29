import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.islands

// The app launcher (SUPER+A), in place of HyDE's rofi "launchpad" style: full screen over the
// blurred desktop, a search field at the top and the apps as a grid of big icons, seven by five
// to a page; pages slide sideways (dots underneath). The apps launched most come first (counts
// started from rofi's history). Typing narrows and re-ranks them (name start, a word start,
// anywhere in the name, generic name / keywords / command, then the letters in order).
// The selection is a drop of liquid (shaders/launch.frag, the card's smooth-minimum goo): it
// springs from tile to tile with a droplet draining after it, follows the pointer, and on Enter
// flows up into the search field before the app starts (the bar then says "Launching …").
// Arrows move (and wrap across pages), PgUp/PgDn or the wheel turn pages, Enter launches, Esc
// clears the search, then closes. A click outside the grid closes.
// `qs -c bar ipc call launch toggle`
Scope {
    id: root

    property bool open: false
    property string query: ""
    property int sel: 0
    property bool flying: false

    readonly property int cols: 7
    readonly property int rowsPer: 5
    readonly property int per: cols * rowsPer

    property real p: open ? 1 : 0
    Behavior on p { Anim { type: root.open ? "spatial" : "exit" } }
    readonly property real fade: Math.max(0, Math.min(1, p))

    // ---- the apps ----
    function rank(e, q) {
        const n = e.name.toLowerCase()
        if (n.startsWith(q)) return 4
        if (n.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 3
        if (n.includes(q)) return 2
        if ([e.genericName, e.comment, e.id, ...e.keywords, ...e.command].join(" ").toLowerCase().includes(q)) return 1
        let i = 0
        for (const c of n) if (c === q[i]) i++
        return i === q.length ? 0 : -1
    }
    readonly property string q: query.trim().toLowerCase()
    readonly property var apps: {
        const uses = LaunchState.counts
        return LaunchState.apps.map(e => ({ e, r: q ? rank(e, q) : 0, u: uses[e.id] ?? 0 }))
            .filter(x => x.r >= 0)
            .sort((a, b) => b.r - a.r || b.u - a.u || a.e.name.localeCompare(b.e.name))
            .map(x => x.e)
    }
    readonly property var cur: apps[sel] ?? null
    readonly property int pages: Math.max(1, Math.ceil(apps.length / per))
    readonly property int page: Math.floor(sel / per)
    onQChanged: sel = 0
    onAppsChanged: sel = Math.min(sel, Math.max(0, apps.length - 1))

    function move(dc, dr) {
        if (!apps.length) return
        if (dr) {
            const r = Math.floor((sel % per) / cols) + dr
            if (r < 0 || r >= rowsPer) return
            sel = Math.min(apps.length - 1, sel + dr * cols)
        } else sel = Math.max(0, Math.min(apps.length - 1, sel + dc))
    }
    function turn(d) {
        const to = Math.max(0, Math.min(pages - 1, page + d))
        if (to !== page) sel = Math.min(apps.length - 1, to * per + sel % per)
    }
    function launch() {
        if (!cur || flying) return
        flying = true
        flyT.start()
    }
    Timer {
        id: flyT
        interval: Look.ms("effects") * 1.4
        onTriggered: { LaunchState.run(root.cur); root.open = false }
    }

    onOpenChanged: {
        if (!open) return
        flying = false
        ptrSeen = false
        query = ""
        input.text = ""
        sel = 0
        glide = false
        Qt.callLater(() => { input.forceActiveFocus(); glide = true })
    }

    IpcHandler {
        target: "launch"
        function toggle(): void { root.open = !root.open }
        function open(): void { root.open = true }
        function close(): void { root.open = false }
    }

    property bool glide: false
    property point ptr: Qt.point(-1, -1)     // where the pointer last was
    property bool ptrSeen: false             // the first report after opening is where it rests, not a move

    PanelWindow {
        id: win
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        visible: root.open || root.p > 0.001
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "sheets"          // blurred behind, like key help (hyprland.lua)
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // ---- the page: sized to the screen ----
        readonly property real cellW: Math.min(168, (width - 120) / root.cols)
        readonly property real cellH: Math.min(156, (height - 270) / root.rowsPer)
        readonly property real icon: Math.round(Math.min(72, cellH * 0.48))
        readonly property real gridW: root.cols * cellW
        readonly property real gx: Math.round((width - gridW) / 2)
        readonly property real gy: Math.round(field.y + field.height + Math.max(36, (height - field.y - field.height - root.rowsPer * cellH - 70) / 2))
        // where the pages are, in pages: chases the chosen app's page
        property real pagePos: root.page
        Behavior on pagePos { enabled: root.glide; Anim { type: "spatial" } }
        function tileX(i) { return gx + (i % root.cols) * cellW + (Math.floor(i / root.per) - pagePos) * width }
        function tileY(i) { return gy + Math.floor((i % root.per) / root.cols) * cellH }

        Rectangle {
            anchors.fill: parent
            color: Qt.alpha("black", 0.32)
            opacity: root.fade
            MouseArea { anchors.fill: parent; onClicked: root.open = false }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                property real acc: 0
                onWheel: e => {
                    acc += e.angleDelta.y || -e.angleDelta.x
                    while (Math.abs(acc) >= 120) { root.turn(acc > 0 ? -1 : 1); acc -= 120 * Math.sign(acc) }
                }
            }
        }

        Item {
            id: stage
            anchors.fill: parent
            opacity: root.fade
            scale: 0.97 + 0.03 * root.p
            transformOrigin: Item.Top

            // ---- the liquid: the field and the drop ----
            // the drop's head chases the chosen tile on a spring, the tail on a softer one
            readonly property real inset: 6
            readonly property real tgx: root.flying ? field.x : win.tileX(root.sel) + inset
            readonly property real tgy: root.flying ? field.y : win.tileY(root.sel) + inset
            readonly property real tgw: root.flying ? field.width : win.cellW - 2 * inset
            readonly property real tgh: root.flying ? field.height : win.cellH - 2 * inset
            property real hx: tgx
            property real hy: tgy
            property real hw: tgw
            property real hh: tgh
            property real tx: tgx
            property real ty: tgy
            Behavior on hx { enabled: root.glide; SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.1 } }
            Behavior on hy { enabled: root.glide; SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.1 } }
            Behavior on hw { enabled: root.glide; SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.1 } }
            Behavior on hh { enabled: root.glide; SpringAnimation { spring: 5; damping: 0.34; epsilon: 0.1 } }
            Behavior on tx { enabled: root.glide; SpringAnimation { spring: 2.4; damping: 0.42; epsilon: 0.1 } }
            Behavior on ty { enabled: root.glide; SpringAnimation { spring: 2.4; damping: 0.42; epsilon: 0.1 } }

            // the field wobbles on each key
            property real wob: 0
            SequentialAnimation {
                id: wobble
                NumberAnimation { target: stage; property: "wob"; to: 1; duration: 70; easing.type: Easing.OutQuad }
                NumberAnimation { target: stage; property: "wob"; to: 0; duration: 520; easing.type: Easing.OutElastic; easing.amplitude: 1.2; easing.period: 0.35 }
            }
            // a kick from the music, fading over a fifth of a second
            readonly property real kick: Settings.beatEffects && Visualizer.active
                ? Visualizer.beatPows.x * Math.exp(-Math.max(0, Visualizer.t - Visualizer.beatAts.x) / 0.18) : 0

            ShaderEffect {
                anchors.fill: parent
                // the field, a little bigger on each key
                property vector4d pill: Qt.vector4d(field.x - 5 * stage.wob, field.y - 2 * stage.wob, field.width + 10 * stage.wob, field.height + 4 * stage.wob)
                // the head swells on a kick; the tail shrinks to a droplet the further it lags
                readonly property real lag: Math.min(1, Math.hypot(stage.tx - stage.hx, stage.ty - stage.hy) / 140)
                readonly property real sw: 4 * stage.kick
                property vector4d head: Qt.vector4d(stage.hx - sw, stage.hy - sw, stage.hw + 2 * sw, stage.hh + 2 * sw)
                readonly property real ts: Math.max(28, Math.min(stage.hw, stage.hh) * (1 - 0.7 * lag))
                property vector4d tail: Qt.vector4d(stage.tx + (stage.hw - ts) / 2, stage.ty + (stage.hh - ts) / 2, ts, ts)
                property vector4d cPill: Qt.vector4d(1, 1, 1, 0.07)
                property vector4d cDrop: Qt.vector4d(Look.accent.r, Look.accent.g, Look.accent.b, 0.2 + 0.12 * stage.kick)
                property vector4d cRim: Qt.vector4d(Look.accent.r, Look.accent.g, Look.accent.b, 0.55 + 0.4 * stage.kick)
                property vector2d res: Qt.vector2d(width, height)
                property real rPill: 14
                property real rDrop: 24
                property real neck: 60
                property real join: root.flying ? 40 : 0
                property real dpr: win.devicePixelRatio
                property real drop: root.apps.length ? 1 : 0
                fragmentShader: Qt.resolvedUrl("shaders/launch.frag.qsb?v=afaaed8d")
            }

            // ---- the search field ----
            Item {
                id: field
                width: Math.min(560, win.width * 0.4)
                height: 44
                x: Math.round((win.width - width) / 2)
                y: Math.round(Math.max(48, win.height * 0.08))

                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.alpha("white", root.flying ? 0 : 0.22)
                }
                G { x: 16; anchors.verticalCenter: parent.verticalCenter; glyph: 0xF0349; color: Look.dim; font.pixelSize: 16 }
                TextInput {
                    id: input
                    anchors { fill: parent; leftMargin: 46; rightMargin: 16 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Look.text
                    selectionColor: Qt.alpha(Look.accent, 0.4)
                    clip: true
                    font { family: Look.sans; pixelSize: 15 }
                    onTextChanged: { root.query = text; wobble.restart() }
                    onAccepted: root.launch()
                    Keys.onPressed: e => {
                        if (e.key === Qt.Key_Right && cursorPosition === text.length) root.move(1, 0)
                        else if (e.key === Qt.Key_Left && cursorPosition === 0) root.move(-1, 0)
                        else if (e.key === Qt.Key_Down) root.move(0, 1)
                        else if (e.key === Qt.Key_Up) root.move(0, -1)
                        else if (e.key === Qt.Key_Tab) root.move(1, 0)
                        else if (e.key === Qt.Key_Backtab) root.move(-1, 0)
                        else if (e.key === Qt.Key_PageDown) root.turn(1)
                        else if (e.key === Qt.Key_PageUp) root.turn(-1)
                        else if (e.key === Qt.Key_Escape) text ? text = "" : root.open = false
                        else return
                        e.accepted = true
                    }
                    T {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !input.text
                        text: `Search ${LaunchState.apps.length} apps`
                        color: Look.faint
                        font.pixelSize: 15
                    }
                }
            }

            // ---- the grid ----
            Repeater {
                model: root.apps
                Item {
                    id: tile
                    required property var modelData
                    required property int index
                    readonly property bool chosen: index === root.sel
                    x: win.tileX(index)
                    y: win.tileY(index)
                    width: win.cellW
                    height: win.cellH
                    visible: x + width > 0 && x < win.width

                    Image {
                        id: ic
                        x: Math.round((parent.width - width) / 2)
                        y: Math.round(parent.height * 0.14)
                        width: win.icon
                        height: win.icon
                        sourceSize: Qt.size(win.icon * win.devicePixelRatio, win.icon * win.devicePixelRatio)
                        asynchronous: true
                        source: LaunchState.icon(tile.modelData.icon)
                    }
                    Text {
                        anchors { top: ic.bottom; topMargin: 10; left: parent.left; right: parent.right; leftMargin: 10; rightMargin: 10 }
                        horizontalAlignment: Text.AlignHCenter
                        text: tile.modelData.name
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        color: tile.chosen ? Look.text : Qt.alpha(Look.text, 0.82)
                        font { family: Look.sans; pixelSize: 12; weight: tile.chosen ? Font.DemiBold : Font.Normal }
                    }
                    // the drop follows the pointer, but only when the pointer itself moves: tiles
                    // sliding under a resting pointer don't take the selection from the keys
                    HoverHandler {
                        cursorShape: Qt.PointingHandCursor
                        onPointChanged: {
                            const s = point.scenePosition
                            if (!root.ptrSeen) { root.ptr = s; root.ptrSeen = true; return }
                            if (!hovered || (s.x === root.ptr.x && s.y === root.ptr.y)) return
                            root.ptr = s
                            root.sel = tile.index
                        }
                    }
                    TapHandler { onTapped: { root.sel = tile.index; root.launch() } }
                }
            }

            T {
                anchors.horizontalCenter: parent.horizontalCenter
                y: win.gy + win.cellH
                visible: !root.apps.length
                text: "No app called “" + root.query + "”"
                color: Look.dim
                font.pixelSize: 15
            }

            // ---- the pages ----
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: win.gy + root.rowsPer * win.cellH + 24
                spacing: 7
                visible: root.pages > 1
                Repeater {
                    model: root.pages
                    Rectangle {
                        required property int index
                        readonly property bool on: index === root.page
                        width: on ? 20 : 7
                        height: 7
                        radius: 3.5
                        color: on ? Look.accent : Qt.alpha("white", 0.3)
                        Behavior on width { Anim { type: "fast" } }
                        Behavior on color { ColorAnimation { duration: Look.ms("effects") } }
                        TapHandler { onTapped: root.turn(parent.index - root.page) }
                    }
                }
            }
        }
    }
}
