pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common

Rectangle {
    id: root

    Layout.fillWidth: true

    color: Colors.well
    radius: Theme.ui.radius.sm
    border.color: Colors.line
    border.width: 1
    clip: true

    implicitHeight: column.implicitHeight + 2

    default property alias content: column.data

    ColumnLayout {
        id: column
        x: 1
        y: 1
        width: root.width - 2
        spacing: 0
    }
}
