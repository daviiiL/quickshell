import QtQuick
import "../controls"

Rectangle {
    id: root
    objectName: "streamCursor"
    width: 3
    color: PanelTheme.primary

    SequentialAnimation on opacity {
        running: root.visible
        loops: Animation.Infinite
        NumberAnimation { to: 0; duration: 500 }
        NumberAnimation { to: 1; duration: 500 }
    }
}
