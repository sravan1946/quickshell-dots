import QtQuick
import qs

// CPU over the last `samples` readings (2 s apart) as a filled trace, newest at the right, on a
// scale that grows to the peak (`floor`). The pill draws the last minute in small; the sys panel two minutes.
// Repaints once per sample.
Canvas {
    id: tr
    property int samples: 60
    property color col: Look.cpu
    property real lineWidth: 1.4
    property real fill: 0.4          // the area's alpha at the top
    property real round: 0           // clip to a rounded rect (the pill's track)
    // the top of the scale: the recent peak, never under `floor`, so idle load still has a
    // shape (the number beside it gives the absolute)
    property real floor: 100
    readonly property var data: SysMon.hist.slice(-samples)
    onDataChanged: requestPaint()
    onWidthChanged: requestPaint()
    onColChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        const h = data
        if (h.length < 2) return
        if (round > 0) { ctx.beginPath(); ctx.roundedRect(0, 0, width, height, round, round); ctx.clip() }
        const top = Math.max(floor, ...h.map(s => s[0]))
        const step = width / (samples - 1)
        const x = i => width - (h.length - 1 - i) * step
        const y = v => height - lineWidth / 2 - Math.min(top, v) / top * (height - lineWidth * 1.5)
        const line = () => { ctx.beginPath(); h.forEach((s, i) => i ? ctx.lineTo(x(i), y(s[0])) : ctx.moveTo(x(i), y(s[0]))) }
        line()
        ctx.lineTo(width, height); ctx.lineTo(x(0), height); ctx.closePath()
        const g = ctx.createLinearGradient(0, 0, 0, height)
        g.addColorStop(0, Qt.alpha(col, fill)); g.addColorStop(1, Qt.alpha(col, fill * 0.1))
        ctx.fillStyle = g; ctx.fill()
        line()
        ctx.strokeStyle = col; ctx.lineWidth = lineWidth; ctx.lineJoin = "round"; ctx.stroke()
    }
}
