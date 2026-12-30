pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import QtQuick.Controls
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

PanelSurface {
    id: root

    property var session: null
    property real maxHeight: 100000
    property Item returnTo: null
    property bool blocked: false

    PanelReveal { target: root }

    readonly property Item firstStop: body
    readonly property var permission: session ? session.permission : null
    readonly property int queued: session ? P.asksOf(session).length : 0
    readonly property var form: session && !permission ? session.form : null
    readonly property var revert: session && !permission && !form ? session.revert ?? null : null
    readonly property bool wanted: !!(permission || form || revert)
    readonly property string requestID: permission ? permission.id : ""
    readonly property string cardKey: permission ? JSON.stringify(["p", session.key, permission.sessionID, permission.id, permission.key])
        : form ? JSON.stringify(["f", session.key, form.sessionID, form.id])
        : revert ? JSON.stringify(["r", session.key, revert.messageID]) : ""
    readonly property string asker: permission && session ? P.askerLabel(permission, session.sessionID, Opencode.askers) : ""
    readonly property string sent: requestID ? Opencode.answered[requestID] ?? "" : ""

    property var view: P.permissionView(null, 0, 0)
    readonly property bool shown: wanted && visible && Opencode.panelVisible && !!Window.window && Window.window.visible
    property string armedFor: ""
    property real readyAt: 0
    readonly property bool armed: shown && !blocked && cardKey !== "" && armedFor === cardKey
    property bool seenEnd: false
    readonly property bool readable: body.height > 0 && body.height >= Math.min(body.contentHeight, minimumBodyHeight)
    readonly property var can: P.cardButtons({ armed: armed, waiting: sent !== "", seenEnd: readable && seenEnd, always: view.always, tooLarge: view.tooLarge })
    readonly property string hint: !permission ? "" : sent ? "Answer sent: " + sent
        : view.tooLarge ? "Too large to review: reject or answer in the terminal"
        : seenEnd || body.contentHeight <= body.height ? "" : view.always ? "Scroll to the end for Once and Always" : "Scroll to the end to enable Once"

    readonly property real gutter: Math.max(Math.ceil(markSize.advanceWidth), Theme.font.icons.sm)
    readonly property real stepSize: Theme.font.roles.caption.lineHeight
    readonly property real minimumBodyHeight: 3 * stepSize + 2 * rows.spacing
    readonly property bool questionnaire: !!form && questions.supported
    readonly property real fixedHeight: 26 + head.height + (questionnaire ? 4 : 8) + 10 + foot.height
    readonly property real bodyLimit: Math.max(0, Math.min(320, maxHeight - fixedHeight))
    radius: 12
    color: Colors.raised
    border.width: 1
    border.color: questionnaire && body.activeFocus ? Colors.lineOn : Colors.line

    function refresh(): void {
        armedFor = "";
        view = P.permissionView(shown ? permission : null, P.REVIEW_CHARS, P.REVIEW_LINES);
        body.cancelFlick();
        body.contentY = 0;
        if (focusInside) {
            if (shown && cardKey)
                body.forceActiveFocus();
            else if (returnTo)
                returnTo.forceActiveFocus();
        }
        rearm();
    }

    property bool focusInside: false

    function noteFocus(): void {
        const item = Window.window?.activeFocusItem ?? null;
        for (let at = item; at; at = at.parent) {
            if (at === root) {
                focusInside = true;
                return;
            }
        }
        for (let at = root.parent; at; at = at.parent) {
            if (at === item) return;
        }
        if (item) focusInside = false;
    }

    Connections {
        target: root.Window.window
        function onActiveFocusItemChanged(): void { root.noteFocus(); }
    }

    function rearm(): void {
        armTimer.stop();
        armedFor = "";
        seenEnd = false;
        if (shown && !blocked) {
            readyAt = Date.now() + P.ARM_MS;
            armTimer.interval = P.ARM_MS;
            armTimer.start();
        }
    }

    function noteEnd(): void {
        if (armed && shown && !seenEnd && readable && body.contentHeight - body.contentY - body.height < 2)
            seenEnd = true;
    }

    function recheckEnd(): void {
        seenEnd = false;
        noteEnd();
    }

    function reply(decision: string): void {
        if (root.requestID && root.can[decision] && root.armedFor === root.cardKey)
            Opencode.replyPermission(root.requestID, decision);
    }

    function step(from: Item, delta: int): void {
        const stops = [body].concat(questions.stops(),[once, always, reject, back, next, submit, other]).filter(item => item.visible);
        const reason = delta > 0 ? Qt.TabFocusReason : Qt.BacktabFocusReason;
        if (from.focusedIndex && from.go(from.focusedIndex() + delta, reason)) return;
        const at = stops.indexOf(from) + delta;
        const to = at >= 0 && at < stops.length ? stops[at] : root.returnTo;
        if (to?.go)
            to.go(delta > 0 ? 0 : to.count - 1, reason);
        else if (to)
            (to.input ?? to).forceActiveFocus(reason);
    }

    function scroll(by: real): void {
        body.contentY = Math.max(0, Math.min(Math.max(0, body.contentHeight - body.height), body.contentY + by));
    }

    function show(item: Item): void {
        let y = item.mapToItem(body,0,0).y, height = item.height;
        if (height > body.height && item.input) {
            const caret = item.input.cursorRectangle;
            y = item.input.mapToItem(body,0,caret.y).y;
            height = caret.height;
        }
        if (height > body.height || y < 0) root.scroll(y);
        else if (y + height > body.height) root.scroll(y + height - body.height);
    }

    function follow(): void {
        recheckEnd();
        if (questions.editor) show(questions.editor);
    }

    onCardKeyChanged: {
        questions.page = 0;
        questions.values = Object.create(null);
        refresh();
    }
    onShownChanged: refresh()
    onBlockedChanged: rearm()
    onReadableChanged: recheckEnd()
    Component.onCompleted: refresh()

    Connections {
        target: Opencode
        function onReplyFailed(requestID: string): void {
            if (requestID === root.requestID)
                root.rearm();
        }
    }

    Timer {
        id: armTimer
        interval: P.ARM_MS
        onTriggered: {
            if (!root.shown || root.blocked)
                return;
            const left = root.readyAt - Date.now();
            if (left > 0) {
                armTimer.interval = left;
                armTimer.restart();
                return;
            }
            root.armedFor = root.cardKey;
            root.noteEnd();
        }
    }

    TextMetrics {
        id: markSize
        font: Theme.font.code
        text: String(Math.max(1, Math.min(root.view.count, P.REVIEW_LINES)))
    }

    component CardButton: PanelButton {
        id: button
        readonly property bool primaryAction: ["once","submit","next"].includes(intent)
        readonly property bool ghost: intent === "cancel"
        implicitWidth: label.implicitWidth + 26
        height: 28
        radius: 8
        color: !available ? Colors.well : primaryAction ? Colors.primary : hovered || down ? Colors.well : "transparent"
        border.width: 1
        border.color: !available ? Colors.line : ghost || primaryAction ? "transparent" : Colors.lineOn
        StyledText {
            id: label
            anchors.centerIn: parent
            role: "bodyStrong"
            textFormat: Text.PlainText
            text: button.text
            color: !button.available ? Colors.inkDimmer : button.primaryAction ? Colors.fgPrimary
                : button.ghost && !button.hovered ? Colors.inkDim : Colors.fgSurface
        }
        Rectangle {
            visible: button.activeFocus
            anchors.fill: parent
            anchors.margins: -4
            radius: 12
            color: "transparent"
            border.width: 2
            border.color: Colors.primary
        }
        readonly property string decision: ["once", "always", "reject"].includes(intent) ? intent : ""
        visible: !!root.permission
        usable: !!root.can[intent]
        targetKey: root.cardKey
        Keys.onTabPressed: root.step(button, 1)
        Keys.onBacktabPressed: root.step(button, -1)
        Keys.onLeftPressed: event => {
            event.accepted = questions.paged;
            if (event.accepted) questions.move(-1);
        }
        Keys.onRightPressed: event => {
            event.accepted = questions.paged;
            if (event.accepted) questions.move(1);
        }
        onRejected: {
            if (root.sent && decision && root.sent !== intent)
                Opencode.toast("Already answered “" + root.sent + "”. Your “" + intent + "” was not sent.");
            else if (intent === "submit" && questions.saveFailed)
                Opencode.toast("The screenshot was not saved. Paste it again or change that answer.");
        }
        onTriggered: action => {
            if (decision) root.reply(action);
            else if (action === "stop" && root.form && root.armed) Opencode.stop();
            else if (root.form && root.armed && action === "cancel") Opencode.answerForm(root.form, null);
            else if (root.form && root.armed && action === "submit" && questions.answer)
                Opencode.answerForm(root.form, questions.answer, questions.sentPaths());
            else if (action === "clear" && root.revert && root.session) Opencode.clearRevert(root.session.sessionID);
        }

    }

    Component {
        id: reviewRow

        Item {
            id: line

            required property var modelData

            width: parent ? parent.width : 0
            height: Math.max(lineText.implicitHeight, Theme.font.roles.caption.lineHeight)

            StyledText {
                visible: !line.modelData.cont
                width: root.gutter
                role: "caption"
                font.family: Theme.font.family.mono
                horizontalAlignment: Text.AlignRight
                textFormat: Text.PlainText
                text: line.modelData.mark
                color: Colors.inkDimmer
                elide: Text.ElideNone
                tooltipWhenTruncated: false
            }

            MaterialSymbol {
                visible: line.modelData.cont
                x: root.gutter - width
                height: Theme.font.roles.caption.lineHeight
                verticalAlignment: Text.AlignVCenter
                icon: "subdirectory_arrow_right"
                iconRole: "sm"
                fontColor: Colors.inkDimmer
            }

            StyledText {
                id: lineText
                x: root.gutter + 8
                width: line.width - x
                role: "caption"
                font.family: Theme.font.family.mono
                textFormat: Text.PlainText
                text: line.modelData.text
                color: line.parent === messageRows ? Colors.inkDim : Colors.fgSurface
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                elide: Text.ElideNone
                maximumLineCount: 100000
                tooltipWhenTruncated: false
            }
        }
    }

    implicitHeight: Math.min(maxHeight, fixedHeight + body.height)
    clip: true

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onWheel: wheel => wheel.accepted = true
    }

    Item {
        id: head
        x: 17
        y: 13
        width: parent.width - 34
        height: Theme.font.roles.label.lineHeight

        StyledText {
            anchors.left: parent.left
            anchors.right: count.left
            anchors.rightMargin: 12
            role: "label"
            caps: true
            textFormat: Text.PlainText
            text: root.permission ? "Permission needed" : root.form ? (questions.review ? "Review" : "Question") : "Revert staged"
            color: PanelTheme.warning
            tooltipWhenTruncated: false
        }

        StyledText {
            id: count
            anchors.right: parent.right
            visible: text !== ""
            role: "caption"
            textFormat: Text.PlainText
            text: questions.paged ? questions.review ? "Review" : (questions.page + 1) + " of " + questions.pages.length
                : root.queued > 1 ? "1 of " + root.queued : ""
            color: Colors.inkDimmer
            tooltipWhenTruncated: false
        }
    }

    Flickable {
        id: body
        x: root.questionnaire ? 1 : 17
        y: head.y + head.height + (root.questionnaire ? 4 : 8)
        width: parent.width - 2 * x
        height: Math.min(rows.height, root.bodyLimit)
        contentWidth: width
        contentHeight: rows.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick

        onContentYChanged: root.noteEnd()
        onHeightChanged: root.follow()
        onContentHeightChanged: root.follow()
        onWidthChanged: root.recheckEnd()

        Keys.onPressed: event => {
            if (root.questionnaire && questions.scrollKey(event.key)) {
                event.accepted = true;
                return;
            }
            const page = Math.max(root.stepSize, body.height - root.stepSize);
            if (questions.paged && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
                questions.move(event.key === Qt.Key_Left ? -1 : 1);
                event.accepted = true;
                return;
            }
            if (root.form && questions.supported && [Qt.Key_Tab,Qt.Key_Backtab,Qt.Key_Up,Qt.Key_Down].includes(event.key)) {
                const focused = questions.stops().find(item => item.activeFocus || item.focusedIndex?.() >= 0) || body;
                root.step(focused, event.key === Qt.Key_Tab || event.key === Qt.Key_Down ? 1 : -1);
                event.accepted = true;
                return;
            }
            if (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)
                root.step(body, event.key === Qt.Key_Tab ? 1 : -1);
            else if (event.key === Qt.Key_Down)
                root.scroll(root.stepSize);
            else if (event.key === Qt.Key_Up)
                root.scroll(-root.stepSize);
            else if (event.key === Qt.Key_PageDown || event.key === Qt.Key_Space)
                root.scroll(page);
            else if (event.key === Qt.Key_PageUp)
                root.scroll(-page);
            else if (event.key === Qt.Key_End)
                root.scroll(body.contentHeight);
            else if (event.key === Qt.Key_Home)
                root.scroll(-body.contentHeight);
            else
                return;
            event.accepted = true;
        }

        ScrollBar.vertical: ScrollBar {
            visible: size < 1
            minimumSize: 0.08
            width: 8
            padding: 2
            background: null
            contentItem: Rectangle {
                radius: 2
                color: Colors.inkDim
            }
        }

        Column {
            id: rows
            width: body.width - (root.questionnaire ? 0 : 8)
            spacing: 4

            StyledText {
                visible: !!root.permission
                width: parent.width
                role: "caption"
                textFormat: Text.PlainText
                text: root.asker
                color: Colors.inkDim
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                elide: Text.ElideNone
                maximumLineCount: 100000
                tooltipWhenTruncated: false
            }

            StyledText {
                visible: !!root.permission && text !== ""
                width: parent.width
                role: "body"
                textFormat: Text.PlainText
                text: root.view.action
                color: Colors.fgSurface
                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                elide: Text.ElideNone
                maximumLineCount: 100000
                tooltipWhenTruncated: false
            }

            Column {
                visible: root.view.resources.length > 0
                width: parent.width

                Repeater {
                    model: root.view.resources
                    delegate: reviewRow
                }
            }

            Column {
                id: messageRows
                visible: root.view.message.length > 0
                width: parent.width

                Repeater {
                    model: root.view.message
                    delegate: reviewRow
                }
            }

            StyledText {
                visible: root.view.always
                width: parent.width
                role: "caption"
                text: "Always also allows these without asking, in every session of this project:"
                color: Colors.inkDim
                wrapMode: Text.WordWrap
                maximumLineCount: 100000
                elide: Text.ElideNone
                tooltipWhenTruncated: false
            }

            Column {
                visible: root.view.always
                width: parent.width

                Repeater {
                    model: root.view.always ? root.view.save : []
                    delegate: reviewRow
                }
            }

            StyledText {
                visible: root.view.tooLarge
                width: parent.width
                role: "caption"
                textFormat: Text.PlainText
                text: root.view.hidden ? "… " + root.view.hidden + " more characters not shown" : "… more empty rows not shown"
                color: PanelTheme.warning
                wrapMode: Text.WordWrap
                maximumLineCount: 100000
                elide: Text.ElideNone
                tooltipWhenTruncated: false
            }

            QuestionFields {
                id: questions
                heightLimit: root.bodyLimit
                onMoved: {
                    body.contentY = 0;
                    const items = review ? [] : stops().filter(item => !item.go);
                    const to = items.find(item => item.selected) || items[0] || body;
                    (to.input ?? to).forceActiveFocus();
                }
                onReveal: item => root.show(item)
                onLeave: (from, delta) => root.step(from, delta)
                onAccepted: {
                    if (paged && !review) move(1);
                    else if (submit.visible && submit.available) submit.clicked();
                    else if (submit.visible) submit.rejected();
                }
                width: parent.width
                form: root.form
                visible: !!root.form
                enabled: !root.blocked && !Opencode.sendingForms[root.form?.id]
            }

            StyledText {
                visible: !!((root.form && !questions.supported) || root.revert)
                width: parent.width
                role: "body"
                textFormat: Text.PlainText
                text: root.form ? "This question requires the OpenCode TUI."
                    : root.revert?.reviewFiles ? P.sendBlock(root.session, false)
                    : "An unfinished edit left a revert staged on the server. Sending is blocked, because the next message would delete the messages after it. Clear it to keep the conversation as it is."
                color: Colors.fgSurface
                wrapMode: Text.WordWrap
                maximumLineCount: 100000
                elide: Text.ElideNone
                tooltipWhenTruncated: false
            }
        }
    }

    Rectangle {
        anchors.fill: body
        anchors.margins: -3
        visible: body.activeFocus && !root.questionnaire
        radius: Theme.ui.radius.sm
        color: "transparent"
        border.width: Theme.ui.mainBarHairWidth
        border.color: Colors.lineOn
    }

    PanelFileDrop {
        objectName: "formDrop"
        anchors.fill: body
        enabled: !!root.form && questions.enabled && !!questions.holder && !questions.reading
        onFiles: urls => questions.attach(urls)
    }

    Column {
        id: foot
        x: 17
        y: body.y + body.height + 10
        width: parent.width - 34
        spacing: 6

        StyledText {
            visible: !!root.permission
            width: parent.width
            role: "caption"
            textFormat: Text.PlainText
            text: root.hint
            color: Colors.inkDim
            elide: Text.ElideRight
        }

        Flow {
            width: parent.width
            spacing: 6

            CardButton {
                id: once
                intent: "once"
            }

            CardButton {
                id: always
                intent: "always"
                visible: !!root.permission && root.view.always
            }

            CardButton {
                id: reject
                intent: "reject"
            }

            CardButton {
                id: back
                objectName: "backForm"
                intent: "back"
                text: "Back"
                visible: !!root.form && questions.paged && questions.page > 0
                usable: visible && questions.enabled
                onTriggered: questions.move(-1)
            }

            Item {
                visible: !!root.form
                width: {
                    const gap = parent.spacing;
                    const last = next.visible ? next : submit.visible ? submit : null;
                    return Math.max(0,parent.width - (back.visible ? back.width + gap : 0)
                        - other.width - gap - (last ? last.width + gap : 0));
                }
                height: 1
            }

            CardButton {
                id: other
                objectName: "cancelForm"
                intent: !root.form ? "clear" : questions.supported ? "cancel" : "stop"
                visible: !!(root.form || (root.revert && !root.revert.reviewFiles))
                usable: visible && root.armed && (!root.form || questions.enabled) && !(root.revert && root.session && Opencode.acting[root.session.sessionID])
            }

            CardButton {
                id: next
                objectName: "nextForm"
                intent: "next"
                text: questions.page + 1 === questions.pages.length ? "Review" : "Next"
                visible: !!root.form && questions.paged && !questions.review
                usable: visible && questions.enabled && questions.canAdvance
                onTriggered: questions.move(1)
            }

            CardButton {
                id: submit
                objectName: "submitForm"
                intent: "submit"
                visible: !!root.form && questions.supported && (!questions.paged || questions.review)
                usable: visible && root.armed && !!questions.answer && questions.enabled && !questions.reading && !questions.saveFailed
            }

        }
    }
}
