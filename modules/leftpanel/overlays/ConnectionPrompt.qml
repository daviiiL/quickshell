pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    required property var connection
    property string errorText: ""
    readonly property bool failed: connection.stage === "error"

    signal retry()

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 64
        spacing: 12

        PanelHint {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            text: (root.failed && root.errorText) || root.connection.prompt || ""
        }

        PanelLabelButton {
            intent: "retry"
            onTriggered: root.retry()
            Layout.alignment: Qt.AlignHCenter
            visible: root.failed
        }
    }
}
