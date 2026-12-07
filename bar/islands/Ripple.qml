import QtQuick
import Quickshell
import qs

// The notification ripple (the kit's Gather, glass-gather.ts, constants GATHER): as a toast
// drops out of the bell the bar leans in towards the bell, lets go, and a ripple runs out of
// the bell along the islands (shaders/ripple.frag). It draws a picture of the islands
// (`content`, the strip down to the end of their shadows) in their place while it runs, so the
// loader that holds it is active only for those ~1.5 s (rule 17); the real islands come back
// when it goes. It has no handlers, and the window's input mask is the islands' own.
Item {
    id: rp

    required property Item content   // the bar's islands
    property real originX: 0         // the bell's centre, in the content's coordinates
    property real originY: 0
    signal finished()

    // the kit's numbers (GATHER), ms
    readonly property real leanIn: 360
    readonly property real release: 220
    readonly property real run: 1100
    readonly property real ramp: 140
    readonly property real ringIn: 120
    readonly property real peek: 0.08
    // the field ends where the farthest island does: the ripple runs along the whole bar
    property real span: 420
    readonly property real reach: span * 1.15

    property real t: 0               // ms since it began, at nominal speed
    property real from: 0            // how far in the bar already was when this one took over
    function ease(x) { return x * x * (3 - 2 * x) }
    function unit(x) { return Math.max(0, Math.min(1, x)) }
    readonly property real since: Math.max(0, t - leanIn)
    readonly property real k: unit(since / run)
    readonly property real gather: t < leanIn ? from + (1 - from) * ease(t / leanIn) * (t / leanIn)
        : Math.pow(Math.max(0, 1 - since / release), 2)
    readonly property real front: (peek + (1 - peek) * (1 - Math.pow(1 - k, 2.4))) * reach
    readonly property real ring: Math.pow(1 - k, 1.2) * ease(unit(since / ramp)) * ease(unit(since / ringIn))

    function play(x, y) {
        originX = x; originY = y
        span = Math.max(120, Math.max(x, width - x) / 1.15)
        from = gather
        go.restart()
    }
    NumberAnimation { id: go; target: rp; property: "t"; from: 0; to: rp.leanIn + rp.run; duration: (rp.leanIn + rp.run) * Look.speed; onFinished: rp.finished() }

    width: content.width
    height: Look.top + Look.h + 44
    ShaderEffectSource {
        id: pic
        sourceItem: rp.content
        sourceRect: Qt.rect(0, 0, rp.width, rp.height)
        hideSource: true
        mipmap: true
        live: true
    }
    ShaderEffect {
        anchors.fill: parent
        property variant source: pic
        property real amp: Math.max(0.25, Math.min(1, rp.span / 600))
        property vector4d wave: Qt.vector4d(6, 22, 8, 5)        // haze, crest, trough, wake (blur cut from 16 / 14: the bar is 26 px tall)
        property vector2d res: Qt.vector2d(width, height)
        property vector2d o: Qt.vector2d(rp.originX, rp.originY)
        property vector2d lean: Qt.vector2d(0.16, 0.45)         // pull, falloff
        property real dpr: QsWindow.window?.devicePixelRatio ?? 1
        property real span: rp.span
        property real reach: rp.reach
        property real gather: rp.gather
        property real haze: rp.gather
        property real front: rp.front
        property real crestW: 0.5 * rp.reach / Math.sqrt(28)    // the crest's half-width (GATHER.tight)
        property real ring: rp.ring
        property real split: 2
        fragmentShader: Qt.resolvedUrl("../shaders/ripple.frag.qsb?v=4c259a48")
    }
}
