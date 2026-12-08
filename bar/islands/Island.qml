import QtQuick
import QtQuick.Effects
import Quickshell
import "Glass.js" as Glass

// One floating piece of the bar. It sizes itself for where its slots are heading (not where
// they are mid-spring), so the island and its contents arrive together, and keeps one width
// while nothing in it changes. `align` says which way it grows: from the left edge, the right
// edge, or both ways about the centre. Its surface is clear glass (shaders/island.frag): the
// wallpaper refracted at the rim under a dark tint, lit like Liquid Glass UI's lens, shaded as
// one body with the card hanging from it and melting into a neighbouring island that comes near.
// `marks` (items at its left end, like the mic and screen-share glyphs) pinch off it as droplets of
// its glass while they show: the body pulls back, then each mark's droplet comes out. Only the
// glass moves: the layout, and so the hit box and the mask, stay as they were.
Rectangle {
    id: isl

    property string align: "left"
    property real bl: radius                 // bottom corners square off where the card joins
    property real br: radius
    property real join: 0                    // 0..1: how much the card hangs from it
    property Item card: null                 // the bar's card: it shades as one body with this island
    property var neighbours: []              // the other islands, which melt into this one when near
    property var marks: []                   // up to three items that bud off its left end as droplets
    // a kick flexing the glass (island.frag `swell`): centre x and half-width in this island's
    // coordinates, the bulge (signed: it wobbles back) and its light 0..1, and the light's colour
    property vector4d kick: Qt.vector4d(0, 0, 0, 0)
    property color glint: "white"
    default property alias content: row.data
    readonly property alias row: row
    readonly property real pad: 3

    // the width it is heading for: the row as it will be once every slot has finished springing
    readonly property real targetW: {
        let w = row.implicitWidth
        for (const c of row.children) if (c.target !== undefined) w += c.target - c.implicitWidth
        return snap(w + 2 * pad)
    }
    // where it is heading for, in the bar's coordinates (the card is placed against this)
    readonly property real targetX: align === "left" ? Look.edge
        : align === "right" ? snap(parent.width - Look.edge - targetW)
        : snap((parent.width - targetW) / 2)
    // whole device pixels: at 1.5x a half-pixel edge blurs (rule 4)
    readonly property real dpr: QsWindow.window?.devicePixelRatio ?? 1
    function snap(v) { return Math.round(v * dpr) / dpr }

    property bool ready: false
    Component.onCompleted: { Qt.callLater(() => ready = true); if (apart) { budLive = true; advanceBuds(0) } }

    y: Look.top
    height: Look.h
    width: targetW
    Behavior on width { enabled: isl.ready; Anim {} }
    x: align === "left" ? Look.edge
        : align === "right" ? snap(parent.width - Look.edge - width)
        : snap((parent.width - width) / 2)

    // ---- the droplets: the body pulls back (budBody), then each comes out a moment after the one
    // before (budOut), nearest the body first, and all go back in quickly (budIn). Springs run on
    // a frame clock that exists only while one moves (rule 17).
    readonly property bool apart: marks.some(m => m.visible)
    property bool budLive: false
    property real bodyT: 0                   // how far the body has pulled back (0..1)
    property var dropT: [0, 0, 0]            // how far each droplet is out
    property var budSp: ({ body: { x: 0, v: 0 }, out: [{ x: 0, v: 0 }, { x: 0, v: 0 }, { x: 0, v: 0 }], clock: 0 })
    onApartChanged: { budLive = true; if (apart) advanceBuds(0) }   // (a mark that is to come out starts unseen)
    readonly property real budR: Look.item / 2
    function centreOf(m) {                   // a mark's centre in this island, reactive to every move on the way
        let x = m.width / 2, y = m.height / 2
        for (let c = m; c && c !== isl; c = c.parent) { x += c.x; y += c.y }
        return Qt.point(x, y)
    }
    readonly property var centres: marks.slice(0, 3).map(m => centreOf(m))
    // the body ends a gap past the droplets that are out
    readonly property real budPull: {
        let e = 0
        for (let i = 0; i < centres.length; i++) if (marks[i].visible || dropT[i] > 0.001) e = Math.max(e, centres[i].x + budR + 4)
        return e * Math.min(bodyT, 1.2)
    }
    function advanceBuds(dt) {
        const b = Look.bud, s = budSp
        let moving = Glass.step(s.body, apart ? 1 : 0, apart ? b.body[0] : b.back[0], apart ? b.body[1] : b.back[1], dt)
        s.clock = apart ? s.clock + dt : 0
        const act = centres.map((c, i) => i).filter(i => marks[i].visible).sort((p, q) => centres[q].x - centres[p].x)
        const d = []
        for (let i = 0; i < 3; i++) {
            const m = marks[i]
            if (!m) { d.push(0); continue }
            const r = act.indexOf(i)
            const out = r >= 0 && s.clock >= b.wait + (r ? b.lead + (r - 1) * b.stagger : 0)
            if (Glass.step(s.out[i], out ? 1 : 0, out ? b.out[0] : b.back[0], out ? b.out[1] : b.back[1], dt) || (r >= 0 && !out)) moving = true
            d.push(s.out[i].x)
            // the mark rides with its droplet
            m.opacity = Glass.sat((s.out[i].x - 0.1) / 0.5)
            m.scale = Glass.lerp(b.seed, 1, Glass.sat(s.out[i].x / b.grown))
        }
        dropT = d
        bodyT = s.body.x
        budLive = moving
    }
    FrameAnimation { running: isl.budLive; onTriggered: isl.advanceBuds(frameTime / Look.speed) }
    // droplet i for a canvas whose origin is (ox, oy) from this island's corner: x, y, radius, bridge softness
    function dropIn(i, ox, oy) {
        const m = marks[i], b = Look.bud
        const d = Math.min(dropT[i], 1 + b.overshoot)
        if (!m || i > 2 || d <= 0.001) return Qt.vector4d(0, 0, 0, 0)
        let near = centres[i].x
        for (let j = 0; j < centres.length; j++) if (dropT[j] > 0.001) near = Math.max(near, centres[j].x)
        const c = centres[i]
        const size = Glass.lerp(b.seed, 1, Glass.sat(d / Math.min(1, b.grown + i * b.grownStep)))
        const soft = Look.h * b.softness * Glass.sat(d / 0.15) * (1 - Glass.sat((d - 0.8) / 0.2))
        return Qt.vector4d(Glass.lerp(Glass.lerp(near, c.x, b.from), c.x, d) + ox, c.y + oy, budR * size, soft)
    }

    // ---- the island's glass, in its own coordinates: the body less what the droplets took, sagging
    // toward the card while its neck holds (squeezed, then squashed as the neck snaps). Only the
    // shape moves: Card draws this same box for its copy of the island.
    readonly property Item hung: card && card.shown && card.isl === isl ? card : null
    readonly property real hold: hung ? hung.hold : 0
    readonly property real recoil: hung ? hung.rc : 0
    readonly property real sagHx: -Look.sag.hx * hold + Look.sag.squashX * recoil      // half-width change
    readonly property real sagHy: Look.sag.hy * hold - Look.sag.squashY * recoil       // half-height change
    readonly property vector4d glassBox: Qt.vector4d(budPull - sagHx, Look.sag.px * hold - sagHy,
        width + 2 * sagHx - budPull, height + 2 * sagHy)

    radius: Look.h / 2
    topLeftRadius: radius
    topRightRadius: radius
    bottomLeftRadius: bl
    bottomRightRadius: br
    color: "transparent"
    border.width: 0

    // the glass; its canvas reaches a little past the island for the bridges to its neighbours
    ShaderEffect {
        id: glass
        readonly property real mx: 8
        readonly property real my: 6                              // room for the sag
        readonly property real ox: isl.x - mx                    // the canvas's place in the bar
        readonly property real oy: isl.y - my
        x: -mx; y: -my
        width: isl.width + 2 * mx
        height: isl.height + 2 * my

        readonly property var wallItem: QsWindow.window?.wall ?? null
        readonly property var zero: Qt.vector4d(0, 0, 0, 0)
        property Item wall: wallItem?.image ?? null
        property vector4d wallMap: Qt.vector4d(ox, oy, wallItem?.uv.x ?? 0, wallItem?.uv.y ?? 0)
        property vector2d res: Qt.vector2d(width, height)
        property vector4d isle: Qt.vector4d(mx + isl.glassBox.x, my + isl.glassBox.y, isl.glassBox.z, isl.glassBox.w)
        property vector4d d0: isl.dropIn(0, mx, my)
        property vector4d d1: isl.dropIn(1, mx, my)
        property vector4d d2: isl.dropIn(2, mx, my)
        property vector4d isleR: Qt.vector4d(isl.topLeftRadius, isl.topRightRadius, isl.bottomRightRadius, isl.bottomLeftRadius)
        property vector4d body: isl.hung ? Qt.vector4d(isl.hung.x + isl.hung.squash / 2 - ox, isl.hung.y - oy, isl.hung.width - isl.hung.squash, isl.hung.height) : zero
        property vector4d bodyR: isl.hung ? isl.hung.bodyR : zero
        property real goo: isl.hung?.goo ?? 0
        property real fL: isl.hung?.fL ?? 1
        property real fR: isl.hung?.fR ?? 1
        property real join: isl.join
        property real mode: 0
        property real shadow: 0                  // (the card's)
        property real dpr: isl.dpr
        property real unit: Look.glassUnit
        property real vivid: Look.glassVivid
        property real special: wallItem?.special ?? 0
        property vector4d fill: Qt.vector4d(Look.glassCard.r, Look.glassCard.g, Look.glassCard.b, Look.glassCard.a)
        property vector4d tint: Qt.vector4d(Look.glassTint.r, Look.glassTint.g, Look.glassTint.b, Look.glassTint.a)
        property vector4d swell: Qt.vector4d(isl.kick.x + mx, isl.kick.y, isl.kick.z, isl.kick.w)
        property vector4d glint: Qt.vector4d(isl.glint.r, isl.glint.g, isl.glint.b, 1)

        // COHESION: the bridge to a neighbour begins once the gap is under the softness and is
        // whole at half of it
        function soft(o) {
            if (!o) return 0
            const gap = Math.max(o.x - isl.x - isl.width, isl.x - o.x - o.width)
            const t = Math.max(0, Math.min(1, (gap / Look.glassSoft - 0.5) * 2))
            const k = Look.glassSoft * (1 - t * t * (3 - 2 * t))
            return k > 0.05 ? k : 0
        }
        readonly property var na: isl.neighbours[0] ?? null
        readonly property var nb: isl.neighbours[1] ?? null
        readonly property real ka: soft(na)
        readonly property real kb: soft(nb)
        property vector4d near: Qt.vector4d(ka, kb, na && na.x > isl.x ? 1 : 0, nb && nb.x > isl.x ? 1 : 0)
        property vector4d n0: ka > 0 ? Qt.vector4d(na.x - ox, na.y - oy, na.width, na.height) : zero
        property vector4d n0R: ka > 0 ? Qt.vector4d(na.topLeftRadius, na.topRightRadius, na.bottomRightRadius, na.bottomLeftRadius) : zero
        property vector4d n1: kb > 0 ? Qt.vector4d(nb.x - ox, nb.y - oy, nb.width, nb.height) : zero
        property vector4d n1R: kb > 0 ? Qt.vector4d(nb.topLeftRadius, nb.topRightRadius, nb.bottomRightRadius, nb.bottomLeftRadius) : zero

        fragmentShader: Qt.resolvedUrl("../shaders/island.frag.qsb?v=067fd3e8")
    }
    RectangularShadow {
        z: -1
        anchors.fill: parent
        offset.y: 8
        blur: 24
        radius: isl.radius
        color: Qt.rgba(0, 0, 0, 0.28)
        cached: true
        opacity: 1 - isl.join
    }

    // an alarm rim: the island's edge glows in each colour of `alarms` (the right island: red
    // while the mic is recording, amber while the screen is shared), split side by side when
    // there's more than one. Each slice is the whole rim clipped to its share, with room for the glow.
    property var alarms: []
    component RimSlice: Item {
        id: sl
        required property int index
        required property var modelData
        property bool glow
        readonly property real from: index / isl.alarms.length
        readonly property real to: (index + 1) / isl.alarms.length
        // (the rim follows the glass body: pulled back from the droplets, sagging toward the card)
        x: isl.glassBox.x + isl.glassBox.z * from - (from === 0 ? 14 : 0)
        y: isl.glassBox.y - 14
        width: isl.glassBox.z * (to - from) + (from === 0 ? 14 : 0) + (to === 1 ? 14 : 0)
        height: isl.glassBox.w + 28
        clip: true
        opacity: 1 - 0.6 * isl.join
        RectangularShadow {
            visible: sl.glow
            x: isl.glassBox.x - sl.x; y: 14
            width: isl.glassBox.z; height: isl.glassBox.w
            radius: isl.radius
            blur: 10
            color: Qt.alpha(sl.modelData, 0.75)
        }
        Rectangle {
            visible: !sl.glow
            x: isl.glassBox.x - sl.x; y: 14
            width: isl.glassBox.z; height: isl.glassBox.w
            topLeftRadius: isl.topLeftRadius; topRightRadius: isl.topRightRadius
            bottomLeftRadius: isl.bottomLeftRadius; bottomRightRadius: isl.bottomRightRadius
            color: "transparent"
            border.width: 1.5
            border.color: sl.modelData
        }
    }
    Repeater { model: isl.alarms; RimSlice { glow: true; z: -1 } }
    Repeater { model: isl.alarms; RimSlice { glow: false } }

    // light in the glass (Isle), under the contents
    readonly property alias deco: deco
    Item { id: deco; anchors.fill: parent }

    Row {
        id: row
        height: parent.height
        spacing: 1
        x: isl.align === "left" ? isl.pad
            : isl.align === "right" ? isl.snap(parent.width - isl.pad - width)
            : isl.snap((parent.width - width) / 2)
    }

    // what the window's input mask follows: the island and the strip above it to the screen edge
    readonly property Item hitBox: hb
    Item { id: hb; y: -Look.top; width: parent.width; height: parent.height + Look.top }
}
