pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.common
import qs.widgets

Rectangle {
    id: root

    required property string label
    required property string icon
    property bool danger: false
    property bool confirm: false

    signal activated()

    property bool armed: false

    readonly property bool hot: mouseArea.containsMouse
    readonly property bool alert: root.armed || (root.danger && root.hot)
    property real hotK: root.hot ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    readonly property color ink: root.alert ? Colors.error : Qt.tint(Colors.inkDim, Qt.alpha(Colors.fgSurface, root.hotK))

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    implicitHeight: Math.max(68, col.implicitHeight + 20)
    radius: Theme.ui.radius.sm
    color: Qt.tint(Colors.well, Qt.alpha(Colors.wellHot, root.hotK))
    border.width: 1
    border.color: root.alert ? Qt.alpha(Colors.error, 0.5) : Qt.tint(Colors.line, Qt.alpha(Colors.hairHot, root.hotK))

    Timer {
        id: disarm
        interval: 3000
        onTriggered: root.armed = false
    }

    function trigger(): void {
        if (root.confirm && !root.armed) {
            root.armed = true;
            disarm.restart();
            return;
        }
        root.armed = false;
        disarm.stop();
        root.activated();
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        spacing: 7

        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            icon: root.armed ? "warning" : root.icon
            iconRole: "lg"
            fontColor: root.ink
        }

        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            role: "bodyStrong"
            text: root.armed ? "Confirm" : root.label
            color: root.ink
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.trigger()
    }
}
