pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelState.js" as State
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    property var session: null
    property var modelInfo: ({})

    readonly property string connection: Opencode.connection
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

    implicitHeight: Math.max(40, Theme.font.roles.caption.lineHeight + 18)

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }
    Rectangle {
        anchors.bottom: parent.bottom
        width: parent.width
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        spacing: 10

        StatusIndicator {
            Layout.alignment: Qt.AlignVCenter
            visible: !root.syncing
            implicitWidth: 7
            implicitHeight: 7
            tone: State.status(root.connection, root.waiting, root.sessionStatus, P.isBusy(root.sessionStatus))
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
            caps: true
            textFormat: Text.PlainText
            text: root.label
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
