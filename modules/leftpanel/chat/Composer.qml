pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelState.js" as State
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Rectangle {
    id: root

    property var session: null
    property Item card: null
    property real fieldLimit: 120
    readonly property Item input: field.textArea
    readonly property int sessionKey: session ? session.key : 0
    property int draftKey: 0
    property var drafts: ({})

    Component.onCompleted: {
        field.textArea.KeyNavigation.priority = KeyNavigation.BeforeItem;
        field.textArea.KeyNavigation.tab = Qt.binding(() => root.card);
        root.switchDraft();
    }
    onSessionKeyChanged: switchDraft()

    function switchDraft(): void {
        if (!field || sessionKey === draftKey)
            return;
        if (draftKey)
            drafts[draftKey] = field.text;
        draftKey = sessionKey;
        field.text = drafts[draftKey] || "";
        field.textArea.cursorPosition = field.textArea.length;
        delete drafts[draftKey];
    }

    readonly property bool canSend: Opencode.connection === "online" && !!session
    readonly property string action: State.composer(P.isBusy(session?.status), Opencode.waitingCount, field.text)

    signal sent()

    implicitHeight: content.implicitHeight + 26 + Theme.ui.mainBarHairWidth + (queue.visible ? queue.implicitHeight + 6 : 0)
    color: Colors.raisedSide

    function focusField(): void {
        field.textArea.forceActiveFocus();
    }

    function type(text: string): void {
        if (!root.canSend)
            return;
        field.textArea.insert(field.textArea.cursorPosition, text);
        root.focusField();
    }

    function insertEdit(text: string): void {
        root.switchDraft();
        const insert = P.editInsertion(field.text, text);
        field.textArea.insert(0, insert.text);
        field.textArea.cursorPosition = insert.cursor;
        root.focusField();
    }

    function submit(): void {
        if (!root.canSend)
            return;
        const txt = field.text.trim();
        if (txt.length === 0)
            return;
        if (Opencode.send(txt) === false)
            return;
        field.text = "";
        root.sent();
    }

    Rectangle {
        anchors.top: parent.top
        width: parent.width
        height: Theme.ui.mainBarHairWidth
        color: Colors.hair
    }

    StyledText {
        id: queue
        objectName: "queueLabel"
        anchors.left: content.left
        anchors.bottom: content.top
        anchors.bottomMargin: 6
        role: "caption"
        color: PanelTheme.primary
        textFormat: Text.PlainText
        visible: text !== ""
        text: State.queueLabel(Opencode.waitingCount, Opencode.queuedCount)
    }

    RowLayout {
        id: content
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 13
        anchors.rightMargin: 13
        anchors.bottomMargin: 13
        spacing: 10

        StyledTextArea {
            id: field
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignBottom
            enabled: root.canSend
            submitOnAutoRepeat: false
            maxHeight: root.fieldLimit
            placeholderText: "Message…"
            onSubmitted: root.submit()
        }

        PanelIconButton {
            intent: root.action
            layoutPreset: PanelTheme.Composer
            targetKey: String(root.sessionKey)
            enabled: root.canSend
            Layout.alignment: Qt.AlignBottom
            onTriggered: action => action === "stop" ? Opencode.stop() : root.submit()
        }
    }
}
