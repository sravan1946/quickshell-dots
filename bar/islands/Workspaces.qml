import QtQuick
import Quickshell
import Quickshell.Hyprland

// Workspace numbers, each with the app open there as a small icon on its corner (an empty one is
// just its number), and the accent "worm" behind the active one. Its two edges move
// separately: the one in the direction of travel leads, the other follows, so it stretches
// and settles (CRAFT.md rule 20). Click a number to go there, scroll to step; a workspace
// holding a window that wants attention gets an amber ring that breathes once a second.
// The worm is a lens (shaders/lens.frag, the kit's GlassLens): at rest tinted glass with the studio
// light on, the island showing a little through it; travelling, clear glass with a light tint that
// swells, bends and magnifies the numbers it passes. The same two edges place it. It is a static
// item at rest (the row's texture only redraws when the row changes); the springs and frame clock
// run only while it moves (rule 17).
Item {
    id: ws
    property var ctl
    property var monitor
    readonly property var list: Hyprland.workspaces.values.filter(w => w.id > 0 && w.monitor === monitor).sort((a, b) => a.id - b.id)
    readonly property int active: monitor?.activeWorkspace?.id ?? 0

    implicitWidth: row.implicitWidth
    implicitHeight: Look.item
    anchors.verticalCenter: parent?.verticalCenter

    // Hyprland's Lua config only takes hl.dsp.* dispatches
    function goto(id) { Hyprland.dispatch(`hl.dsp.focus({workspace="${id}"})`) }
    function step(dir) {
        const ids = list.map(w => w.id)
        const next = dir > 0 ? ids.find(i => i > active) : ids.filter(i => i < active).pop()
        if (next !== undefined) goto(next)
    }

    // ---- the worm ----
    property real l: 0
    property real r: 0
    property int was: 0
    property real gl: 0                  // where the edges are headed
    property real gr: 0
    property bool switched: false        // the active workspace changed (a neighbour moving it does not open the lens)
    function place(animate) {
        if (sliding) return   // a swipe is moving the lens; slideEnd places it
        const it = row.children.find(c => c.wsId === active && c.visible)
        if (!it) return
        // a delegate that was just created sits at x 0 until the Row positions it; its onXChanged
        // calls back here once it has
        if (it.x === 0 && it !== row.children.find(c => c.wsId && c.visible)) return
        const a = it.x, b = it.x + it.width
        gl = a; gr = b
        if (!animate) { lead.stop(); trail.stop(); l = a; r = b; was = active; switched = false; return }
        if (switched && was !== 0) travel = glass = true
        switched = false
        const fwd = active > was
        lead.property = fwd ? "r" : "l"; lead.to = fwd ? b : a
        trail.property = fwd ? "l" : "r"; trail.to = fwd ? a : b
        lead.restart(); trail.restart()
        was = active
    }
    onActiveChanged: if (!sliding) { switched = true; Qt.callLater(place, true) }
    Component.onCompleted: Qt.callLater(place, false)
    NumberAnimation {
        id: lead
        target: ws
        duration: 220 * Look.speed
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.34, 1.3, 0.64, 1, 1, 1]
    }
    NumberAnimation {
        id: trail
        target: ws
        duration: 480 * Look.speed
        easing.type: Easing.BezierSpline
        easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1]
    }
    // ---- the lens ----
    // The kit's numbers (engine.ts, glass-lens.tsx): the press spring opens it. Springs are
    // engine.ts's closed-form stepSpring, stepped by the FrameAnimation below, which runs only
    // while the lens moves. (GLOW's landing light is left out: it read as a colour flash.)
    component Spr: QtObject {
        property real x
        property real v
        function to(goal, omega, zeta, dt) {
            const d = x - goal
            let nx, nv
            if (zeta > 0.9995) {
                const b = v + omega * d, e = Math.exp(-omega * dt)
                nx = goal + (d + b * dt) * e
                nv = (v - omega * b * dt) * e
            } else {
                const wd = omega * Math.sqrt(1 - zeta * zeta)
                const b = (v + zeta * omega * d) / wd
                const e = Math.exp(-zeta * omega * dt)
                const c = Math.cos(wd * dt), s = Math.sin(wd * dt)
                const q = (d * c + b * s) * e
                nx = goal + q
                nv = e * wd * (b * c - d * s) - zeta * omega * q
            }
            const k = Math.max(1, Math.abs(goal))
            if (Math.abs(nx - goal) < 5e-4 * k && Math.abs(nv) < 0.005 * k) { x = goal; v = 0; return false }
            x = nx; v = nv
            return true
        }
    }
    property bool glass: false           // the lens is moving
    property bool travel: false          // it is clear: the numbers read unselected, as the glass shows them
    readonly property real tint: 0.62    // how much of the accent the resting glass takes in the middle...
    readonly property real tintFar: 0.2  // ...and while it travels
    // what the resting glass looks like over the island: the colour the corner icons' rings must be
    readonly property color tone: Qt.tint(Qt.rgba(Look.surface.r, Look.surface.g, Look.surface.b, 1), Qt.alpha(Look.accent, tint))
    readonly property Spr press: Spr {}
    function mix(a, b, t) { return a + (b - a) * t }
    function tick(dt) {
        dt = Math.min(dt, 0.05) / Look.speed
        if (sliding) {
            // dragged: the edges follow the finger on the kit's drag spring, the glass held open
            dl.to(sl, 40, 0.999, dt)
            dr.to(sr, 40, 0.999, dt)
            l = dl.x; r = dr.x
            press.to(1, 16, 0.6, dt)
            travel = true
            return
        }
        // clear until it is within 6% of a button's width of where it is going
        const far = Math.abs((l + r - gl - gr) / 2) > 0.06 * (gr - gl)
        const a = press.to(far ? 1 : 0, 16, 0.6, dt)
        travel = far
        if (!(far || a || lead.running || trail.running)) {
            glass = travel = false
            press.x = press.v = 0
        }
    }
    FrameAnimation { running: ws.glass; onTriggered: ws.tick(frameTime) }

    // ---- a workspace swipe ----
    // Hyprland names the new workspace only when a 3-finger swipe ends, so the compositor plugin
    // (hypr/beatglow) posts `wsslide>>MONITOR,ID:FRAC,...` while it is held and through its release
    // animation: each workspace on that monitor that is partly on screen, FRAC = its offset in
    // monitor widths, positive = displaced right (4:-0.5,5:0.5 is half way from 4 to 5), then
    // `wsslide>>MONITOR,end`. The lens sits at the sum of the buttons weighted by 1-|FRAC|, so it
    // follows the finger as clear glass; `end` hands it back to the active workspace, where it
    // lands like after a click. Nothing runs when no swipe is happening (rule 17).
    property bool sliding: false
    property real sl: 0                  // the lens's edges as the swipe has them
    property real sr: 0
    readonly property Spr dl: Spr {}
    readonly property Spr dr: Spr {}
    function slideEvent(data) {
        const parts = data.split(",")
        if (parts[0] !== monitor?.name) return
        if (parts[1] === "end") return slideEnd()
        const btns = row.children.filter(c => c.wsId && c.visible)
        if (!btns.length) return
        let sum = 0, cx = 0, bw = 0
        for (const e of parts.slice(1)) {
            const [id, f] = e.split(":")
            // a workspace the bar has no button for (a swipe that makes a new one) clamps to the nearest
            const b = btns.reduce((m, c) => Math.abs(c.wsId - id) < Math.abs(m.wsId - id) ? c : m)
            const k = 1 - Math.abs(f)
            sum += k; cx += k * (b.x + b.width / 2); bw += k * b.width
        }
        if (sum < 0.01) return
        sl = (cx - bw / 2) / sum; sr = (cx + bw / 2) / sum
        dog.restart()
        if (sliding) return
        lead.stop(); trail.stop()
        dl.x = l; dl.v = 0; dr.x = r; dr.v = 0
        sliding = travel = glass = true
    }
    function slideEnd() {
        dog.stop()
        if (!sliding) return
        sliding = false
        switched = true
        Qt.callLater(place, true)
    }
    Timer { id: dog; interval: 3000; onTriggered: ws.slideEnd() }   // the plugin went quiet
    Connections {
        target: Hyprland
        function onRawEvent(e) { if (e.name === "wsslide") ws.slideEvent(e.data) }
    }

    ShaderEffect {
        id: fx
        readonly property real padX: 16  // room for the swell and the shadow
        readonly property real padY: 24
        x: -padX; y: -padY
        width: ws.width + 2 * padX
        height: ws.height + 2 * padY
        visible: ws.r > ws.l
        readonly property real pc: Math.min(Math.max(ws.press.x, 0), 1)
        readonly property real p: Math.min(Math.max(ws.press.x, -0.12), 1.15)
        readonly property real hx: Math.max(ws.r - ws.l, 1) / 2 * (1 + 0.12 * p)
        readonly property real hy: Look.item / 2 * (1 + 0.35 * p)
        readonly property real dpr: QsWindow.window?.devicePixelRatio ?? 1
        readonly property rect span: Qt.rect(-padX, -padY, width, height)

        property vector2d res: Qt.vector2d(width, height)
        property vector2d center: Qt.vector2d(padX + (ws.l + ws.r) / 2, padY + Look.item / 2)
        property vector2d halfSize: Qt.vector2d(hx, hy)
        property real radius: Math.max(0, Math.min(hx, hy) - 0.5)
        property real unit: Look.item / 80
        property real bevel: ws.mix(33.6, 62 * 0.9, pc)
        // at rest the glass is see-through, so it must not bend or blur the active number: the kit's
        // frosted rest values (bend 6, mip 4) only hide under its opaque frost
        // (half the kit's bend: its labels sit mid-lens; ours have app icons on the rim, which it smeared)
        property real bend: ws.mix(0, 37, pc) * 0.9 * ws.mix(0.06, 1, pc) * 0.5
        property real mag: 0.12 * pc
        property real disp: 0.12 * pc
        property real blurC: 0.35
        property real blurE: 2.2
        property real strength: 1
        property real tint: ws.mix(ws.tint, ws.tintFar, pc)
        property real shadow: 0.12 * ws.mix(0.55, 1, pc) * pc
        property real shSoft: 34 * 0.9 * ws.mix(0.6, 1, pc)
        property real shOff: 22 * 0.9 * ws.mix(0.5, 1, pc)
        property color color: Look.accent
        // the lens draws the row (as it is outside the glass), so the row itself is hidden. The
        // texture follows the row as it changes and is otherwise left alone.
        property var back: ShaderEffectSource {
            sourceItem: row
            sourceRect: fx.span
            hideSource: true
            mipmap: true
        }
        fragmentShader: Qt.resolvedUrl("../shaders/lens.frag.qsb?v=a2679102")
    }

    // a slow breath for urgent rings: a stepped timer, not a looping animation (rule 17)
    property bool breath: true
    Timer {
        interval: 700
        repeat: true
        running: ws.list.some(w => w.urgent && w.id !== ws.active)
        onTriggered: ws.breath = !ws.breath
        onRunningChanged: if (!running) ws.breath = true
    }

    // one workspace's face: its number, and the app open there as a small icon on its corner, cut
    // out of the number by a ring of whatever is behind it (the island, or the worm on the active
    // one). `clear`: how clear the lens is (its press, 0..1). The active one reads as the others do
    // while the glass is mostly clear and turns ink once it is half way back to its tint: a blend of
    // the two colours passes through the glass's own tone and vanishes, so it switches (with a
    // quick fade) at the point both read, and not when the lens arrives, while it is still clear.
    component Face: Item {
        id: f
        required property var hit
        property real clear: 0
        property color tone                  // the resting glass over the island
        property bool moving: false          // the lens is on its way (it turns ink only on landing)
        readonly property bool lit: hit.on && !moving && clear < 0.5
        width: hit.occupied ? big.implicitWidth + 11 : small.implicitWidth
        height: Look.item
        T {
            id: big
            visible: f.hit.occupied
            height: Look.item
            text: f.hit.modelData.name
            font.pixelSize: Look.barText + 1
            font.weight: Font.Bold
            color: f.lit ? Look.accentInk : f.hit.urgent ? Look.urgent
                : f.hit.hovered || f.hit.hot ? Look.text : Look.dim
            Behavior on color { Fade {} }
        }
        Rectangle {
            visible: f.hit.occupied
            x: big.implicitWidth - 1
            y: parent.height / 2 + 0.5
            width: 12; height: 12; radius: 6
            color: f.lit ? f.tone : Qt.rgba(Look.surface.r, Look.surface.g, Look.surface.b, 1)
            Behavior on color { Fade {} }
            AppIcon {
                anchors.centerIn: parent
                appId: f.hit.apps[0] ?? ""
                size: 10
                opacity: f.lit || f.hit.hovered || f.hit.hot ? 1 : 0.8
            }
        }
        T {
            id: small
            visible: !f.hit.occupied
            height: Look.item
            text: f.hit.modelData.name
            font.pixelSize: Look.barText
            font.weight: Font.Bold
            color: f.lit ? Look.accentInk : f.hit.urgent ? Look.urgent
                : f.hit.hovered || f.hit.hot ? Look.text : Look.faint
            Behavior on color { Fade {} }
        }
    }

    Row {
        id: row
        height: Look.item
        Repeater {
            // the live model, not ws.list: a JS array is a new model on every workspace add/remove
            // and the Repeater would rebuild every button (at x 0, at min width) each time
            model: Hyprland.workspaces
            Hit {
                id: w
                required property HyprlandWorkspace modelData
                visible: modelData.id > 0 && modelData.monitor === ws.monitor
                readonly property int wsId: modelData.id
                readonly property bool on: modelData.id === ws.active
                readonly property bool urgent: modelData.urgent && !on
                readonly property bool occupied: modelData.toplevels.values.length > 0
                readonly property var apps: [...new Set(modelData.toplevels.values.map(t => Apps.id(t)).filter(a => a))].slice(0, 4)
                key: "ws:" + modelData.id
                property var arg: modelData
                wash: false
                tapOpens: false
                padX: occupied ? 5 : 0
                spacing: 0
                minWidth: 24
                Component.onCompleted: ws.ctl?.register(this)
                // follow the active button as neighbours come and go and its app icons change
                onXChanged: if (on) Qt.callLater(ws.place, ws.was !== 0)
                onWidthChanged: if (on) Qt.callLater(ws.place, ws.was !== 0)
                onClicked: b => { if (b === Qt.LeftButton) ws.goto(modelData.id) }
                onScrolled: s => ws.step(-s)

                Rectangle {
                    parent: w
                    anchors { fill: parent; margins: 3 }
                    radius: height / 2
                    color: "transparent"
                    border.color: Look.urgent
                    border.width: 1.5
                    opacity: w.urgent ? (ws.breath ? 1 : 0.3) : 0
                    visible: opacity > 0
                    Behavior on opacity { Anim { type: "effects"; duration: 600 * Look.speed } }
                }
                Face { hit: w; clear: Math.min(Math.max(ws.press.x, 0), 1); moving: ws.travel; tone: ws.tone }
            }
        }
    }
}
