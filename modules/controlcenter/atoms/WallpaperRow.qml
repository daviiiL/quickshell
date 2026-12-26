pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.common
import qs.services
import qs.widgets

Rectangle {
    id: root

    signal activated()

    readonly property string homeDir: Quickshell.env("HOME")
    readonly property string path: Preferences.wallpaperPath.length > 0 ? Preferences.wallpaperPath : Preferences.defaultWallpaperPath
    readonly property string fileName: root.path.split("/").pop()
    readonly property string folder: {
        const dir = FileUtils.parentDirectory(root.path);
        if (dir === root.homeDir) return "~";
        if (dir.startsWith(root.homeDir + "/")) return "~" + dir.slice(root.homeDir.length);
        return dir;
    }

    readonly property bool hot: mouseArea.containsMouse
    property real hotK: root.hot ? 1 : 0
    Behavior on hotK { NumberAnimation { duration: Theme.anim.durations.xs * 0.6 } }

    Layout.fillWidth: true
    implicitHeight: Math.max(70, row.implicitHeight + 14)
    color: Qt.alpha(Colors.wellHot, root.hotK)

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 12

        Rectangle {
            Layout.preferredWidth: 86
            Layout.preferredHeight: 50
            Layout.alignment: Qt.AlignVCenter
            radius: 3
            color: Colors.raised
            border.color: Colors.hairHot
            border.width: 1
            clip: true

            Image {
                anchors.fill: parent
                anchors.margins: 1
                source: root.path.length > 0 ? FileUtils.toFileUrl(root.path) : ""
                asynchronous: true
                cache: true
                smooth: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 172
                sourceSize.height: 100
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Theme.anim.durations.xs } }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            Layout.alignment: Qt.AlignVCenter
            spacing: 1

            StyledText {
                Layout.fillWidth: true
                role: "bodyStrong"
                text: root.fileName
                elide: Text.ElideMiddle
            }

            StyledText {
                Layout.fillWidth: true
                role: "caption"
                text: root.folder
                elide: Text.ElideLeft
            }
        }

        GhostButton {
            text: "Change…"
            onClicked: root.activated()
        }
    }
}
