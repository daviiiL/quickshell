pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import qs.common
import qs.services
import qs.widgets
import qs.modules.controlcenter.atoms
import qs.modules.leftpanel.navigation
import "../../leftpanel/PanelState.js" as State
import "../../leftpanel/PanelActions.js" as Actions
import "../../../services/OpencodeProtocol.js" as P

Item {
    id: root

    readonly property var connection: State.connection(Opencode.connection)
    readonly property string status: connection.label + (connection.online && Opencode.serverVersion ? " · " + Opencode.serverVersion : "")
    readonly property string defaultDirectory: P.shortDir(Preferences.opencodeDefaultDir, Opencode.home)

    property Process check: null

    onVisibleChanged: if (!visible) {
        picker.active = false;
        cancelDirectory();
    }
    Component.onDestruction: cancelDirectory()

    function cancelDirectory(): void {
        const job = check;
        if (!job)
            return;
        check = null;
        if (job.running)
            job.signal(9);
        job.destroy();
    }

    function saveDirectory(): void {
        if (check || !visible)
            return;
        errorLine.text = "";
        if (!directory.text.trim()) {
            Preferences.setOpencodeDefaultDir("");
            directory.text = "";
            return;
        }
        const dir = P.normalizeDir(directory.text, Opencode.home);
        if (!dir.ok) {
            errorLine.text = dir.error;
            return;
        }
        check = directoryCheck.createObject(root, { command: ["test", "-d", dir.path] });
        check.running = true;
    }

    Component {
        id: directoryCheck
        Process {
            id: job
            onExited: exitCode => {
                if (root.check !== job)
                    return;
                const path = job.command[2];
                root.check = null;
                job.destroy();
                if (exitCode !== 0) {
                    errorLine.text = "Not a directory";
                    return;
                }
                Preferences.setOpencodeDefaultDir(path);
                directory.text = P.shortDir(path, Opencode.home);
            }
        }
    }

    Timer {
        interval: 3000
        running: !!root.check
        onTriggered: {
            root.cancelDirectory();
            errorLine.text = "Directory check timed out";
        }
    }

    Flickable {
        anchors.fill: parent
        visible: !picker.active
        contentWidth: width
        contentHeight: column.implicitHeight + 48
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        ScrollBar.vertical: PaneScrollBar {}

        ColumnLayout {
            id: column
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 26
            anchors.rightMargin: 26
            anchors.topMargin: 22
            spacing: 0

            GroupBox {
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 16
                    spacing: 12

                    IconBadge { icon: "auto_awesome"; size: 40; iconRole: "lg"; on: true }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        spacing: 1

                        StyledText {
                            Layout.fillWidth: true
                            role: "heading"
                            text: "OpenCode"
                        }

                        StyledText {
                            Layout.fillWidth: true
                            role: "caption"
                            wrapMode: Text.WordWrap
                            maximumLineCount: 3
                            text: "Providers and keys are managed in OpenCode."
                        }
                    }

                    Chip {
                        text: root.status
                        variant: root.connection.chip
                    }
                }
            }

            GroupLabel { text: "Default model" }

            GroupBox {
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 12
                    spacing: 12

                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        role: "body"
                        textFormat: Text.PlainText
                        text: Preferences.opencodeDefaultModel || "OpenCode default"
                    }

                    GhostButton {
                        text: "Choose"
                        onClicked: picker.active = true
                    }
                }
            }

            GroupLabel { text: "Default directory" }

            GroupBox {
                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 12
                    spacing: 12

                    StyledTextField {
                        id: directory
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: root.defaultDirectory
                        placeholderText: "Current session directory or ~"
                        selectionColor: Colors.hairHot
                        background: Rectangle {
                            radius: Theme.ui.radius.sm
                            color: Colors.raised
                            border.color: directory.activeFocus ? Colors.lineOn : Colors.hairHot
                        }
                        onTextChanged: {
                            root.cancelDirectory();
                            errorLine.text = "";
                        }
                        onAccepted: root.saveDirectory()
                    }

                    GhostButton {
                        available: !root.check && directory.text !== root.defaultDirectory
                        text: "Save"
                        onClicked: root.saveDirectory()
                    }
                }

                StyledText {
                    id: errorLine
                    visible: text !== ""
                    Layout.fillWidth: true
                    Layout.leftMargin: 14
                    Layout.rightMargin: 14
                    Layout.bottomMargin: 10
                    role: "caption"
                    color: Colors.error
                }
            }

            GroupLabel { text: "Panel appearance" }

            GroupBox {
                Repeater {
                    model: ["Chat", "Sidebar", "Composer"]
                    delegate: SliderRow {
                        required property string modelData
                        stepCount: Preferences.maxFontOffset - Preferences.minFontOffset
                        readonly property int offset: Preferences["opencode" + modelData + "Offset"]
                        iconSymbol: "format_size"
                        label: modelData + " text"
                        value: (offset - Preferences.minFontOffset) / stepCount
                        valueText: (offset > 0 ? "+" : "") + offset
                        showSeparator: true
                        onMoved: v => Preferences["setOpencode" + modelData + "Offset"](Preferences.minFontOffset + v * stepCount)
                    }
                }

                SliderRow {
                    readonly property int percent: Preferences.opencodeButtonPercent
                    iconSymbol: "vertical_align_bottom"
                    label: "Button area"
                    sub: "Sidebar height"
                    stepCount: 36
                    value: percent ? (percent - 24) / stepCount : 0
                    valueText: percent ? percent + "%" : "Auto"
                    onMoved: v => {
                        const step = Math.round(v * stepCount);
                        Preferences.setOpencodeButtonPercent(step ? 24 + step : 0);
                    }
                }
            }

            GroupLabel { text: "Panel features" }

            GroupBox {
                ToggleRow {
                    icon: "keep"
                    label: "Allow space reservation"
                    sub: "When off, the panel floats over windows."
                    checked: Preferences.opencodeReservation
                    showSeparator: true
                    onToggled: Preferences.opencodeReservation = !checked
                }

                ToggleRow {
                    icon: "download"
                    label: "Allow session export"
                    checked: Preferences.opencodeExport
                    onToggled: Preferences.opencodeExport = !checked
                }
            }

            GhostButton {
                Layout.alignment: Qt.AlignRight
                Layout.topMargin: 12
                text: "Reset panel to defaults"
                onClicked: Preferences.resetOpencodePanel()
            }
        }
    }

    Loader {
        id: picker
        anchors.fill: parent
        active: false
        focus: active

        property var fetched: null
        property var cancel: null
        property string message: ""
        readonly property bool canRefresh: Actions.canRefreshModels(cancel, Opencode.panelVisible, !!root.connection.online)

        function stop(): void {
            if (cancel)
                cancel();
            cancel = null;
            message = "";
        }

        function refresh(): void {
            if (!canRefresh)
                return;
            message = "";
            cancel = Opencode.fetchSettingsModels(groups => {
                picker.cancel = null;
                if (groups)
                    picker.fetched = groups;
                if (!groups)
                    picker.message = "Could not load models. Open the panel to connect.";
                else if (!groups.length)
                    picker.message = "No chat models available.";
            });
            if (!cancel)
                message = "Open the OpenCode panel to load models.";
        }

        onActiveChanged: if (!active) stop()
        Component.onDestruction: stop()
        Keys.onEscapePressed: active = false

        Connections {
            target: Opencode
            function onModelsChanged(): void {
                picker.stop();
                picker.fetched = null;
            }
        }

        Timer {
            interval: 5000
            running: !!picker.cancel
            onTriggered: {
                picker.stop();
                picker.message = "OpenCode did not respond.";
            }
        }

        sourceComponent: Item {
            Component.onCompleted: {
                models.open();
                if (!models.groups.length && !Opencode.panelVisible)
                    picker.refresh();
            }

            GroupBox {
                id: actions
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 16

                RowLayout {
                    Layout.fillWidth: true
                    Layout.margins: 10
                    spacing: 12

                    GhostButton {
                        text: "Back"
                        onClicked: picker.active = false
                    }

                    StyledText {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        role: "caption"
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        text: picker.cancel ? "Loading models…" : picker.message
                    }

                    GhostButton {
                        available: picker.canRefresh
                        text: "Refresh"
                        onClicked: {
                            picker.forceActiveFocus();
                            picker.refresh();
                        }
                    }
                }
            }

            ModelPicker {
                id: models
                anchors.top: actions.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                allowDefault: true
                current: Preferences.opencodeDefaultModel
                groups: picker.fetched ?? Opencode.models
                onPicked: ref => {
                    Preferences.setOpencodeDefaultModel(ref);
                    picker.active = false;
                }
            }
        }
    }
}
