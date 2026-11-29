import QtQuick
import qs.islands

// A launch, for a moment: the launcher's card turns into this one line as it closes, the way a
// copy drops out of the clock (Clip.qml).
Panel {
    implicitWidth: 240
    Row {
        width: parent.width
        spacing: 10
        AppIcon { id: icon; appId: LaunchState.last?.id ?? ""; size: 18 }
        T { id: what; text: "Launching"; anchors.verticalCenter: parent.verticalCenter }
        T {
            width: parent.width - icon.width - what.width - 2 * parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            text: LaunchState.last?.name ?? ""
            elide: Text.ElideRight
            color: Look.dim
        }
    }
}
