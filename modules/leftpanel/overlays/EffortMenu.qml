pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import QtQuick.Layouts
import qs.common
import qs.widgets

Item {
    id: root

    property bool open: false
    property Item anchorItem: null
    required property Flickable viewport
    required property PermissionPrompt review
    property var variants: []
    property string current: ""

    readonly property var entries: ["default"].concat(variants)

    signal picked(string variant)
    signal dismissed()

    function place(): void {
        if (!open || !anchorItem)
            return;
        const y = viewport.mapFromItem(anchorItem, 0, 0).y;
        if (y >= viewport.height || y + anchorItem.height <= 0) {
            root.dismissed();
            return;
        }
        const at = root.mapFromItem(anchorItem, 0, Math.max(0, -y));
        box.x = at.x;
        box.width = Math.max(132, anchorItem.width);
        box.height = Math.min(column.height + 10, Math.max(40, at.y - 8));
        box.y = Math.max(4, at.y - box.height - 4);
    }

    visible: open
    onOpenChanged: {
        if (open) {
            box.takeFocus(root, false);
            place();
        } else {
            box.restoreFocus(true);
        }
    }
    onHeightChanged: if (open) Qt.callLater(place)
    onEntriesChanged: if (open) {
        box.current = -1;
        Qt.callLater(place);
    }
    Keys.enabled: open
    Keys.onPressed: event => box.navigate(event)

    Connections {
        target: root.viewport
        enabled: root.open
        function onMovementStarted(): void { root.dismissed(); }
        function onContentYChanged(): void { Qt.callLater(root.place); }
        function onHeightChanged(): void { Qt.callLater(root.place); }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            const at = root.anchorItem ? mapToItem(root.anchorItem, mouse.x, mouse.y) : null;
            if (!at || !root.anchorItem.contains(at) || !root.viewport.contains(mapToItem(root.viewport, mouse.x, mouse.y)))
                root.dismissed();
            mouse.accepted = false;
        }
    }

    PanelMenu {
        id: box
        review: root.review
        entries: root.entries
        onDismissed: root.dismissed()
        onActivated: index => root.picked(root.entries[index])
        onCurrentChanged: {
            if (current < 0) return;
            const h = PanelTheme.menuRow.height;
            options.contentY = Math.max(0, Math.min(current * h, Math.max(options.contentY, (current + 1) * h - options.height)));
        }

        Flickable {
            id: options
            anchors.fill: parent
            anchors.margins: 5
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            contentHeight: column.height

            Column {
                id: column
                width: parent.width

                Repeater {
                    model: root.entries

                    PanelRow {
                        required property int index
                        required property string modelData
                        selected: index === box.current
                        width: column.width
                        layoutPreset: PanelTheme.Menu
                        intent: "selectEffort"
                        targetKey: modelData
                        icon: "check"
                        showIcon: modelData === (root.current || "default")
                        text: modelData
                        onTriggered: root.picked(modelData)
                    }
                }
            }
        }
    }
}
