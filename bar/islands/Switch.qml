import QtQuick
import "Glass.js" as Glass

// An on/off switch after the Liquid Glass kit's (controls/Switch.tsx): a frosted white pill knob
// that, while it crosses or is pressed, swells into a clear lens and bends the track under it.
// The track is drawn here, into a layer the knob shader reads; the springs run in a
// FrameAnimation only while something moves, and the layer is live only then.
Item {
    id: sw
    property bool on: false
    signal toggled()
    width: 30
    height: 18
    anchors.verticalCenter: parent?.verticalCenter

    // design units: the track is 60 tall (iOS proportions), the knob a 66 x 51 pill
    readonly property real unit: height / 60
    readonly property real pad: 4.5
    readonly property var knob: ({ w: 66, h: 51 })
    readonly property real lensScale: 1.55
    // px the lens may swell past the track, and its shadow fall
    readonly property real mx: 10
    readonly property real mt: 8
    readonly property real mb: 14
    readonly property var sim: ({ pos: { x: 0, v: 0 }, press: { x: 0, v: 0 } })
    property real pos: 0
    property var lens
    property bool moving: false

    function update() {
        const k = knob.h * lensScale / 120
        const o = Object.assign(Glass.scaleOptics(Glass.sliderOptics, k), { refraction: 26, cornerRadius: 999 })
        const l = Glass.pressedLens(sim.press.x, knob, { w: knob.w * lensScale, h: knob.h * lensScale }, 1, o)
        l.x = mx / unit + pad + knob.w / 2 + sim.pos.x * (width / unit - knob.w - 2 * pad)
        l.y = mt / unit + 30
        lens = l
        pos = sim.pos.x
    }
    Component.onCompleted: { sim.pos.x = on ? 1 : 0; update() }
    onOnChanged: moving = true
    onMovingChanged: if (!moving) Qt.callLater(layer.scheduleUpdate)

    FrameAnimation {
        running: sw.moving
        onTriggered: {
            const dt = Math.min(frameTime, 0.05) / Look.speed
            const target = sw.on ? 1 : 0
            // the knob swells into the clear lens while it crosses, then settles
            const travelling = Math.abs(sw.sim.pos.x - target) > 0.08
            const a = Glass.step(sw.sim.pos, target, 15, 0.7, dt)
            const b = Glass.step(sw.sim.press, tap.pressed || travelling ? 1 : 0, 16, 0.6, dt)
            sw.moving = a || b
            sw.update()
        }
    }

    Item {
        id: stage
        x: -sw.mx
        y: -sw.mt
        width: sw.width + 2 * sw.mx
        height: sw.height + sw.mt + sw.mb
        Rectangle {
            x: sw.mx
            y: sw.mt
            width: sw.width
            height: sw.height
            radius: height / 2
            color: Qt.alpha("white", hov.hovered ? 0.22 : 0.16)
            onColorChanged: layer.scheduleUpdate()
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Look.accent
                opacity: Math.max(0, Math.min(1, sw.pos))
                onColorChanged: layer.scheduleUpdate()
            }
        }
    }
    ShaderEffectSource {
        id: layer
        sourceItem: stage
        hideSource: true
        mipmap: true
        live: sw.moving
    }
    KnobGlass {
        x: stage.x
        y: stage.y
        width: stage.width
        height: stage.height
        track: layer
        unit: sw.unit
        lens: sw.lens
    }
    HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
    TapHandler { id: tap; onTapped: sw.toggled(); onPressedChanged: sw.moving = true }
}
