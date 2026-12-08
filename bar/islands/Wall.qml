import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// The wallpaper the islands' clear glass refracts (shaders/island.frag), loaded once per screen:
// scaled to cover the screen and cropped at the sides the way awww draws it, at device px, and
// only the strip along the top where the islands are (nothing else is ever behind them: a
// separate window keeps windows clear of that strip). `image` is the texture; `uv` is what the
// shader needs to find a screen px in it (1 / the screen's width, 1 / the strip's height, in px).
// It reloads when the wallpaper's file changes (Look.wall).
Item {
    id: w

    readonly property Item image: img
    readonly property real strip: 64         // px kept from the top
    readonly property real dpr: QsWindow.window?.devicePixelRatio ?? 1
    readonly property real sw: QsWindow.window?.width ?? 0
    readonly property real sh: QsWindow.window?.height ?? 0
    readonly property vector2d uv: Qt.vector2d(1 / Math.max(sw, 1), dpr / Math.max(img.sourceClipRect.height, 1))
    visible: false

    // 0..1 while a special workspace is out on this screen: Hyprland then blurs and dims
    // (dim_special) everything behind it, wallpaper included, so the glass does the same
    readonly property var monitor: QsWindow.window?.monitor ?? null
    property bool specialOpen: !!monitor?.lastIpcObject?.specialWorkspace?.name
    property real special: specialOpen ? 1 : 0
    Behavior on special { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Connections {
        target: Hyprland
        // activespecial>>NAME,MONITOR (an empty NAME: closed)
        function onRawEvent(e) {
            if (e.name !== "activespecial") return
            const i = e.data.lastIndexOf(",")
            if (e.data.slice(i + 1) === w.monitor?.name) w.specialOpen = i > 0
        }
    }

    // the picture's shape, from a tiny decode: whether it is wider than the screen decides which
    // side covers
    Image {
        id: probe
        source: Look.wall ? "file://" + Look.wall : ""
        sourceSize: Qt.size(64, 64)
    }
    Image {
        id: img
        readonly property real aspect: probe.implicitWidth / Math.max(probe.implicitHeight, 1)
        readonly property real dw: w.sw * w.dpr
        readonly property real dh: w.sh * w.dpr
        readonly property bool byHeight: aspect >= dw / Math.max(dh, 1)
        readonly property real lw: byHeight ? Math.round(dh * aspect) : dw
        readonly property real lh: byHeight ? dh : Math.round(dw / Math.max(aspect, 0.01))
        source: probe.status === Image.Ready && dw > 0 ? probe.source : ""
        asynchronous: true
        mipmap: true
        cache: false
        sourceSize: byHeight ? Qt.size(0, dh) : Qt.size(dw, 0)
        sourceClipRect: Qt.rect(Math.max(0, Math.floor((lw - dw) / 2)), Math.max(0, Math.floor((lh - dh) / 2)), dw, Math.min(w.strip * w.dpr, dh))
    }
}
