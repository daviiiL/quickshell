pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelState.js" as State
import "../PanelActions.js" as Actions
import QtQuick.Controls
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P
import "RailLogic.js" as Rail

Rectangle {
    id: root

    property var modelInfo: ({})
    property string view: "chat"
    property bool effortOpen: false
    property bool blocked: false
    property Item focused: null

    readonly property Item effortButton: effort
    readonly property Flickable actionViewport: actionScroll
    readonly property bool shown: visible && Opencode.panelVisible
    readonly property var session: Opencode.activeSession
    readonly property int activeKey: session ? session.key : 0
    readonly property int railKey: {
        if (!session?.parentID) return activeKey;
        const id = P.rootSession(session.sessionID,Opencode.parents);
        return Opencode.sessions.find(s => s.sessionID === id)?.key ?? activeKey;
    }
    readonly property bool canPickModel: Actions.canPickModel(Opencode.online, session)
    property var modelRef: P.parseModelRef(session?.model)
    readonly property var variants: modelInfo[State.modelKey(modelRef)]?.variants ?? []
    readonly property bool canPickEffort: canPickModel && variants.length > 0

    property var groupLabels: ({})
    property string firstGroup: ""
    property int shownKey: 0
    property real shownY: 0

    signal newRequested()
    signal modelRequested()
    signal effortRequested()
    signal closeRequested()
    signal picked()

    component ActionRow: PanelRow {
        layoutPreset: PanelTheme.Rail
        width: parent.width
        targetKey: String(root.activeKey)
    }

    function dotOf(s: var): string {
        return State.status("online", s.permission || s.form, s.status, P.isBusy(s.status));
    }

    function sync(): void {
        if (!shown)
            return;
        const open = new Set(Opencode.sessions.map(s => s.sessionID));
        const list = Opencode.sessions.filter(s => !s.restoring && (!s.parentID || !open.has(P.rootSession(s.sessionID,Opencode.parents))));
        const groups = P.groupSessions(list, Opencode.home);
        const labels = {};
        groups.forEach(g => labels["d:" + g.directory] = g.label);
        const want = Rail.railOrder(groups, list).map(o => {
            const s = list[o.index];
            return { key: s.key, group: o.group, label: P.sessionLabel(s), directory: s.directory, dot: root.dotOf(s), unseen: !!s.unseen };
        });
        const have = [];
        for (let i = 0; i < rows.count; ++i)
            have.push(rows.get(i).key);
        Rail.planSync(have, want.map(w => w.key)).forEach(op => {
            if (op.op === "insert")
                rows.insert(op.at, want[op.want]);
            else if (op.op === "move")
                rows.move(op.from, op.to, 1);
            else
                rows.remove(op.at, op.count);
        });
        for (let i = 0; i < want.length; ++i) {
            const row = rows.get(i);
            for (const role in want[i])
                if (row[role] !== want[i][role])
                    rows.setProperty(i, role, want[i][role]);
        }
        root.groupLabels = labels;
        root.firstGroup = want.length ? want[0].group : "";
        root.reveal();
    }

    function reveal(): void {
        if (!shown || root.shownKey === root.railKey || list.height <= 0)
            return;
        for (let i = 0; i < rows.count; ++i) {
            if (rows.get(i).key !== root.railKey)
                continue;
            root.shownKey = root.railKey;
            list.positionViewAtIndex(i, ListView.Contain);
            list.forceLayout();
            const item = list.itemAtIndex(i);
            if (i === 0)
                list.contentY = list.originY - list.topMargin;
            else if (item && item.y < list.contentY)
                list.contentY = item.y;
            else if (item && item.y + item.height > list.contentY + list.height)
                list.contentY = item.y + item.height - list.height;
            root.shownY = list.contentY;
            return;
        }
    }

    function activateKey(key: int): void {
        const index = P.indexOfKey(Opencode.sessions, key);
        if (index < 0)
            return;
        Opencode.activate(index);
        root.picked();
    }

    function cycle(step: int): void {
        if (rows.count < 2)
            return;
        let at = 0;
        for (let i = 0; i < rows.count; ++i)
            if (rows.get(i).key === root.railKey)
                at = i;
        root.activateKey(rows.get((at + step + rows.count) % rows.count).key);
    }

    function jump(position: int): void {
        if (position >= 0 && position < rows.count)
            root.activateKey(rows.get(position).key);
    }

    function closeSession(): void {
        const s = Opencode.activeSession;
        const index = s ? P.indexOfKey(Opencode.sessions, s.key) : -1;
        if (index >= 0)
            Opencode.deleteSession(index);
    }

    onActiveKeyChanged: {
        closeHold.cancel();
        reveal();
    }
    onViewChanged: closeHold.cancel()
    onEffortOpenChanged: closeHold.cancel()
    onBlockedChanged: closeHold.cancel()
    Window.onActiveFocusItemChanged: {
        if (focused)
            closeHold.cancel();
        focused = Window.activeFocusItem;
    }
    Component.onCompleted: sync()
    onShownChanged: if (shown) sync()

    color: PanelTheme.rail

    Connections {
        target: Opencode
        function onSessionsChanged(): void {
            root.sync();
        }
        function onParentsChanged(): void {
            root.sync();
        }
        function onDetachedChanged(): void {
            closeRow.resetPress();
        }
    }

    StyledText {
        id: loading
        typeScale: PanelTheme.sidebarFont
        objectName: "loadingSessions"
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.top: parent.top
        anchors.topMargin: 12
        visible: Opencode.sessions.some(s => s.restoring)
        role: "caption"
        color: Colors.inkDim
        text: "Loading sessions…"
    }

    ListView {
        id: list
        anchors {
            top: loading.visible ? loading.bottom : parent.top
            left: parent.left
            right: edge.left
            bottom: actions.top
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onVisibleChanged: if (!visible) cancelFlick()
        onHeightChanged: {
            if (contentY === root.shownY)
                root.shownKey = 0;
            root.reveal();
        }
        topMargin: 12
        bottomMargin: 8
        leftMargin: 8
        rightMargin: 8
        model: ListModel {
            id: rows
        }
        section.property: "group"
        section.delegate: Item {
            id: heading

            required property string section
            readonly property int padTop: section === root.firstGroup ? 2 : 10

            width: ListView.view.width - 16
            height: headingText.implicitHeight + padTop + 5

            StyledText {
                id: headingText
                typeScale: PanelTheme.sidebarFont
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    leftMargin: 8
                    rightMargin: 8
                    topMargin: heading.padTop
                }
                role: "caption"
                caps: true
                textFormat: Text.PlainText
                text: root.groupLabels[heading.section] ?? ""
                color: Colors.inkDimmer
                tooltipWhenTruncated: false
            }
        }

        delegate: PanelButton {
            id: row
            intent: "activate"
            targetKey: String(key)
            Accessible.name: label
            onTriggered: root.activateKey(row.key)

            required property int key
            required property string label
            required property string directory
            required property string dot
            required property bool unseen

            selected: key === root.railKey
            selectedSurface: GlobalStates.darkMode ? PanelTheme.selectedRail : Colors.wellOn
            readonly property bool hovering: root.shown && hovered
            readonly property string tipText: [rowLabel.truncated ? label : "", directory].filter(t => t).join("\n")
            property bool tipShown: false
            onHoveringChanged: if (!hovering) tipShown = false

            width: ListView.view.width - 16
            height: Math.max(30, PanelTheme.sidebarFont.roles.body.lineHeight + 10)

            Rectangle {
                anchors.centerIn: mark
                visible: row.unseen
                width: 13
                height: 13
                radius: 6.5
                color: PanelTheme.rail
                border.width: 1
                border.color: Colors.inkDim
            }

            StatusIndicator {
                id: mark
                anchors.verticalCenter: parent.verticalCenter
                x: 8 + Theme.ui.mainBarHairWidth
                tone: row.dot
            }

            StyledText {
                id: rowLabel
                typeScale: PanelTheme.sidebarFont
                anchors {
                    left: mark.right
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: 8
                    rightMargin: 8 + Theme.ui.mainBarHairWidth
                }
                role: "body"
                textFormat: Text.PlainText
                text: row.label
                color: row.ink
                tooltipWhenTruncated: false
            }

            Timer {
                interval: 500
                running: row.hovering && !row.tipShown
                onTriggered: row.tipShown = true
            }

            Loader {
                active: root.shown && row.tipShown && row.tipText !== ""
                sourceComponent: ToolTip {
                    id: tip
                    parent: row
                    visible: true
                    closePolicy: Popup.NoAutoClose
                    text: row.tipText
                    padding: 6
                    leftPadding: 8
                    rightPadding: 8
                    width: Math.min(implicitWidth, 360 + leftPadding + rightPadding)

                    contentItem: StyledText {
                        role: "caption"
                        textFormat: Text.PlainText
                        text: tip.text
                        color: Colors.inkDimmer
                        wrapMode: Text.Wrap
                        maximumLineCount: 8
                        tooltipWhenTruncated: false
                    }

                    background: Rectangle {
                        color: Colors.raised
                        radius: Theme.ui.radius.sm
                        border.width: 1
                        border.color: Colors.hairHot
                    }
                }
            }
        }

        PanelHint {
            x: 16
            y: 14
            visible: rows.count === 0
            role: "caption"
            text: "No sessions"
        }
    }

    Item {
        id: actions
        anchors {
            left: parent.left
            right: edge.left
            bottom: parent.bottom
        }
        readonly property real fraction: Preferences.opencodeButtonPercent / 100 || (GlobalStates.isLaptop ? 1/2 : 1/3)
        implicitHeight: Math.max(Math.ceil(parent.height * fraction), upper.height + lower.height + 18 + Theme.ui.mainBarHairWidth)
        height: Math.max(0, Math.min(implicitHeight, parent.height - 84))

        Rectangle {
            anchors.top: parent.top
            width: parent.width
            height: Theme.ui.mainBarHairWidth
            color: Colors.hair
        }

        Flickable {
            id: actionScroll
            anchors {
                top: parent.top
                bottom: lower.top
                left: parent.left
                right: parent.right
                topMargin: 8 + Theme.ui.mainBarHairWidth
                bottomMargin: 2
                leftMargin: 8
                rightMargin: 8
            }
            clip: true
            contentWidth: width
            contentHeight: upper.height
            boundsBehavior: Flickable.StopAtBounds
            onVisibleChanged: if (!visible) cancelFlick()

            ScrollBar.vertical: ScrollBar {
                policy: ScrollBar.AlwaysOn
                visible: size < 1
                padding: 0
                background: null
                contentItem: Rectangle {
                    implicitWidth: 4
                    radius: Theme.ui.radius.sm
                    color: Colors.inkFaint
                }
            }

            Column {
                id: upper
                width: parent.width
                spacing: 2

                ActionRow {
                    intent: "new"
                    selected: root.view === "picker"
                    onTriggered: root.newRequested()
                }

                ActionRow {
                    intent: "model"
                    enabled: root.canPickModel
                    selected: root.view === "model"
                    onTriggered: root.modelRequested()
                }

                ActionRow {
                    id: effort
                    intent: "effort"
                    note: root.variants.length ? (root.modelRef.variant || "default") : ""
                    trailingIcon: "unfold_more"
                    enabled: root.canPickEffort
                    selected: root.effortOpen
                    onTriggered: root.effortRequested()
                }

                ActionRow {
                    intent: "compact"
                    enabled: Opencode.canCompact
                    onTriggered: Opencode.compact()
                }

                ActionRow {
                    objectName: "exportSession"
                    intent: "export"
                    visible: Preferences.opencodeExport
                    enabled: !!root.session?.sessionID
                    onTriggered: Opencode.exportSession()
                }
            }
        }

        Column {
            id: lower
            anchors {
                bottom: parent.bottom
                left: parent.left
                right: parent.right
                bottomMargin: 8
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 2

            ActionRow {
                intent: Opencode.detached ? "dock" : "detach"
                mirrorIcon: Opencode.detached
                onTriggered: Opencode.setDetached(!Opencode.detached)
            }

            ActionRow {
                objectName: "pinDock"
                intent: Opencode.dockPinned ? "unpinDock" : "pinDock"
                visible: Preferences.opencodeReservation && !Opencode.detached
                onTriggered: Opencode.setDockPinned(!Opencode.dockPinned)
            }

            ActionRow {
                id: closeRow
                objectName: "closeSession"
                intent: "deleteSession"
                enabled: !!root.session
                Accessible.description: "Hold Space or Enter for two seconds to clear"
                onTriggered: {
                    if (assisted)
                        forceActiveFocus();
                    Opencode.toast(assisted ? Accessible.description : "Hold to clear");
                }

                PanelHold {
                    id: closeHold
                    objectName: "closeHold"
                    button: closeRow
                    live: root.shown
                    onHeld: root.closeSession()
                }
            }

            ActionRow {
                intent: "closePanel"
                onTriggered: root.closeRequested()
            }
        }
    }

    Rectangle {
        id: edge
        anchors.right: parent.right
        width: Theme.ui.mainBarHairWidth
        height: parent.height
        color: Colors.hair
    }
}
