import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import qs
import qs.islands

// The tray as a drawer: the bar keeps one glyph and a count, and this lists the apps running in
// the background. Click a row to open its menu inline under it (submenus in place, with a way
// back); an app with no menu is brought up instead. Middle-click does the app's second action.
// The pin on each row keeps that app in the bar beside the drawer (Settings.trayPinned); pinned
// ones are listed too, so they can be unpinned. An app asking for attention says so in amber.
Panel {
    id: p
    implicitWidth: 290
    spacing: 2
    // Wi-Fi and Bluetooth have their own items and panels
    readonly property var items: SystemTray.items.values.filter(i => i.status !== Status.Passive && i.id !== "nm-applet" && i.id !== "blueman")
    property var openItem: null
    property var stack: []            // submenus opened in the open item, innermost last
    readonly property var handle: stack.length ? stack[stack.length - 1] : openItem?.menu ?? null
    QsMenuOpener { id: opener; menu: p.handle }
    function toggle(it) { stack = []; openItem = openItem === it ? null : it }
    function pin(id) {
        const l = Settings.trayPinned
        Settings.trayPinned = l.includes(id) ? l.filter(x => x !== id) : l.concat([id])
    }

    Head { text: "Running in the background"; note: p.items.length }
    Repeater {
        model: p.items
        Column {
            id: row
            required property var modelData
            readonly property bool open: p.openItem === modelData
            readonly property bool asks: modelData.status === Status.NeedsAttention
            readonly property bool pinned: Settings.trayPinned.includes(modelData.id)
            width: p.width
            Item {
                width: parent.width
                height: 30
                Choice {
                    anchors.fill: parent
                    title: row.modelData.tooltipTitle || row.modelData.title || row.modelData.id
                    selected: row.open
                    note: row.asks ? "needs you" : ""
                    noteColor: Look.urgent
                    onClicked: b => {
                        if (b === Qt.MiddleButton) row.modelData.secondaryActivate()
                        else if (row.modelData.hasMenu) p.toggle(row.modelData)
                        else { row.modelData.activate(); p.ctl.hide() }
                    }
                    TrayIcon { anchors.horizontalCenter: parent.horizontalCenter; item: row.modelData; width: 16; height: 16 }
                }
                // keep it in the bar: shown lit when pinned, otherwise on hover
                G {
                    id: pinG
                    anchors { right: parent.right; rightMargin: row.asks ? 74 : 10; verticalCenter: parent.verticalCenter }
                    glyph: row.pinned ? 0xF0403 : 0xF0931
                    font.pixelSize: 13
                    color: row.pinned ? Look.accent : pinHov.hovered ? Look.text : Look.faint
                    opacity: row.pinned || rowHov.hovered ? 1 : 0
                    Behavior on opacity { Anim { type: "effects" } }
                    HoverHandler { id: pinHov; cursorShape: Qt.PointingHandCursor }
                    TapHandler { gesturePolicy: TapHandler.WithinBounds; onTapped: p.pin(row.modelData.id) }
                }
                HoverHandler { id: rowHov }
            }
            // its menu, inline
            Column {
                visible: row.open
                x: 30
                width: parent.width - 30
                topPadding: 2
                bottomPadding: 4
                Choice {
                    visible: p.stack.length > 0
                    icon: false
                    title: "‹  Back"
                    onClicked: p.stack = p.stack.slice(0, -1)
                }
                Repeater {
                    model: row.open ? opener.children : null
                    Item {
                        id: e
                        required property var modelData
                        width: parent.width
                        implicitHeight: modelData?.isSeparator ? 9 : 28
                        Rectangle {
                            visible: !!e.modelData?.isSeparator
                            anchors.verticalCenter: parent.verticalCenter
                            x: 8; width: parent.width - 16; height: 1
                            color: Look.line
                        }
                        Choice {
                            visible: !e.modelData?.isSeparator
                            width: parent.width
                            implicitHeight: 28
                            title: (e.modelData?.text ?? "").replace(/_(?=\S)/g, "")
                            opacity: e.modelData?.enabled ?? true ? 1 : 0.45
                            clickable: e.modelData?.enabled ?? true
                            note: e.modelData?.hasChildren ? "›" : ""
                            selected: e.modelData?.checkState === Qt.Checked
                            icon: typeof e.modelData?.icon === "string" && e.modelData.icon !== ""
                            onClicked: {
                                if (e.modelData.hasChildren) p.stack = p.stack.concat([e.modelData])
                                else { e.modelData.triggered(); p.ctl.hide() }
                            }
                            IconImage {
                                anchors.centerIn: parent
                                visible: typeof e.modelData?.icon === "string" && e.modelData.icon !== ""
                                source: typeof e.modelData?.icon === "string" ? e.modelData.icon : ""
                                implicitSize: 16
                            }
                        }
                    }
                }
            }
        }
    }
}
