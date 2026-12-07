import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.islands

// The window you're in, as a poster: a still of the window is the card's backdrop, melting into
// the glass, with its app and what's in it set over the foot. Under it one strip of what you
// can do to it: float, pin (a floating window only), fullscreen | send it to a workspace
// (yours lit) | close. The still is taken once, when the card opens.
Panel {
    id: p
    implicitWidth: 320
    spacing: 10
    readonly property var w: hit?.focused ?? null
    readonly property var o: w?.lastIpcObject ?? ({})
    readonly property int wsId: w?.workspace?.id ?? 0
    readonly property var spaces: Hyprland.workspaces.values.filter(s => s.id > 0).map(s => s.id).sort((a, b) => a - b)
    // Hyprland's Lua config only takes hl.dsp.* dispatches; they act on the focused window
    function dsp(c) { Hyprland.dispatch(c); Qt.callLater(Hyprland.refreshToplevels) }

    Item {
        width: parent.width
        height: 170
        // the still, at the window's own shape, filling the width
        Item {
            id: poster
            anchors.fill: parent
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: mask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            ScreencopyView {
                anchors.centerIn: parent
                width: parent.width
                height: p.o.size ? width * p.o.size[1] / p.o.size[0] : parent.height
                captureSource: p.w?.wayland ?? null
                live: false
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.15; color: "transparent" }
                    GradientStop { position: 0.6; color: Qt.alpha(Look.surface, 0.85) }
                    GradientStop { position: 1.0; color: Look.surface }
                }
            }
        }
        Rectangle { id: mask; anchors.fill: parent; radius: 14; visible: false; layer.enabled: true }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 10 }
            Row {
                spacing: 8
                AppIcon { appId: Apps.id(p.w); size: 18 }
                T { text: p.w ? Apps.name(p.w) : ""; font.pixelSize: 17; font.weight: Font.Bold; anchors.verticalCenter: parent.verticalCenter }
            }
            T {
                width: parent.width
                text: [p.w ? Apps.crumb(p.w) : "", p.wsId ? "workspace " + p.wsId : "", p.o.floating ? "floating" : "tiled", p.o.pinned ? "pinned" : "", p.o.xwayland ? "XWayland" : ""].filter(s => s).join("  ·  ")
                color: Look.dim
                font.pixelSize: Look.small
                elide: Text.ElideRight
            }
        }
    }

    // ---- what you can do to it ----
    Row {
        spacing: 6
        Act { glyph: p.o.floating ? 0xF05B2 : 0xF05AF; on: !!p.o.floating; tip: "float"; onHit: p.dsp('hl.dsp.window.float({action = "toggle"})') }
        Act { glyph: 0xF0403; on: !!p.o.pinned; tip: "pin"; enabled: !!p.o.floating; onHit: p.dsp('hl.dsp.window.pin({action = "toggle"})') }
        Act { glyph: p.w?.wayland?.fullscreen ? 0xF0294 : 0xF0293; on: !!p.w?.wayland?.fullscreen; tip: "fullscreen"; onHit: { if (p.w?.wayland) p.w.wayland.fullscreen = !p.w.wayland.fullscreen; p.ctl.hide() } }
        Rectangle { width: 1; height: 28; color: Look.line }
        Repeater {
            model: p.spaces.slice(0, 6)
            Act {
                required property int modelData
                text: modelData
                on: modelData === p.wsId
                tip: "send to " + modelData
                width: 26
                onHit: if (modelData !== p.wsId) p.dsp(`hl.dsp.window.move({workspace = ${modelData}, follow = false})`)
            }
        }
        Rectangle { width: 1; height: 28; color: Look.line }
        Act { glyph: 0xF0156; tone: Look.alert; tip: "close"; onHit: { p.w?.wayland?.close(); p.ctl.hide() } }
    }

    component Act: Rectangle {
        id: a
        property int glyph: 0
        property string text: ""
        property bool on: false
        property string tip
        property color tone: Look.accent
        signal hit()
        width: 32; height: 28; radius: 9
        opacity: enabled ? 1 : 0.35
        color: on ? Qt.alpha(tone, 0.22) : tone === Look.alert ? (h.hovered ? Look.alert : Qt.alpha(Look.alert, 0.16)) : h.hovered ? Look.hover : Look.raise
        Behavior on color { Fade {} }
        G { visible: a.glyph; anchors.centerIn: parent; glyph: a.glyph; font.pixelSize: 14; color: a.tone === Look.alert ? (h.hovered ? Look.accentInk : Look.alert) : a.on ? a.tone : Qt.alpha(Look.text, 0.86) }
        T { visible: a.text !== ""; anchors.centerIn: parent; text: a.text; font.pixelSize: 11; font.weight: Font.Bold; color: a.on ? a.tone : Look.dim }
        HoverHandler { id: h; cursorShape: a.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
        TapHandler { enabled: a.enabled; onTapped: a.hit() }
    }
}
