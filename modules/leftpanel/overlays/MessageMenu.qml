pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    required property Item area
    required property Flickable list
    required property PermissionPrompt review
    property var session: null

    property Item target: null
    property string messageID: ""
    property var selection: null
    property string sessionID: ""
    property int sessionKey: 0
    readonly property alias current: box.current

    readonly property bool open: messageID !== ""
    readonly property var message: {
        if (!open || !selection || !session || session.key !== sessionKey || session.sessionID !== sessionID)
            return null;
        const selected = P.menuSelection(session.messages, messageID);
        return selected && selected.message === selection.message && selected.prompt === selection.prompt
            && selected.context === selection.context ? selected.message : null;
    }
    readonly property var items: P.menuItems(message, !!session && P.isBusy(session.status), !!Opencode.acting[sessionID],
        session?.revert, message ? P.actionSelection(session.messages, messageID, selection) : null, session?.earlier)
    readonly property int rowHeight: PanelTheme.menuRow.height

    signal chosen(string action, string sessionID, var message)

    function openFor(item: Item, id: string, keyboard: bool): void {
        root.close();
        const s = root.session;
        if (!s || !item || !id)
            return;
        const selected = P.menuSelection(s.messages, id);
        if (!selected || !P.menuItems(selected.message, false, false).length)
            return;
        if (selected.message.role === "user")
            selected.edit = P.actionSelection(s.messages, id, selected);
        root.target = item;
        root.sessionKey = s.key;
        root.sessionID = s.sessionID;
        root.selection = selected;
        root.messageID = id;
        root.place();
        const focused = root.Window.activeFocusItem;
        if (root.open && (keyboard || !focused || !focused.readOnly || !focused.selectedText))
            box.takeFocus(root, keyboard);
    }

    function close(): void {
        box.restoreFocus(root.activeFocus);
        root.messageID = "";
        root.selection = null;
        root.target = null;
    }

    function place(): void {
        if (!root.open)
            return;
        if (!root.target) {
            root.close();
            return;
        }
        const a = root.mapFromItem(root.area, 0, 0), l = root.mapFromItem(root.list, 0, 0), b = root.mapFromItem(root.target, 0, 0);
        if (b.y + root.target.height <= l.y || b.y >= l.y + root.list.height) {
            root.close();
            return;
        }
        const at = P.menuPlacement({ x: b.x - a.x, y: b.y - a.y, width: root.target.width, height: root.target.height },
            { width: box.width, height: box.height }, { width: root.area.width, height: root.area.height },
            { y: l.y - a.y, height: root.list.height }, !!root.message && root.message.role === "user");
        if (!at) {
            root.close();
            return;
        }
        box.x = a.x + at.x;
        box.y = a.y + at.y;
    }

    function pick(action: string): void {
        const m = root.message, id = root.sessionID, source = root.session;
        const edit = root.selection?.edit;
        const entry = root.items.find(i => i.id === action);
        root.close();
        if (entry && entry.reason)
            Opencode.toast(entry.reason);
        else if (action === "edit" && m && (!edit || P.transcriptKey(m) !== edit.key || !P.sameAction(source.messages, edit)))
            Opencode.toast("The selected message changed. Select it again.");
        else if (m && entry && root.session === source)
            root.chosen(action, id, m);
    }

    Keys.enabled: open
    Keys.onPressed: event => box.navigate(event)

    visible: open
    function settle(): void {
        if (root.open && !root.items.length)
            root.close();
        else
            root.place();
    }

    onItemsChanged: if (open) Qt.callLater(settle)
    onTargetChanged: if (open && !target) close()
    onWidthChanged: place()
    onHeightChanged: place()

    Connections {
        target: root.list
        enabled: root.open
        function onContentYChanged(): void {
            if (root.list.moving || root.list.dragging)
                root.close();
            else
                Qt.callLater(root.place);
        }
        function onHeightChanged(): void {
            root.place();
        }
        function onWidthChanged(): void { root.place(); }
        function onYChanged(): void { root.place(); }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            const point = root.review.mapFromItem(root, mouse.x, mouse.y);
            const covered = root.review.visible && root.review.contains(point);
            root.close();
            mouse.accepted = covered;
        }
        onWheel: wheel => {
            root.close();
            wheel.accepted = false;
        }
    }

    PanelMenu {
        id: box
        entries: root.items
        onDismissed: root.close()
        onActivated: index => root.pick(root.items[index].id)
        review: root.review
        width: Math.max(168, column.widest + 8)
        height: root.items.reduce((h, item) => h + root.rowHeight + (item.rule ? 9 : 0), 8)
        onWidthChanged: root.place()
        onHeightChanged: if (root.open) Qt.callLater(root.place)

        blockWheel: true

        Column {
            id: column

            property real widest: 0

            function measure(): void {
                let w = 0;
                for (let i = 0; i < rows.count; ++i) {
                    const row = rows.itemAt(i);
                    if (row)
                        w = Math.max(w, row.naturalWidth);
                }
                column.widest = Math.ceil(w);
            }

            x: 4
            y: 4
            width: box.width - 8

            Repeater {
                id: rows
                model: root.items
                onItemAdded: column.measure()
                onItemRemoved: column.measure()

                Item {
                    id: item

                    required property var modelData
                    required property int index
                    readonly property real naturalWidth: action.naturalWidth

                    onNaturalWidthChanged: column.measure()

                    width: column.width
                    height: root.rowHeight + (modelData.rule ? 9 : 0)

                    Rectangle {
                        visible: item.modelData.rule
                        y: 4
                        width: parent.width
                        height: Theme.ui.mainBarHairWidth
                        color: Colors.hair
                    }

                    PanelRow {
                        id: action
                        anchors.bottom: parent.bottom
                        width: parent.width
                        height: root.rowHeight
                        layoutPreset: PanelTheme.Menu
                        intent: item.modelData.id
                        targetKey: root.messageID
                        usable: item.modelData.enabled
                        selected: root.current === item.index
                        icon: item.modelData.icon
                        text: item.modelData.label
                        onTriggered: action => root.pick(action)
                    }
                }
            }
        }
    }
}
