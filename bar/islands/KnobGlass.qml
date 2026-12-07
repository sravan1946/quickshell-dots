import QtQuick
import Quickshell

// The glass knob drawn by shaders/knob.frag over a track layer (`track`, a ShaderEffectSource
// with mipmap on). Switch and Slide size and place it so its box is the layer's, and set `lens`
// (Glass.pressedLens plus x, y, stretchX, stretchY, shiftX, all in design units) and `unit`
// (px per design unit) from their springs.
ShaderEffect {
    id: g
    property var track
    property real unit: 1
    property var lens: ({ hx: 1, hy: 1, radius: 1, bevel: 1, refract: 0, mag: 0, disp: 0, blurC: 0, blurE: 0, frost: 1,
                          rim: 0, caustic: 0, inner: 0, topRefl: 0, shOp: 0, shSoft: 1, shOff: 0, x: 0, y: 0, stretchX: 1, stretchY: 1, shiftX: 0 })
    readonly property real dpr: QsWindow.window?.devicePixelRatio ?? 1

    // what the glass shows where the track layer is empty: the card
    property color surface: Qt.tint(Qt.rgba(Look.surface.r, Look.surface.g, Look.surface.b, 1), Look.raise)
    property color frostC: "#ffffff"
    property color frostE: "#e9ebef"

    property var src: track
    property vector2d res: Qt.vector2d(width, height)
    property vector2d center: Qt.vector2d(lens.x, lens.y)
    property vector2d stretch: Qt.vector2d(lens.stretchX, lens.stretchY)
    property vector2d hsize: Qt.vector2d(lens.hx, lens.hy)
    property real devPx: 1 / (unit * dpr)
    // the kit's mip levels are for 2.27 device px per design unit
    property real blurShift: Math.log2(Math.max(unit * dpr / 2.27, 1e-3))
    property real shiftX: lens.shiftX
    property real radius: lens.radius
    property real bevel: lens.bevel
    property real refrAmt: lens.refract
    property real mag: lens.mag
    property real disp: lens.disp
    property real blurC: lens.blurC
    property real blurE: lens.blurE
    property real topRefl: lens.topRefl
    property real frost: lens.frost
    property real inner: lens.inner
    property real rim: lens.rim
    property real caustic: lens.caustic
    property real shSoft: lens.shSoft
    property real shOff: lens.shOff
    property real shOp: lens.shOp

    fragmentShader: Qt.resolvedUrl("../shaders/knob.frag.qsb?v=4920936c")
}
