pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.common
import qs.services
import qs.widgets
import qs.modules.controlcenter.atoms

Flickable {
    id: root

    contentWidth: width
    contentHeight: column.implicitHeight + column.anchors.topMargin + column.anchors.bottomMargin
    boundsBehavior: Flickable.StopAtBounds
    clip: true
    ScrollBar.vertical: PaneScrollBar {}

    function saveKey(text: string): void {
        if (text.trim() === Gemini.apiKey)
            return;
        keyError.text = "";
        Gemini.setApiKey(text, (ok, err) => {
            if (!ok)
                keyError.text = "Could not save the key: " + (err || "keyring error");
            keyField.text = Gemini.apiKey;
        });
    }

    readonly property var keyStatus: {
        if (Secrets.probing) return { text: "Checking", variant: "default" };
        if (!Secrets.available) return { text: "No keyring", variant: "err" };
        if (Secrets.locked) return { text: "Keyring locked", variant: "warn" };
        if (Gemini.keyLoading) return { text: "Loading", variant: "default" };
        return Gemini.configured ? { text: "Key saved", variant: "live" } : { text: "Key missing", variant: "warn" };
    }

    Component.onCompleted: Secrets.refresh()

    component Field: StyledTextField {
        id: f
        Layout.alignment: Qt.AlignVCenter
        implicitHeight: 30
        topPadding: 0
        bottomPadding: 0
        leftPadding: 10
        rightPadding: 10
        verticalAlignment: TextInput.AlignVCenter
        color: Colors.fgSurface
        placeholderTextColor: Colors.inkDimmer
        selectionColor: Colors.hairHot
        selectedTextColor: Colors.fgSurface
        background: Rectangle {
            radius: Theme.ui.radius.sm
            color: Colors.raised
            border.width: 1
            border.color: f.activeFocus ? Colors.lineOn : Colors.hairHot
        }
    }

    component RowFrame: Item {
        id: frame
        default property alias content: frameRow.data
        property bool showSeparator: false
        property int gap: 12
        Layout.fillWidth: true
        implicitHeight: Math.max(50, frameRow.implicitHeight + 14)

        RowLayout {
            id: frameRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: frame.gap
        }

        Rectangle {
            visible: frame.showSeparator
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: Colors.line
        }
    }

    ColumnLayout {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 26
        anchors.rightMargin: 26
        anchors.topMargin: 22
        anchors.bottomMargin: 26
        spacing: 0

        GroupBox {
            Item {
                Layout.fillWidth: true
                implicitHeight: heroRow.implicitHeight + 32

                RowLayout {
                    id: heroRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 16

                    Rectangle {
                        Layout.preferredWidth: 40
                        Layout.preferredHeight: 40
                        Layout.alignment: Qt.AlignVCenter
                        radius: Theme.ui.radius.sm
                        color: Colors.raised
                        border.width: 1
                        border.color: Colors.hairHot

                        MaterialSymbol {
                            anchors.centerIn: parent
                            icon: "auto_awesome"
                            iconRole: "lg"
                            fontColor: Colors.fgSurface
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 1

                        StyledText {
                            Layout.fillWidth: true
                            role: "heading"
                            text: "Gemini"
                        }

                        StyledText {
                            Layout.fillWidth: true
                            role: "caption"
                            text: "Opens from the bar's AI button"
                        }
                    }

                    Chip {
                        Layout.alignment: Qt.AlignVCenter
                        text: root.keyStatus.text
                        variant: root.keyStatus.variant
                    }
                }
            }
        }

        GroupLabel { text: "API key" }

        GroupBox {
            NoteRow {
                visible: !Secrets.probing && !Secrets.available
                iconSymbol: "key_off"
                label: "No keyring available"
                sub: "Install and start gnome-keyring to store the API key"
            }

            NoteRow {
                visible: !Secrets.probing && Secrets.available && Secrets.locked
                iconSymbol: "lock"
                label: "Keyring locked"
                sub: "Unlock the login keyring to use your API key"
            }

            RowFrame {
                visible: Secrets.ready
                gap: 8

                Field {
                    id: keyField
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    echoMode: revealBtn.on ? TextInput.Normal : TextInput.Password
                    text: Gemini.apiKey
                    enabled: !Gemini.keyLoading
                    placeholderText: "Paste your Gemini API key"
                    onEditingFinished: root.saveKey(text)
                }

                CloseButton {
                    outlined: true
                    icon: "content_paste"
                    onActivated: {
                        keyField.forceActiveFocus();
                        keyField.selectAll();
                        keyField.paste();
                        root.saveKey(keyField.text);
                    }
                }

                CloseButton {
                    id: revealBtn
                    property bool on: false
                    outlined: true
                    icon: on ? "visibility_off" : "visibility"
                    onActivated: on = !on
                }
            }

            StyledText {
                id: keyError
                visible: text.length > 0
                Layout.fillWidth: true
                Layout.leftMargin: 14
                Layout.rightMargin: 14
                Layout.bottomMargin: 10
                role: "caption"
                text: ""
                color: Colors.error
                wrapMode: Text.WordWrap
                maximumLineCount: 3
            }
        }

        GroupLabel { text: "Model" }

        GroupBox {
            RowFrame {
                Field {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    text: Preferences.geminiModel
                    placeholderText: "gemini-2.5-flash"
                    onEditingFinished: Preferences.setGeminiModel(text)
                }
            }
        }

        GroupLabel { text: "Generation" }

        GroupBox {
            SliderRow {
                iconSymbol: "thermostat"
                label: "Temperature"
                value: Preferences.geminiTemperature / 2
                valueText: Preferences.geminiTemperature.toFixed(2)
                showSeparator: true
                onMoved: v => Preferences.setGeminiTemperature(v * 2)
            }

            RowFrame {
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    spacing: 1

                    StyledText {
                        Layout.fillWidth: true
                        role: "bodyStrong"
                        text: "Max tokens"
                    }

                    StyledText {
                        Layout.fillWidth: true
                        role: "caption"
                        text: "Empty = model default"
                    }
                }

                Field {
                    Layout.preferredWidth: 120
                    text: Preferences.geminiMaxTokens > 0 ? Preferences.geminiMaxTokens : ""
                    placeholderText: "default"
                    inputMethodHints: Qt.ImhDigitsOnly
                    validator: IntValidator {
                        bottom: 0
                        top: 1000000
                    }
                    onEditingFinished: Preferences.setGeminiMaxTokens(parseInt(text) || 0)
                }
            }
        }

        GroupLabel { text: "Tools" }

        GroupBox {
            ToggleRow {
                label: "Web search"
                sub: "Google grounding"
                checked: Preferences.geminiWebSearch
                onToggled: Preferences.setGeminiWebSearch(!Preferences.geminiWebSearch)
            }
        }

        GroupLabel { text: "System prompt" }

        GroupBox {
            RowFrame {
                StyledTextArea {
                    id: promptArea
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.alignment: Qt.AlignVCenter
                    text: Preferences.geminiSystemPrompt
                    placeholderText: "Optional instruction for every reply"
                    onSubmitted: promptArea.save()

                    function save(): void {
                        if (promptArea.text !== Preferences.geminiSystemPrompt)
                            Preferences.setGeminiSystemPrompt(promptArea.text);
                    }
                    Component.onDestruction: promptArea.save()

                    baseHeight: 30
                    maxHeight: baseHeight + 2 * promptFm.height
                    radius: Theme.ui.radius.sm
                    color: Colors.raised
                    border.width: 1
                    border.color: textArea.activeFocus ? Colors.lineOn : Colors.hairHot
                    textArea.leftPadding: 10
                    textArea.rightPadding: 10
                    textArea.selectionColor: Colors.hairHot
                    textArea.selectedTextColor: Colors.fgSurface

                    FontMetrics { id: promptFm; font: promptArea.textArea.font }

                    Connections {
                        target: promptArea.textArea
                        function onEditingFinished(): void {
                            promptArea.save();
                        }
                    }

                    Connections {
                        target: GlobalStates
                        function onControlCenterOpenChanged(): void {
                            if (!GlobalStates.controlCenterOpen)
                                promptArea.save();
                        }
                    }
                }
            }
        }
    }
}
