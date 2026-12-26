pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import qs.modules.controlcenter
import qs.modules.controlcenter.panes

Scope {
    id: root

    readonly property var paneRegistry: [
        { name: "quick",     label: "Quick Settings", icon: "tune",            section: "QUICK",  component: quickPaneComp },
        { name: "network",   label: "Network",        icon: "wifi",            section: "SYSTEM", component: networkPaneComp },
        { name: "bluetooth", label: "Bluetooth",      icon: "bluetooth",       section: "SYSTEM", component: bluetoothPaneComp },
        { name: "sound",     label: "Sound",          icon: "volume_up",       section: "SYSTEM", component: soundPaneComp },
        { name: "display",   label: "Display",        icon: "brightness_high", section: "SYSTEM", component: displayPaneComp },
        { name: "power",
          label: Power.isLaptopBattery ? "Battery" : "Power",
          icon:  Power.isLaptopBattery ? "battery_full" : "bolt",
          section: "SYSTEM", component: powerPaneComp },
        { name: "ai",        label: "AI Assistant",   icon: "auto_awesome",    section: "SYSTEM", component: aiPaneComp }
    ]

    function paneEntry(name: string): var {
        return root.paneRegistry.find(p => p.name === name) || root.paneRegistry[0];
    }

    Component { id: quickPaneComp;     QuickPane {} }
    Component { id: networkPaneComp;   NetworkPane {} }
    Component { id: bluetoothPaneComp; BluetoothPane {} }
    Component { id: soundPaneComp;     SoundPane {} }
    Component { id: displayPaneComp;   DisplayPane {} }
    Component { id: powerPaneComp;     PowerPane {} }
    Component { id: aiPaneComp;        AiPane {} }

    IpcHandler {
        target: "controlcenter"

        function toggle(): void {
            if (GlobalStates.controlCenterOpen) GlobalStates.closeControlCenter();
            else GlobalStates.openControlCenter("ipc");
        }

        function open(): void {
            GlobalStates.openControlCenter("ipc");
        }

        function close(): void {
            GlobalStates.closeControlCenter();
        }

        function openPane(name: string): void {
            GlobalStates.controlCenterPane = name;
            GlobalStates.openControlCenter("ipc");
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData

            readonly property bool isFocusedScreen: SystemNiri.focusedOutput === "" || modelData.name === SystemNiri.focusedOutput
            readonly property bool shouldShow: GlobalStates.controlCenterOpen && isFocusedScreen

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            exclusiveZone: -1
            color: "transparent"

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: panel.shouldShow ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            WlrLayershell.namespace: "quickshell:controlcenter"

            visible: shouldShow

            Rectangle {
                id: backdrop
                anchors.fill: parent
                color: "black"
                opacity: panel.shouldShow ? 0.60 : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.anim.durations.xs * 1.2
                        easing.type: Easing.OutQuad
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    onPressed: GlobalStates.closeControlCenter()
                }
            }

            PopupSurface {
                id: surface
                width: 880
                height: 600
                anchors.centerIn: parent
                floating: true

                opacity: panel.shouldShow ? 1 : 0
                scale: panel.shouldShow ? 1 : 0.97

                Behavior on opacity {
                    NumberAnimation {
                        duration: Theme.anim.durations.xs * 1.6
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on scale {
                    NumberAnimation {
                        duration: Theme.anim.durations.xs * 1.6
                        easing.type: Easing.OutCubic
                    }
                }

                function cyclePane(step: int): void {
                    const names = root.paneRegistry.map(p => p.name);
                    const k = Math.max(0, names.indexOf(root.paneEntry(GlobalStates.controlCenterPane).name));
                    GlobalStates.controlCenterPane = names[(k + step + names.length) % names.length];
                }

                FocusScope {
                    id: keyScope
                    anchors.fill: parent
                    focus: true

                    function isTextInput(item: Item): bool {
                        for (let a = item; a && a !== keyScope; a = a.parent)
                            if ("cursorPosition" in a) return true;
                        return false;
                    }

                    function deepestAt(item: Item, sx: real, sy: real): Item {
                        for (let i = item.children.length - 1; i >= 0; --i) {
                            const c = item.children[i];
                            if (!c.visible || !c.enabled || c === pressProbe) continue;
                            const p = c.mapFromItem(null, sx, sy);
                            if (p.x >= 0 && p.y >= 0 && p.x < c.width && p.y < c.height)
                                return keyScope.deepestAt(c, sx, sy) ?? c;
                        }
                        return null;
                    }

                    Item {
                        id: keySink
                        focus: true
                    }

                    function restoreFocus(): void {
                        keySink.forceActiveFocus();
                    }

                    Connections {
                        target: GlobalStates
                        function onControlCenterPaneChanged(): void { keyScope.restoreFocus(); }
                    }

                    Keys.onPressed: event => {
                        const f = keyScope.Window.activeFocusItem;
                        const inField = !!f && ("cursorPosition" in f);
                        if (event.key === Qt.Key_Escape) {
                            GlobalStates.closeControlCenter();
                            event.accepted = true;
                        } else if (inField) {
                            event.accepted = false;
                        } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                            surface.cyclePane(-1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Tab) {
                            surface.cyclePane(1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Slash) {
                            contentLoader.item?.focusSearch();
                            event.accepted = true;
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    }

                    Loader {
                        id: contentLoader
                        anchors.fill: parent
                        anchors.margins: 1
                        active: panel.shouldShow

                        sourceComponent: Component {
                            ColumnLayout {
                                id: content
                                spacing: 0

                                readonly property var activePane: root.paneEntry(GlobalStates.controlCenterPane)

                                function focusSearch(): void {
                                    header.focusSearch();
                                }

                                Header {
                                    id: header
                                    Layout.fillWidth: true
                                    label: content.activePane.label
                                    onCloseRequested: GlobalStates.closeControlCenter()
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    spacing: 0

                                    Sidebar {
                                        Layout.fillHeight: true
                                        panes: root.paneRegistry
                                        currentPane: content.activePane.name
                                        onPaneSelected: name => {
                                            GlobalStates.controlCenterPane = name;
                                            keyScope.restoreFocus();
                                        }
                                    }

                                    Loader {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        sourceComponent: content.activePane.component
                                    }
                                }
                            }
                        }
                    }

                    Item {
                        id: pressProbe
                        anchors.fill: parent
                        z: 1000

                        PointHandler {
                            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                            onActiveChanged: {
                                if (!active) return;
                                const sp = point.scenePosition;
                                const hit = keyScope.deepestAt(keyScope, sp.x, sp.y);
                                if (!hit || !keyScope.isTextInput(hit))
                                    keyScope.restoreFocus();
                            }
                        }
                    }

                }
            }

            onShouldShowChanged: {
                if (shouldShow) keyScope.restoreFocus();
            }
        }
    }
}
