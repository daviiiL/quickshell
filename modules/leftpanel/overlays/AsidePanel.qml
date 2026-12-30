pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../controls"
import "../rendering"
import qs.common
import qs.services
import qs.widgets

Rectangle {
    id: root
    objectName: "btwPanel"
    readonly property var items: Opencode.asides
    readonly property var item: items[items.length - 1] ?? null
    readonly property string target: String(item?.serial ?? "")
    signal dismissed()

    function close(): void {
        Opencode.closeAside(item);
        dismissed();
    }

    color: Colors.raised
    radius: Theme.ui.radius.md
    border.color: Colors.hair
    clip: true
    onItemChanged: scroll.contentY = 0

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    StyledText {
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.right: buttons.left
        anchors.verticalCenter: buttons.verticalCenter
        text: "BTW · " + (root.item?.question || "")
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        role: "label"
    }

    Row {
        id: buttons
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: 8
        spacing: 6

        PanelLabelButton {
            objectName: "btwCopy"
            intent: "copy"
            text: "Copy"
            visible: !!root.item?.answer
            targetKey: root.target
            onTriggered: Opencode.copyText(root.item.answer)
        }

        PanelLabelButton {
            objectName: "btwRetry"
            intent: "retry"
            visible: !!root.item?.error
            targetKey: root.target
            onTriggered: Opencode.askAside(root.item.question, root.item)
        }

        PanelLabelButton {
            objectName: "btwClose"
            intent: "close"
            text: root.item?.pending ? "Dismiss" : "Close"
            targetKey: root.target
            onTriggered: root.close()
        }
    }

    Flickable {
        id: scroll
        objectName: "btwScroll"
        anchors.top: buttons.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 12
        clip: true
        contentHeight: answer.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: StyledScrollBar {}

        Column {
            id: answer
            readonly property string mid: root.target
            width: scroll.width - 10
            spacing: PanelTheme.reading.gap

            StyledText {
                width: answer.width
                visible: !!text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                text: root.item?.pending ? "Asking… Dismissing this panel leaves the request running. Usage still applies."
                    : root.item?.error || ""
            }

            MessageBubble {
                objectName: "btwAnswer"
                width: answer.width
                role: "assistant"
                text: root.item?.answer || ""
                visible: !!text
            }
        }
    }
}
