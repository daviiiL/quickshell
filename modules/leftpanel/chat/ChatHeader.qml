pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    property var session: null
    property int count: 0
    property int shells: 0
    signal showAgents(bool keyboard)
    signal back()

    implicitHeight: column.implicitHeight + 23

    PanelLabelButton {
        id: parentChat
        objectName: "parentChat"
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        visible: !!root.session?.parentID
        intent: "parentChat"
        text: "← Main chat"
        targetKey: root.session?.parentID || ""
        layoutPreset: PanelTheme.Menu
        theme: PanelTheme.Primary
        onTriggered: root.back()
    }

    PanelLabelButton {
        id: agents
        objectName: "agentMenuButton"
        anchors.right: parent.right
        anchors.rightMargin: 13
        anchors.verticalCenter: parent.verticalCenter
        visible: !!root.session
        intent: "agents"
        text: "Activity · " + (root.count + root.shells || "none") + "  ▾"
        layoutPreset: PanelTheme.Composer
        onTriggered: root.showAgents(keyed)
    }

    Column {
        id: column
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 12
            leftMargin: parentChat.visible ? parentChat.width + 20 : 18
            rightMargin: agents.visible ? agents.width + 22 : 18
        }

        StyledText {
            width: parent.width
            role: "bodyStrong"
            textFormat: Text.PlainText
            text: root.session ? P.sessionLabel(root.session) : "No session"
            color: Colors.fgSurface
        }

        PanelHint {
            width: parent.width
            role: "caption"
            text: root.session ? P.shortDir(root.session.directory, Opencode.home) : "Press New to start one"
        }
    }
}
