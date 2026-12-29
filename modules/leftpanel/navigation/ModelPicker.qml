pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelState.js" as State
import qs.common
import qs.services
import qs.widgets
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    property string current: ""
    property bool allowDefault: false
    property var groups: Opencode.models

    readonly property string currentBase: State.modelKey(P.parseModelRef(current))
    readonly property var entries: {
        const needle = field.text.trim().toLowerCase();
        const out = [];
        if (allowDefault && !needle)
            out.push({ ref: "", name: "OpenCode default", context: 0, group: "" });
        for (const g of groups) {
            const whole = g.name.toLowerCase().indexOf(needle) >= 0;
            for (const m of g.models)
                if (whole || m.name.toLowerCase().indexOf(needle) >= 0 || m.ref.toLowerCase().indexOf(needle) >= 0)
                    out.push({ ref: m.ref, name: m.name, context: m.context, group: g.name });
        }
        return out;
    }

    signal picked(string ref)

    function open(): void {
        field.text = "";
        const at = entries.findIndex(e => e.ref === currentBase);
        list.forceLayout();
        if (at > 0)
            list.positionViewAtIndex(at, ListView.Center);
        else
            list.positionViewAtBeginning();
        field.focusField(false);
    }

    PickerField {
        id: field
        heading: "Model"
        placeholderText: "Filter…"
        onTextChanged: list.positionViewAtBeginning()
        onAccepted: {
            if (text.trim() !== "" && root.entries.length === 1)
                root.picked(root.entries[0].ref);
        }
    }

    ListView {
        id: list
        anchors {
            top: field.bottom
            bottom: parent.bottom
            left: parent.left
            right: parent.right
            topMargin: 8
        }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        bottomMargin: 16
        leftMargin: 10
        rightMargin: 10
        model: root.entries

        delegate: Column {
            id: entry

            required property var modelData
            required property int index
            readonly property bool heads: modelData.group !== "" && (index === 0 || root.entries[index - 1].group !== modelData.group)

            width: ListView.view.width - 20
            topPadding: !heads && index === 0 ? 8 : 0

            PickerSection {
                visible: entry.heads
                topPadding: entry.index === 0 ? 8 : 16
                text: entry.modelData.group
            }

            PanelRow {
                intent: "selectModel"
                targetKey: entry.modelData.ref
                width: parent.width
                text: entry.modelData.name
                note: entry.modelData.context ? P.tokenLabel(entry.modelData.context) : ""
                selected: entry.modelData.ref === root.currentBase
                onTriggered: root.picked(entry.modelData.ref)
            }
        }

        PanelHint {
            x: 18
            y: 8
            visible: root.entries.length === 0
            text: root.groups.length ? "No model matches" : "No models loaded"
        }
    }
}
