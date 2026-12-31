pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelState.js" as State
import QtQuick.Layouts
import qs.common
import qs.services
import qs.modules.mainbar
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    property var session: null
    property var modelInfo: ({})
    property int agentCount: 0
    property int shellCount: 0
    readonly property int activity: agentCount + shellCount
    signal showAgents(bool keyboard)

    readonly property string connection: Opencode.connection
    readonly property bool showOnline: Opencode.online && !activity && !Opencode.canRetryHistory && !syncing
    readonly property string sessionStatus: session ? session.status : ""
    readonly property bool waiting: !!session && !!(session.permission || session.form)
    readonly property var context: P.contextSummary(session ? session.usage : null)
    readonly property int pendingHistoryKey: visible && !!Window.window && Window.window.visible
        && Opencode.loadingHistory && session && !waiting && sessionStatus !== "error"
        ? session.key : 0
    property bool syncing: false

    onPendingHistoryKeyChanged: {
        syncing = false;
        if (pendingHistoryKey)
            historyDelay.restart();
        else
            historyDelay.stop();
    }

    Timer {
        id: historyDelay
        interval: 200
        onTriggered: root.syncing = true
    }

    readonly property string label: State.statusLabel(connection, Opencode.canRetryHistory, waiting, syncing, sessionStatus)
    property var modelRef: P.parseModelRef(session?.model)
    readonly property string modelLabel: State.modelLabel(modelInfo, modelRef, true)

    readonly property color meterColor: context.level === "hot" ? PanelTheme.alert : context.level === "warn" ? PanelTheme.warning : Colors.inkDim

    readonly property int rowHeight: Math.max(28, Theme.font.roles.caption.lineHeight + 10)
    implicitHeight: rowHeight + (sendCheck.visible ? rowHeight : 0)

    RowLayout {
        id: sendCheck
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.rowHeight
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        visible: Opencode.canCheckSend && root.session?.key === Opencode.activeSession?.key

        PanelLabelButton {
            objectName: "checkSendBlock"
            intent: "checkSendBlock"
            text: "Check conversation"
            visible: !Opencode.canClearSend
            layoutPreset: PanelTheme.Pager
            theme: PanelTheme.Primary
            onTriggered: Opencode.checkSendBlock()
        }

        StyledText {
            Layout.fillWidth: true
            role: "caption"
            color: PanelTheme.warning
            text: Opencode.canClearSend ? "Resending may create a duplicate." : "Send unconfirmed"
            elide: Text.ElideRight
        }

        PanelLabelButton {
            objectName: "clearSendBlock"
            intent: "clearSendBlock"
            text: "Clear send block"
            visible: Opencode.canClearSend
            layoutPreset: PanelTheme.Pager
            theme: PanelTheme.Primary
            onTriggered: Opencode.clearSendBlock()
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.topMargin: sendCheck.visible ? root.rowHeight : 0
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.bottomMargin: 4
        spacing: 8

        PanelLabelButton {
            objectName: "agentCount"
            visible: root.activity > 0 && !Opencode.canRetryHistory
            intent: "agents"
            layoutPreset: PanelTheme.Pager
            theme: PanelTheme.Primary
            text: P.activityLabel(root.agentCount,root.shellCount,"subagent"," · ")
            onTriggered: root.showAgents(keyed)
        }

        LiveDot {
            objectName: "onlineDot"
            visible: root.showOnline
        }

        Row {
            id: historyDots
            objectName: "historyDots"
            Layout.alignment: Qt.AlignVCenter
            visible: root.syncing
            spacing: 3
            property real phase: 0

            NumberAnimation on phase {
                running: historyDots.visible
                loops: Animation.Infinite
                from: 0
                to: 2 * Math.PI
                duration: 1200
            }

            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: 4
                    height: 4
                    radius: 2
                    color: Colors.primary
                    opacity: 0.65 + 0.35 * Math.cos(historyDots.phase - index * 2 * Math.PI / 3)
                }
            }
        }

        StyledText {
            role: "caption"
            visible: !root.activity || Opencode.canRetryHistory || root.syncing || !Opencode.online
            caps: !root.showOnline
            textFormat: Text.PlainText
            text: root.showOnline ? "Connected with OC agent" : root.label
            color: Colors.inkDim
            PanelButton {
                anchors.fill: parent
                intent: "retryHistory"
                visible: Opencode.canRetryHistory
                layoutPreset: PanelTheme.Inline
                onTriggered: Opencode.retryHistory()
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            role: "caption"
            horizontalAlignment: Text.AlignRight
            textFormat: Text.PlainText
            text: root.modelLabel
            color: Colors.inkDimmer
        }

        Row {
            Layout.alignment: Qt.AlignVCenter
            visible: !!root.session
            spacing: 2

            Repeater {
                model: P.METER_SEGMENTS

                Rectangle {
                    required property int index
                    width: 6
                    height: 10
                    radius: 1
                    color: index < root.context.segments ? root.meterColor : Colors.line
                }
            }
        }

        StyledText {
            visible: !!root.session
            role: "caption"
            textFormat: Text.PlainText
            text: root.context.used > 0 && root.context.limit > 0 ? Math.round(root.context.fraction * 100) + "%" : "—"
            color: Colors.inkDim
        }
    }
}
