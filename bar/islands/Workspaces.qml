import QtQuick
import Quickshell
import Quickshell.Hyprland

// Workspace numbers, each with the app open there as a small icon on its corner (an empty one is
// just its number), and the accent "worm" behind the active one. Its two edges move
// separately: the one in the direction of travel leads, the other follows, so it stretches
// and settles (CRAFT.md rule 20). Click a number to go there, scroll to step; a workspace
// holding a window that wants attention gets an amber ring that breathes once a second.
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
    function place(animate) {
        const it = row.children.find(c => c.wsId === active && c.visible)
        if (!it) return
        // a delegate that was just created sits at x 0 until the Row positions it; its onXChanged
        // calls back here once it has
        if (it.x === 0 && it !== row.children.find(c => c.wsId && c.visible)) return
        const a = it.x, b = it.x + it.width
        if (!animate) { lead.stop(); trail.stop(); l = a; r = b; was = active; return }
        const fwd = active > was
        lead.property = fwd ? "r" : "l"; lead.to = fwd ? b : a
        trail.property = fwd ? "l" : "r"; trail.to = fwd ? a : b
        lead.restart(); trail.restart()
        was = active
    }
    onActiveChanged: Qt.callLater(place, true)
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
    Rectangle {
        x: ws.l
        width: Math.max(0, ws.r - ws.l)
        height: Look.item
        radius: Look.item / 2
        color: Look.accent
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
                // the number first; the app open there as a small icon on its corner, cut out of the
                // number by a ring of whatever is behind it (the island, or the worm on the active one)
                Item {
                    visible: w.occupied
                    width: big.implicitWidth + 11
                    height: Look.item
                    T {
                        id: big
                        height: Look.item
                        text: w.modelData.name
                        font.pixelSize: Look.barText + 1
                        font.weight: Font.Bold
                        color: w.on ? Look.accentInk : w.urgent ? Look.urgent
                            : w.hovered || w.hot ? Look.text : Look.dim
                        Behavior on color { Fade {} }
                    }
                    Rectangle {
                        x: big.implicitWidth - 1
                        y: parent.height / 2 + 0.5
                        width: 12; height: 12; radius: 6
                        color: w.on ? Look.accent : Qt.rgba(Look.surface.r, Look.surface.g, Look.surface.b, 1)
                        AppIcon {
                            anchors.centerIn: parent
                            appId: w.apps[0] ?? ""
                            size: 10
                            opacity: w.on || w.hovered || w.hot ? 1 : 0.8
                        }
                    }
                }
                T {
                    visible: !w.occupied
                    height: Look.item
                    text: w.modelData.name
                    font.pixelSize: Look.barText
                    font.weight: Font.Bold
                    color: w.on ? Look.accentInk : w.urgent ? Look.urgent
                        : w.hovered || w.hot ? Look.text : w.occupied ? Look.dim : Look.faint
                    Behavior on color { Fade {} }
                }
            }
        }
    }
}
