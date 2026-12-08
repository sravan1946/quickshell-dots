import QtQuick
import QtQuick.Effects
import Quickshell
import qs

// The one card that grows out from under an island. It is sized for the content it is
// switching to (the next panel is loaded, then measured, in the same frame: rule 7) and slides
// from item to item while open. Its surface is drawn as one liquid with the island it hangs
// from (shaders/island.frag): the two shapes merge with a smooth minimum, which rounds the inside
// corners where they meet (rule 22) and, with more reach, pulls a neck of surface between them.
// Opening and closing run on one progress value (rule 8): the card flows down out of the item
// as a bead of the island's surface, its neck thinning into the fillets as it fills out to
// full size, and closing draws it back up the same way. Each kick's wave round its outline is
// islands/Wave.qml's, drawn over it from these same numbers (bodyR, goo, fL/fR).
Item {
    id: card

    property var ctl
    property var islands: []
    property Item it: null           // the Hit it hangs from
    property string key: ""          // which panel: the Hit's key, or what attach() was asked for
    property Item isl: null          // that Hit's island
    property bool open: false
    property bool closing: false
    readonly property bool shown: open || closing
    property real p: 0               // 0 = closed, 1 = open (overshoots a little on the way)
    readonly property real beadW: 24 // how wide it starts, under the item's centre
    property real fromX: 0
    // the merge's reach in px: a thick neck while it is small, a fillet once it's out
    readonly property real goo: 30 - 12 * clamp(p, 0, 1)
    readonly property bool settled: open && !grow.running   // slides between items animate only now
    function grab(h) { fromX = h.mapToItem(parent, h.width / 2, 0).x - beadW / 2 }

    readonly property real padX: 14
    readonly property real padT: 12
    readonly property real padB: 14
    property Loader cur: la
    readonly property real targetW: snap((cur.item?.implicitWidth ?? 0) + 2 * padX)
    readonly property real targetH: snap((cur.item?.implicitHeight ?? 0) + padT + padB)
    readonly property real dpr: QsWindow.window?.devicePixelRatio ?? 1
    function snap(v) { return Math.round(v * dpr) / dpr }

    // ---- placement: centred on the item; a card that fits under its island stays under it ----
    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)) }
    readonly property real targetX: {
        if (!it || !isl) return 0
        const w = targetW, p = it.mapToItem(isl, it.width / 2, 0).x
        const gx = isl.targetX, gw = isl.targetW
        // the item's centre once the island has finished resizing
        const cx = isl.align === "left" ? gx + p
            : isl.align === "right" ? gx + gw - (isl.width - p)
            : gx + gw / 2 + (p - isl.width / 2)
        let nx = cx - w / 2
        nx = w <= gw ? clamp(nx, gx, gx + gw - w) : clamp(nx, gx + 40 - w, gx + gw - 40)
        nx = clamp(nx, 4, parent.width - 4 - w)
        // an edge within a corner's reach of the island's edge goes flush with it
        if (Math.abs(nx - gx) < 18) nx = gx
        if (Math.abs(nx + w - (gx + gw)) < 18) nx = gx + gw - w
        return snap(nx)
    }

    x: snap(fromX + (targetX - fromX) * p)
    y: Look.top + Look.h
    width: snap(beadW + (targetW - beadW) * p)
    height: targetH * Math.max(0, p)
    visible: shown
    Behavior on x { enabled: card.settled; Anim {} }
    Behavior on width { enabled: card.settled; Anim {} }
    Behavior on height { enabled: card.settled; Anim {} }

    // ---- the neck (the kit's stretch popup, engine.ts GOOEY), all read off p ----
    // While the neck holds the card is rounder (surface tension, to 1.8x); it lets go on the way
    // out (bridge 1 -> 0 over p .15-.7, back again as it closes). The moment it lets go on
    // opening, a jolt (recoil.v += kick/weight = 1) swings the card on a critically damped spring,
    // w = recoilSpeed / sqrt(weight), whose closed form is rc = t e^(-w t): a brief squash of the
    // card's width (x .012). The island's sag and squeeze (hold) are drawn by Island.qml and
    // read here through Island.glassBox: both canvases must have the same shape, or the surface leaves a gap.
    function smooth(a, b, x) { const t = clamp((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t) }
    readonly property real bridge: 1 - smooth(0.15, 0.7, p)
    property bool snapped: false
    property real rt: 0                // seconds since the snap, at nominal speed
    readonly property real rc: Math.exp(-4 / Math.sqrt(6) * rt) * rt
    readonly property real squash: 0.012 * rc * width    // the recoil's squash, sides in by this each
    // how much of the island's sag the neck is holding: it holds while the card is near, and lets go with the neck
    readonly property real hold: bridge * smooth(0, 0.6, p)
    onBridgeChanged: {
        if (bridge >= 0.5) snapped = false
        else if (open && !closing && !snapped) { snapped = true; recoil.restart() }
    }
    Anim { id: recoil; target: card; property: "rt"; from: 0; to: 2.4; duration: 2400 * Look.speed; easing.type: Easing.Linear }
    // the list: it comes in once the card is itemsAt open, a row every itemsGap s, each fading
    // in over itemsFade s (the Pane does it); on closing the rows leave together in itemsOut s
    readonly property real itemsAt: 0.85
    readonly property real itemsGap: 0.06
    readonly property real itemsFade: 0.22
    readonly property real itemsOut: 0.07

    Anim { id: grow; target: card; property: "p"; to: 1; duration: 520 * Look.speed }
    Anim { id: shrink; target: card; property: "p"; to: 0; type: "exit"; duration: 240 * Look.speed }

    // ---- the join, measured live (mid-slide and mid-close too) ----
    readonly property real gapL: isl ? x - isl.x : 0                                // > 0: card edge inside the island
    readonly property real gapR: isl ? (isl.x + isl.width) - (x + width) : 0
    readonly property real overlap: isl ? Math.min(x + width, isl.x + isl.width) - Math.max(x, isl.x) : 0
    readonly property real k: !isl ? 0 : clamp(overlap / 30, 0, 1) * clamp(height / 14, 0, 1)
    function joinOf(i) { return i === isl ? k : 0 }
    // island bottom corners: square where the card runs flush or past, round where the card sits inside
    function cornerL(i) { return Look.h / 2 * (i === isl && gapL <= 1 ? 1 - k : 1) }
    function cornerR(i) { return Look.h / 2 * (i === isl && gapR <= 1 ? 1 - k : 1) }
    // its own corners (tl, tr, br, bl): square at the top where it runs flush with the island
    readonly property real tension: 1 + 0.8 * bridge
    readonly property vector4d bodyR: Qt.vector4d(16 - 16 * (gapL >= -1 ? k : 0), 16 - 16 * (gapR >= -1 ? k : 0),
        Math.min(20, height / 2), Math.min(20, height / 2)).times(tension)
    // 0 = an edge flush with the island's (no merge along it: collinear edges would bulge), 1 = clear
    readonly property real fL: clamp(Math.abs(gapL) / 8, 0, 1)
    readonly property real fR: clamp(Math.abs(gapR) / 8, 0, 1)

    // the surface (and the card's shadow, drawn only outside it: the fill is translucent): the card merged with its island, minus the island (it draws itself)
    ShaderEffect {
        readonly property real m: 40                     // room for the neck and the fillets
        readonly property real y0: Look.top - 2         // from just above the islands
        x: -m
        y: y0 - card.y
        width: card.width + 2 * m
        height: card.y + card.height + m - y0
        visible: !!card.isl
        property vector4d body: Qt.vector4d(m + card.squash / 2, card.y - y0, card.width - card.squash, card.height)
        property vector4d bodyR: card.bodyR
        // the island's glass as the island draws it (its sag, its droplets: Island.glassBox, dropIn)
        property vector4d isle: card.isl ? Qt.vector4d(card.isl.x - card.x + m + card.isl.glassBox.x, card.isl.y - y0 + card.isl.glassBox.y,
            card.isl.glassBox.z, card.isl.glassBox.w) : Qt.vector4d(0, 0, 0, 0)
        property vector4d d0: card.isl ? card.isl.dropIn(0, card.isl.x - card.x + m, card.isl.y - y0) : Qt.vector4d(0, 0, 0, 0)
        property vector4d d1: card.isl ? card.isl.dropIn(1, card.isl.x - card.x + m, card.isl.y - y0) : Qt.vector4d(0, 0, 0, 0)
        property vector4d d2: card.isl ? card.isl.dropIn(2, card.isl.x - card.x + m, card.isl.y - y0) : Qt.vector4d(0, 0, 0, 0)
        property vector4d isleR: card.isl ? Qt.vector4d(card.isl.topLeftRadius, card.isl.topRightRadius,
            card.isl.bottomRightRadius, card.isl.bottomLeftRadius) : Qt.vector4d(0, 0, 0, 0)
        property vector4d fill: Qt.vector4d(Look.glassCard.r, Look.glassCard.g, Look.glassCard.b, Look.glassCard.a)
        property vector2d res: Qt.vector2d(width, height)
        property real goo: card.goo
        property real dpr: card.dpr
        property real fL: card.fL
        property real fR: card.fR
        // its frosted fill, shaded as one body with the island (island.frag, mode 1)
        property real mode: 1
        property real shadow: card.clamp(card.height / 40, 0, 1)
        // (the card's fill uses none of these: they are the islands' neighbours and wallpaper)
        property vector4d n0; property vector4d n0R; property vector4d n1; property vector4d n1R
        property vector4d near; property vector4d wallMap; property vector4d tint
        property vector4d swell; property vector4d glint   // (the island's kick: not the card's)
        property real join; property real vivid; property real special
        property Item wall: null
        property real unit: Look.glassUnit
        fragmentShader: Qt.resolvedUrl("../shaders/island.frag.qsb?v=067fd3e8")
    }

    Item {
        anchors.fill: parent
        clip: true
        Pane { id: la }
        Pane { id: lb }
    }

    // ---- opening, switching, closing ----
    readonly property var files: ({ sys: "Sys", ws: "Ws", wins: "Wins", media: "Media", caf: "Caf", cal: "Cal", meet: "Meet",
        net: "Net", priv: "Priv", tray: "Tray", trays: "Trays", bt: "Bt", bat: "Bat", bri: "Bri", vol: "Vol", notif: "Notif", quick: "Quick",
        toast: "Toast", level: "Level", clip: "Clip", clips: "Clips", emoji: "Emoji", glyph: "Glyphs", launched: "Launched", auth: "Auth" })
    // the island the item lives in: its ancestor (a point test picked the left island for the
    // clock whenever a long window title ran the two islands edge to edge)
    function islandOf(h) {
        for (let p = h; p; p = p.parent) for (const i of islands) if (p === i) return i
        for (const i of islands) if (i.contains(i.mapFromItem(h, h.width / 2, h.height / 2))) return i
        return null
    }
    // `as`: a panel other than the Hit's own to hang from it (the bell's notification drop)
    function attach(h, as) {
        if (!h?.key) return
        const k = as ?? h.key
        if (open && !closing && h === it && k === key) return
        if (closing && h === it && k === key) { closing = false; open = true; endT.stop(); shrink.stop(); grow.start(); cur.fadeIn(0, 0); ctl.hot = h; return }
        const name = k.split(":")[0]
        const next = cur === la ? lb : la
        next.load(Qt.resolvedUrl(`panels/${files[name]}.qml`), { arg: h.arg ?? k.split(":")[1], ctl: ctl, hit: h })
        key = k
        const prev = cur
        const fresh = !open || closing
        endT.stop()
        if (fresh) {
            prev.clear()
            closing = false
            shrink.stop()
            grab(h); p = 0
            recoil.stop(); rt = 0
            it = h; isl = islandOf(h); cur = next
            open = true
            grow.start()
            next.fadeIn(-1, card.itemsGap)
        } else {
            it = h; isl = islandOf(h); cur = next
            prev.fadeOut()
            next.fadeIn(80, 0)
        }
        ctl.hot = h
    }
    function detach() {
        if (!open) return
        grow.stop()
        if (it) grab(it)
        closing = true
        open = false
        cur.fadeOut()
        shrink.start()
        endT.restart()
    }
    Timer {
        id: endT
        interval: 270 * Look.speed
        onTriggered: {
            if (!card.closing) return
            card.closing = false
            la.clear(); lb.clear()
            card.it = null; card.isl = null; card.key = ""
            card.ctl.hot = null
        }
    }

    // one of the two panes the content cross-fades between. Coming in, its rows arrive one after
    // another (shaders/reveal.frag): fresh, once the card is itemsAt open, a row every itemsGap
    // s; swapping panels on an open card, all together. The effect layer exists only while that
    // runs (rule 17).
    component Pane: Loader {
        id: pane
        x: card.padX
        y: card.padT
        property real reveal: 1          // seconds into the arrival
        property real span: 0            // how long it takes
        property real gap: 0
        property bool arming: false      // waiting for the card to open far enough
        property vector4d cutA: Qt.vector4d(2, 2, 2, 2)
        property vector4d cutB: Qt.vector4d(2, 2, 2, 2)
        property real rows: 1
        opacity: 0
        visible: opacity > 0
        asynchronous: false
        layer.enabled: reveal < span && opacity > 0
        layer.effect: ShaderEffect {
            property real time: pane.reveal
            property real gap: pane.gap
            property real fade: card.itemsFade
            property real rows: pane.rows
            property real blur: 0
            property real lift: 6
            property vector4d cutA: pane.cutA
            property vector4d cutB: pane.cutB
            property vector2d res: Qt.vector2d(pane.width, pane.height)
            fragmentShader: Qt.resolvedUrl("../shaders/reveal.frag.qsb?v=1e8745a6")
        }
        // the panel's rows: its column's visible children (Panel.qml), cut halfway through the gaps
        function measure() {
            const col = item?.children?.[0]
            const rs = Array.from(col?.children ?? []).filter(c => c.visible && c.height > 0)
            const c = rs.slice(1, 9).map(r => Math.max(0, r.y - (col.spacing ?? 0) / 2) / Math.max(1, height))
            while (c.length < 8) c.push(2)
            cutA = Qt.vector4d(c[0], c[1], c[2], c[3])
            cutB = Qt.vector4d(c[4], c[5], c[6], c[7])
            rows = Math.max(1, Math.min(9, rs.length))
        }
        function load(url, props) { fade.stop(); arming = false; opacity = 0; reveal = 0; span = 1; setSource(url, props) }
        function clear() { fade.stop(); arming = false; opacity = 0; source = "" }
        // delay: ms before the first row; < 0 waits for the card to be itemsAt open. gap: s between rows
        function fadeIn(delay, gapS) {
            fade.stop()
            gap = gapS
            if (delay < 0 && card.p < card.itemsAt) { opacity = 1; arming = true; return }
            start(Math.max(0, delay))
        }
        function start(delay) {
            arming = false
            measure()
            span = (rows - 1) * gap + card.itemsFade
            wait.duration = delay * Look.speed
            to.to = 1; to.duration = 1
            sweep.from = 0; sweep.to = span; sweep.duration = span * 1000 * Look.speed
            fade.start()
        }
        function fadeOut() {
            fade.stop()
            arming = false
            wait.duration = 0
            to.to = 0; to.duration = card.itemsOut * 1000 * Look.speed
            sweep.from = reveal; sweep.to = reveal; sweep.duration = 0
            fade.start()
        }
        Connections {
            target: card
            enabled: pane.arming
            function onPChanged() { if (card.p >= card.itemsAt) pane.start(0) }
        }
        SequentialAnimation {
            id: fade
            PauseAnimation { id: wait }
            ParallelAnimation {
                NumberAnimation { id: to; target: pane; property: "opacity"; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curves.effects }
                NumberAnimation { id: sweep; target: pane; property: "reveal"; easing.type: Easing.Linear }
            }
            ScriptAction { script: if (pane.opacity === 0 && pane !== card.cur) pane.source = "" }
        }
    }
}
