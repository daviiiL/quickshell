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

    implicitHeight: column.implicitHeight + 23

    Column {
        id: column
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            topMargin: 12
            leftMargin: 18
            rightMargin: 18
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
