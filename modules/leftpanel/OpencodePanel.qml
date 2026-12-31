pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as Controls
import "PanelState.js" as State
import "PanelActions.js" as Actions
import "controls"
import "chat"
import "navigation"
import "overlays"
import "avatar"
import QtQml
import qs.common
import qs.services
import qs.widgets
import "../../services/OpencodeProtocol.js" as P

FocusScope {
    id: root

    property bool rendering: Opencode.panelVisible
    visible: rendering
    focus: true

    readonly property Item railSlot: rail
    property alias draft: composer.draft
    readonly property Item overlaySlot: overlay

    readonly property var session: Opencode.activeSession
    readonly property var connection: State.connection(Opencode.connection)
    readonly property bool online: !!connection.online
    readonly property int sessionKey: session ? session.key : 0
    readonly property real doneAt: session ? session.doneAt : 0
    property real now: Date.now()
    property string view: "chat"
    property bool effortOpen: false
    readonly property bool popupOpen: effortOpen || menu.open || agents.open || hidePopup.visible
    readonly property bool chatActive: view === "chat" && !popupOpen
    readonly property var editOwner: ({ retired: false })
    readonly property bool acceptsEdits: Actions.canOfferEdit(activeFocus, visible && !!Window.window?.visible && Opencode.panelVisible, online, chatActive)
    readonly property var reading: acceptsEdits && rendering && Window.active && log.visible ? Opencode.viewTarget : null
    readonly property string unreadView: reading && reading.readIdle > (reading.viewedAt || 0)
        ? reading.key + ":" + reading.readIdle : ""
    onUnreadViewChanged: {
        viewRetry.stop();
        if (unreadView) Qt.callLater(root.reportView);
    }

    function reportView(): void {
        if (unreadView) Opencode.acknowledgeView(() => viewRetry.restart());
    }

    Timer {
        id: viewRetry
        interval: 3000
        onTriggered: root.reportView()
    }

    signal closeRequested()

    readonly property string stage: connection.stage || (Opencode.reasoning ? "thinking" : P.stage(session, rendering, now))
    readonly property var modelInfo: State.modelIndex(Opencode.models)
    readonly property var modelRef: P.parseModelRef(session?.model)

    function focusComposer(): void {
        if (root.chatActive)
            composer.focusField();
    }

    function show(name: string): void {
        if (name === "model" && !sessionRail.canPickModel)
            return;
        const changed = root.view !== name;
        hidePopup.close();
        menu.close();
        agents.open = false;
        root.effortOpen = false;
        root.view = name;
        if (name === "chat")
            root.focusComposer();
        else if (changed && name === "picker")
            picker.open();
        else if (changed)
            models.open();
    }

    function toggle(name: string): void {
        root.show(root.view === name ? "chat" : name);
    }

    function dismiss(): bool {
        if (hidePopup.visible) {
            hidePopup.close();
            return true;
        }
        if (agents.open) {
            agents.open = false;
            return true;
        }
        if (menu.open) {
            menu.close();
            return true;
        }
        if (root.effortOpen) {
            root.effortOpen = false;
            return true;
        }
        if (aside.visible) {
            aside.close();
            return true;
        }
        if (root.view === "chat" && root.online && root.session?.parentID && !prompt.shown) {
            navigate(P.rootSession(root.session.parentID,Opencode.parents));
            return true;
        }
        if (root.view === "chat")
            return false;
        root.show("chat");
        return true;
    }

    function navigate(id: string): void {
        if (!root.online || !id || id === root.session?.sessionID) return;
        log.rememberPosition();
        Opencode.openSession(id,root.sessionKey);
    }

    function pickModel(ref: string): void {
        if (root.view !== "model" || !sessionRail.canPickModel)
            return;
        const model = State.selection(modelInfo, ref, modelRef?.variant);
        if (!model) return;
        Opencode.setModel(model);
        root.show("chat");
    }

    function act(action: string, sessionID: string, message: var): void {
        if (action === "copy") {
            Opencode.copyText(P.copySource(message));
        } else if (action === "edit") {
            if (Actions.canEdit(Opencode.activeSession, sessionID, message))
                Opencode.editAndResend(P.transcriptKey(message), sessionID, root.editOwner);
        } else if (action === "retry") {
            Opencode.retryMessage(P.transcriptKey(message), sessionID, root.editOwner);
        } else if (action === "fork") {
            Opencode.forkAt(P.transcriptKey(message), sessionID);
        }
    }

    function offer(): void {
        const id = root.session ? root.session.sessionID || "draft:" + root.sessionKey : "";
        if (!root.acceptsEdits || !id || !composer || composer.sessionKey !== root.sessionKey)
            return;
        const files = [];
        const text = Opencode.takeEdit(id, root.editOwner, files);
        if (files.length) composer.addFiles(files);
        if (text)
            composer.insertEdit(text);
    }

    Component.onDestruction: {
        root.editOwner.retired = true;
        Opencode.editsReleased();
    }
    onAcceptsEditsChanged: if (acceptsEdits) Qt.callLater(offer)
    onDoneAtChanged: now = Date.now()
    onSessionKeyChanged: {
        show("chat");
        Qt.callLater(offer);
    }
    onRenderingChanged: {
        show("chat");
        if (rendering)
            now = Date.now();
    }
    onOnlineChanged: if (online && view === "chat") Qt.callLater(focusComposer)

    Keys.onEscapePressed: event => event.accepted = root.dismiss()
    Keys.onPressed: event => {
        if (root.view === "chat" && root.online && !root.effortOpen && log.menuKey(event)) {
            log.keyboardMenu();
            event.accepted = true;
        }
    }

    Shortcut {
        sequence: "Ctrl+T"
        enabled: root.activeFocus
        onActivated: root.show("picker")
    }

    Shortcut {
        sequence: "Ctrl+Tab"
        enabled: root.activeFocus
        onActivated: sessionRail.cycle(1)
    }

    Shortcut {
        sequence: "Ctrl+Shift+Tab"
        enabled: root.activeFocus
        onActivated: sessionRail.cycle(-1)
    }

    Instantiator {
        model: 9

        Shortcut {
            required property int index
            sequence: "Alt+" + (index + 1)
            enabled: root.activeFocus
            onActivated: sessionRail.jump(index)
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: root.rendering && root.doneAt > 0 && root.now - root.doneAt < P.DONE_MS
        onTriggered: root.now = Date.now()
    }

    Connections {
        target: Opencode
        function onComposeText(): void { Qt.callLater(root.offer); }
        function onEditsReleased(): void { Qt.callLater(root.offer); }
    }

    Rectangle {
        id: hero
        color: GlobalStates.darkMode ? "#000000" : "transparent"
        radius: Theme.ui.radius.md
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: 200

        OrbitalAvatar {
            anchors.fill: parent
            state: root.stage
            running: root.rendering
        }

        StyledText {
            anchors {
                left: parent.left
                top: parent.top
                leftMargin: 18
                topMargin: 16
            }
            role: "caption"
            caps: true
            text: "◆ OpenCode"
            color: Colors.inkDimmer
        }

        Rectangle {
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: Theme.ui.mainBarHairWidth
            color: Colors.hair
        }
    }

    Item {
        id: rail
        anchors {
            top: hero.bottom
            bottom: parent.bottom
            left: parent.left
        }
        width: Theme.ui.aiRailWidth

        SessionRail {
            id: sessionRail
            anchors.fill: parent
            modelInfo: root.modelInfo
            modelRef: root.modelRef
            view: root.view
            effortOpen: root.effortOpen
            blocked: root.popupOpen || prompt.shown
            onNewRequested: root.toggle("picker")
            onHideRequested: path => {
                hidePopup.path = path;
                hidePopup.open();
            }
            onModelRequested: root.toggle("model")
            onCanPickModelChanged: if (!canPickModel && root.view === "model") root.show("chat")
            onCanPickEffortChanged: if (!canPickEffort) root.effortOpen = false
            onEffortRequested: root.effortOpen = !root.effortOpen
            onCloseRequested: root.closeRequested()
            onPicked: root.show("chat")
        }
    }

    Item {
        id: chat
        readonly property real reviewFieldLimit: height - header.height - status.height - prompt.fixedHeight - 37 - prompt.minimumBodyHeight
        readonly property bool compactReview: Opencode.detached && prompt.visible && reviewFieldLimit < 38
        readonly property bool covered: Opencode.detached && root.view !== "chat"
        anchors {
            top: hero.bottom
            bottom: parent.bottom
            left: rail.right
            right: parent.right
        }

        ChatHeader {
            id: header
            visible: !chat.compactReview && !chat.covered
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            session: root.session
            count: agents.agents.length
            shells: agents.shells.length
            onShowAgents: keyboard => agents.show(true,keyboard)
            onBack: root.navigate(P.rootSession(root.session.parentID,Opencode.parents))
        }

        Rectangle {
            objectName: "composerSurface"
            anchors {
                top: composer.top
                bottom: parent.bottom
                left: parent.left
                right: parent.right
            }
            color: PanelTheme.composer
        }

        StatusLine {
            id: status
            agentCount: agents.agents.length
            shellCount: agents.shells.length
            onShowAgents: keyboard => agents.show(false,keyboard)
            visible: !chat.compactReview && !chat.covered
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
            }
            session: root.session
            modelInfo: root.modelInfo
            modelRef: root.modelRef
        }

        Composer {
            id: composer
            allowSuggestions: root.chatActive && !prompt.visible
            enabled: !chat.covered
            card: prompt.shown ? prompt.firstStop : null
            fieldLimit: card ? Math.max(38, Math.min(120, chat.reviewFieldLimit)) : 120
            anchors {
                bottom: chat.compactReview || chat.covered ? parent.bottom : status.top
                left: parent.left
                right: parent.right
            }
            session: root.session
            onAboutToSend: morph.captureHistory()
            onShellSent: log.resume()
            onSent: (source, text) => {
                log.resume();
                morph.start(source, text);
            }
        }

        Rectangle {
            objectName: "chatBackdrop"
            anchors {
                top: log.top
                bottom: prompt.visible ? composer.top : log.bottom
                left: log.left
                right: log.right
            }
            visible: log.visible && GlobalStates.darkMode
            color: "#050505"
        }

        ChatLog {
            id: log
            sendingID: morph.localID
            revealSend: 1 - morph.opacity
            sendOffset: morph.visible && morph.anchorRow && morph.anchorRow.mid === morph.anchorID
                ? (morph.anchorY - (morph.anchorRow.y - contentY)) * (1 - morph.progress) : 0
            agents: agents.agents
            anchors.fill: overlay
            visible: root.online
            enabled: root.view === "chat"
            session: root.session
            onVisibleChanged: if (!visible) cancelFlick()
            modelInfo: root.modelInfo
            menuID: menu.messageID
            onTyped: event => composer.type(event.text, event)
            onMenuRequested: (item, id, keyboard) => menu.openFor(item, id, keyboard)
            onChildRequested: id => root.navigate(id)
        }

        PanelIconButton {
            objectName: "goLatest"
            intent: "latest"
            targetKey: String(root.sessionKey)
            layoutPreset: PanelTheme.Composer
            radius: width / 2
            surface: Colors.raised
            anchors.right: log.right
            anchors.bottom: log.bottom
            anchors.rightMargin: 18
            anchors.bottomMargin: 12
            visible: log.shown && root.chatActive && !composer.matches.length && log.height >= height + 24
                && !log.follow && !log.atYEnd && log.originY + log.contentHeight - log.contentY - log.height >= 160
            onTriggered: log.resume()
        }

        AsidePanel {
            id: aside
            anchors.bottom: overlay.bottom
            anchors.left: overlay.left
            anchors.right: overlay.right
            anchors.margins: 10
            height: Math.min(320, overlay.height - 20)
            visible: !!item && root.chatActive && root.online && !prompt.visible && !composer.matches.length && height >= 90
            onDismissed: root.focusComposer()
        }

        PermissionPrompt {
            id: prompt
            blocked: root.popupOpen
            returnTo: composer.input
            maxHeight: Math.max(0, composer.y - overlay.y - anchors.bottomMargin)
            anchors {
                left: parent.left
                right: parent.right
                bottom: composer.top
                leftMargin: 13
                rightMargin: 13
                bottomMargin: 10
            }
            visible: wanted && root.online && root.view === "chat"
            session: root.session
        }

        ConnectionPrompt {
            anchors.fill: overlay
            visible: !root.online
            connection: root.connection
            errorText: Opencode.errorText
            onRetry: Opencode.retry()
        }

        Item {
            id: overlay
            height: Math.max(0, (prompt.visible ? prompt.y : composer.y) - y)
            anchors {
                top: chat.compactReview ? parent.top : header.bottom
                left: parent.left
                right: parent.right
            }
        }

        Item {
            id: lane
            clip: true
            anchors {
                top: overlay.top
                bottom: parent.bottom
                left: parent.left
                right: parent.right
            }

            Rectangle {
                id: morph
                objectName: "sendMorph"
                property string localID: ""
                property int owner: 0
                property rect origin
                property rect dest
                property real base: 0
                property real last: 0
                property Item anchorRow
                property string anchorID
                property real anchorY

                function captureHistory(): void {
                    anchorRow = log.follow && log.count ? log.itemAtIndex(log.count - 1) : null;
                    if (!anchorRow) return;
                    anchorID = anchorRow.mid;
                    anchorY = anchorRow.mapToItem(log, 0, 0).y;
                }

                property real progress: 0
                onProgressChanged: follow()

                function follow(): void {
                    if (!localID) return;
                    const at = target?.mapToItem(lane, 0, 0);
                    if (at && (at.x !== dest.x || at.y !== dest.y || target.width !== dest.width || target.height !== dest.height)) {
                        origin = Qt.rect(x, y, width, height);
                        base = last;
                        dest = Qt.rect(at.x, at.y, target.width, target.height);
                    }
                    last = progress;
                    const left = base < 1 ? (1 - progress) / (1 - base) : 0;
                    x = dest.x + (origin.x - dest.x) * left;
                    y = dest.y + (origin.y - dest.y) * left;
                    width = dest.width + (origin.width - dest.width) * left;
                    height = dest.height + (origin.height - dest.height) * left;
                }

                property alias motion: travel
                readonly property Item target: log.sendTarget

                function checkTarget(): void {
                    if (!travel.running || target) return;
                    log.forceLayout();
                    if (!target
                            && !log.pendingRows.some(m => log.isSending(m.localID, m.id))
                            && !log.messages.some(m => m.role === "user" && log.isSending(m.localID, P.transcriptKey(m))))
                        travel.stop();
                }

                onTargetChanged: if (!target) Qt.callLater(checkTarget)
                readonly property bool eligible: root.rendering && root.online && root.sessionKey === owner && !Power.savingPower
                    && root.view === "chat" && !prompt.visible && log.follow
                onEligibleChanged: if (!eligible) travel.stop()

                function start(source: Item, text: string): void {
                    travel.stop();
                    const pending = log.pendingRows;
                    const id = pending[pending.length - 1]?.localID;
                    if (!id || !root.rendering || !root.chatActive || prompt.visible || Power.savingPower) return;
                    origin = source.mapToItem(lane, Qt.rect(0, 0, source.width, source.height));
                    dest = origin;
                    base = 0;
                    last = 0;
                    x = origin.x;
                    y = origin.y;
                    width = origin.width;
                    height = origin.height;
                    copy.text = text.slice(0, 2048);
                    owner = root.sessionKey;
                    progress = 0;
                    localID = id;
                    follow();
                    travel.start();
                }

                visible: !!localID && eligible
                opacity: localID ? Math.min(1, (1 - progress) * 16) : 0
                clip: true
                radius: Theme.ui.radius.lg
                topRightRadius: radius + (Theme.ui.radius.sm - radius) * progress
                color: Qt.tint(PanelTheme.composer, Qt.alpha(target?.color ?? PanelTheme.bubble, progress))
                border.color: Qt.alpha(Qt.darker(PanelTheme.primary, 1 / 0.6), 1 - progress)
                border.width: 2

                StyledText {
                    id: copy
                    x: 12
                    y: 9 + (Theme.font.roles.caption.lineHeight + 3) * morph.progress
                    width: Math.max(1, parent.width - 24)
                    maximumLineCount: 32
                    tooltipWhenTruncated: false
                    Accessible.ignored: true
                    color: Colors.fgSurface
                    textFormat: Text.PlainText
                    wrapMode: Text.Wrap
                }

                NumberAnimation {
                    id: travel
                    target: morph
                    property: "progress"
                    from: 0
                    to: 1
                    duration: 492
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: [0.22, 0.75, 0.22, 1, 1, 1]
                    onStopped: {
                        morph.localID = "";
                        log.sendTarget = null;
                        copy.text = "";
                    }
                }
            }
        }

        Rectangle {
            id: sheet
            anchors.fill: Opencode.detached ? chat : overlay
            visible: root.view !== "chat"
            color: Colors.raised

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onWheel: wheel => wheel.accepted = true
            }

            DirectoryPicker {
                id: picker
                anchors.fill: parent
                visible: root.view === "picker"
                onDone: root.show("chat")
            }

            ModelPicker {
                id: models
                anchors.fill: parent
                visible: root.view === "model"
                current: root.session ? root.session.model : ""
                onPicked: ref => root.pickModel(ref)
            }
        }

        PanelToast {
            anchors {
                left: parent.left
                right: parent.right
                bottom: sheet.visible ? sheet.bottom : overlay.bottom
                leftMargin: 14
                rightMargin: 14
                bottomMargin: 11
            }
        }
    }

    Controls.Popup {
        id: hidePopup
        objectName: "hideDirectoryPopup"
        property string path: ""
        anchors.centerIn: parent
        width: Math.max(0, Math.min(390, root.width - 32))
        padding: 18
        modal: true
        focus: true
        closePolicy: Controls.Popup.CloseOnEscape | Controls.Popup.CloseOnPressOutside
        onOpened: cancelHide.forceActiveFocus()
        background: PopupSurface { compact: true }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Power.savingPower ? 0 : Theme.anim.durations.revealPopup }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: Power.savingPower ? 0 : Theme.anim.durations.revealPopup; easing.type: Easing.OutCubic }
        }
        exit: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: Power.savingPower ? 0 : Theme.anim.durations.dismissPopup }
            NumberAnimation { property: "scale"; to: 0.97; duration: Power.savingPower ? 0 : Theme.anim.durations.dismissPopup; easing.type: Easing.InCubic }
        }
        contentItem: Column {
            spacing: 10
            StyledText {
                width: parent.width
                role: "bodyStrong"
                text: "Hide directory from this panel?"
                wrapMode: Text.WordWrap
                maximumLineCount: 3
            }
            StyledText {
                width: parent.width
                textFormat: Text.PlainText
                text: P.shortDir(hidePopup.path, Opencode.home)
                wrapMode: Text.WrapAnywhere
                maximumLineCount: 3
            }
            StyledText {
                width: parent.width
                text: "Your sessions stay open. To show them again, click New and select this directory."
                color: Colors.inkDim
                wrapMode: Text.WordWrap
                maximumLineCount: 2147483647
            }
            Row {
                anchors.right: parent.right
                spacing: 8
                PanelLabelButton {
                    id: cancelHide
                    objectName: "cancelHide"
                    intent: "cancel"
                    onTriggered: hidePopup.close()
                }
                PanelLabelButton {
                    objectName: "confirmHide"
                    intent: "hideDirectory"
                    text: "Hide"
                    theme: PanelTheme.Primary
                    targetKey: hidePopup.path
                    usable: hidePopup.opened
                    onTriggered: {
                        hidePopup.close();
                        Opencode.hideDirectory(hidePopup.path);
                    }
                }
            }
        }
    }

    SubagentMenu {
        id: agents
        anchors.fill: parent
        header: header
        status: status
        review: prompt
        onPicked: id => root.navigate(id)
    }

    MessageMenu {
        id: menu
        anchors.fill: parent
        area: chat
        list: log
        review: prompt
        session: root.session
        onChosen: (action, sessionID, message) => root.act(action, sessionID, message)
    }

    EffortMenu {
        anchors.fill: parent
        open: root.effortOpen
        anchorItem: sessionRail.effortButton
        viewport: sessionRail.actionViewport
        review: prompt
        variants: sessionRail.variants
        current: root.modelRef?.variant ?? ""
        onDismissed: root.effortOpen = false
        onPicked: variant => {
            root.effortOpen = false;
            if (sessionRail.canPickEffort) Opencode.setEffort(variant);
        }
    }
}
