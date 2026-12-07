import QtQuick
import "Glass.js" as Glass

// A level slider: drag, click or scroll. Reports 0..1 through moved(). After the Liquid Glass
// kit's RangeSlider: a frosted white pill thumb that, held, opens into a wide clear lens that
// leads the thumb and bends the track under it, squashing and stretching with its speed. The
// track is drawn into a layer the knob shader reads; the springs run in a FrameAnimation only
// while something moves, and the layer is live only then.
Item {
    id: s
    property real value: 0
    property color fill: Look.accent
    readonly property real v: Math.max(0, Math.min(1, value))
    signal moved(real v)
    implicitWidth: 200
    implicitHeight: 18
    anchors.verticalCenter: parent?.verticalCenter

    // design units: the kit's track is 32 tall, so the bar's 6px track sets the scale
    readonly property real trackH: 6
    readonly property real unit: trackH / 32
    readonly property real length: width / unit
    readonly property var rest: ({ w: 132, h: 68 })
    readonly property var wide: ({ w: 245, h: 120 })
    // px the lens may swell past the track, and its shadow fall
    readonly property real mx: 12
    readonly property real mt: 14
    readonly property real mb: 14
    readonly property var sim: ({ val: { x: 0, v: 0 }, press: { x: 0, v: 0 }, stretch: 0 })
    property real pos: 0
    property var lens
    property bool moving: false

    function update() {
        const l = Glass.pressedLens(sim.press.x, rest, wide, 1, Glass.sliderOptics)
        const pc = Glass.sat(sim.press.x)
        const inset = l.hx * (1 - 0.44 * pc)
        l.x = mx / unit + Math.min(length - inset, Math.max(inset, sim.val.x * length - 22 * pc))
        l.y = mt / unit
        l.stretchX = 1 + Math.abs(sim.stretch)
        l.stretchY = 1 - Math.abs(sim.stretch) * 0.45
        l.shiftX = sim.stretch * -60
        lens = l
        pos = sim.val.x
    }
    Component.onCompleted: { sim.val.x = v; update() }
    onVChanged: moving = true
    onLengthChanged: update()
    onMovingChanged: if (!moving) Qt.callLater(layer.scheduleUpdate)
    onFillChanged: layer.scheduleUpdate()

    FrameAnimation {
        running: s.moving
        onTriggered: {
            const dt = Math.min(frameTime, 0.05) / Look.speed
            const a = Glass.step(s.sim.val, s.v, 30, 1, dt)
            // velocity squash and stretch
            const target = Math.max(-0.04, Math.min(0.04, s.sim.val.v * s.length * 3e-5 * 3))
            s.sim.stretch += (target - s.sim.stretch) * Math.min(1, dt * 18)
            const b = Glass.step(s.sim.press, mouse.pressed ? 1 : 0, 16, 0.6, dt)
            s.moving = a || b || Math.abs(s.sim.stretch) > 1e-4
            s.update()
        }
    }

    Item {
        id: stage
        x: -s.mx
        y: s.height / 2 - s.mt
        width: s.width + 2 * s.mx
        height: s.mt + s.mb
        Rectangle {
            x: s.mx
            y: s.mt - s.trackH / 2
            width: s.width
            height: s.trackH
            radius: height / 2
            color: Qt.alpha("white", 0.12)
            Rectangle {
                width: Math.max(height, s.pos * parent.width)
                height: parent.height
                radius: height / 2
                color: s.fill
            }
        }
    }
    ShaderEffectSource {
        id: layer
        sourceItem: stage
        hideSource: true
        mipmap: true
        live: s.moving
    }
    KnobGlass {
        x: stage.x
        y: stage.y
        width: stage.width
        height: stage.height
        track: layer
        unit: s.unit
        lens: s.lens
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        preventStealing: true
        property real startX
        property real startV
        function clamp(f) { return Math.max(0, Math.min(1, f)) }
        onPressedChanged: s.moving = true
        onPressed: e => {
            startV = s.v
            // on the track rather than the glass: jump there, then drag relative to it
            if (Math.abs(e.x - (s.lens.x * s.unit - s.mx)) > s.lens.hx * s.unit + 8 * s.unit) {
                startV = clamp(e.x / width)
                s.moved(startV)
            }
            startX = e.x
        }
        onPositionChanged: e => { if (pressed) s.moved(clamp(startV + (e.x - startX) / width)) }
        onWheel: e => s.moved(clamp(s.v + Math.sign(e.angleDelta.y) * 0.05))
    }
}
