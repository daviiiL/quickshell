pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.common
import qs.services
import qs.widgets
import qs.modules.leftpanel
import "leftpanel/DockLogic.js" as Dock

Scope {
    id: scope
    property var draft: null

    readonly property int gripWidth: 14
    property int preferredWidth: Theme.ui.aiPanelWidth
    property int settledWidth: Theme.ui.aiPanelWidth
    readonly property int screenWidth: dock?.modelData.width ?? 0
    readonly property bool reserving: Dock.reserves(Opencode.dockPinned, Opencode.detached, screenWidth, Theme.ui.aiPanelWidth)
    readonly property int maxWidth: Dock.maxWidth(reserving, screenWidth, Theme.ui.aiPanelWidth)
    readonly property int panelWidth: Math.min(preferredWidth, maxWidth)
    readonly property int reservedWidth: Math.min(settledWidth, maxWidth)
    readonly property int zone: Dock.zone(reserving, !!host, reservedWidth)

    readonly property Item host: !GlobalStates.leftPanelOpen ? null
        : Opencode.detached ? floatingHost : dock?.host ?? null

    readonly property var dock: {
        const name = SystemNiri.focusedOutput;
        const windows = docks.instances;
        for (const win of windows)
            if (win.modelData.name === name)
                return win;
        return windows[0] ?? null;
    }

    IpcHandler {
        target: "leftpanel"

        function toggle(): void {
            GlobalStates.leftPanelOpen = !GlobalStates.leftPanelOpen;
        }

        function open(): void {
            GlobalStates.leftPanelOpen = true;
            if (Opencode.detached && floating.minimized)
                floating.minimized = false;
        }

        function close(): void {
            GlobalStates.leftPanelOpen = false;
        }

        function detach(): void {
            Opencode.setDetached(true);
        }

        function dock(): void {
            Opencode.setDetached(false);
        }

        function pin(): void {
            Opencode.setDockPinned(true);
        }

        function unpin(): void {
            Opencode.setDockPinned(false);
        }
    }

    Variants {
        id: docks
        model: Quickshell.screens

        PanelWindow {
            id: root
            required property var modelData
            readonly property Item host: dockHost
            screen: modelData

            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "quickshell:leftpanel"
            WlrLayershell.keyboardFocus: root.visible ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

            anchors {
                top: true
                bottom: true
                left: true
            }

            readonly property int shadowRoom: 60
            implicitWidth: Math.min(modelData.width, scope.panelWidth + shadowRoom)
            mask: Region { item: maskArea }
            exclusiveZone: visible ? scope.zone : 0
            visible: scope.host === dockHost

            color: "transparent"

            Item {
                id: maskArea
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: scope.panelWidth
            }

            PopupSurface {
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                width: maskArea.width
                dockedEdge: "left"

                transform: Translate {
                    NumberAnimation on x {
                        running: root.visible
                        from: -root.implicitWidth
                        to: 0
                        duration: Theme.anim.durations.sm
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.anim.curves.standard
                    }
                }

                Item {
                    id: dockHost
                    anchors.fill: parent
                    anchors.rightMargin: Theme.ui.mainBarHairWidth
                }
            }
        }
    }

    FloatingWindow {
        id: floating
        title: "OpenCode"
        implicitWidth: Theme.ui.aiPanelWidth
        implicitHeight: 900
        minimumSize: Qt.size(560, 480)
        color: "transparent"
        readonly property bool requested: scope.host === floatingHost
        visible: requested
        onRequestedChanged: if (requested && minimized) minimized = false
        onClosed: if (Opencode.detached) GlobalStates.leftPanelOpen = false

        PopupSurface {
            anchors.fill: parent
            floating: false

            Item {
                id: floatingHost
                anchors.fill: parent
                anchors.margins: Theme.ui.mainBarHairWidth
            }
        }
    }

    Binding {
        target: Opencode
        property: "panelVisible"
        value: floating.requested ? !floating.minimized : !!scope.host
    }

    FocusScope {
        parent: scope.host
        anchors.fill: parent
        focus: true
        onParentChanged: if (parent) forceActiveFocus()
        Keys.onEscapePressed: GlobalStates.leftPanelOpen = false

        OpencodePanel {
            draft: scope.draft
            anchors.fill: parent
            onCloseRequested: GlobalStates.leftPanelOpen = false
        }

        MouseArea {
            objectName: "dockResize"
            visible: !!scope.host
            anchors.right: parent.right
            height: parent.height
            width: scope.gripWidth
            cursorShape: Qt.SizeHorCursor
            hoverEnabled: true
            preventStealing: true
            property real offset: 0
            onPressed: mouse => {
                if (Opencode.detached)
                    Window.window.startSystemResize(Qt.RightEdge);
                else
                    offset = x + mouse.x - scope.panelWidth;
            }
            onPositionChanged: mouse => {
                if (pressed && !Opencode.detached)
                    scope.preferredWidth = Math.round(Math.max(Theme.ui.aiPanelWidth,
                        Math.min(scope.maxWidth, x + mouse.x - offset)));
            }
            onReleased: scope.settledWidth = scope.preferredWidth
            onCanceled: scope.settledWidth = scope.preferredWidth

            Rectangle {
                readonly property real scaleFactor: Screen.devicePixelRatio || 1
                x: Math.round((parent.width - width) * scaleFactor / 2) / scaleFactor
                y: Math.round((parent.height - height) * scaleFactor / 2) / scaleFactor
                width: Math.round(4 * scaleFactor) / scaleFactor
                height: Math.round(64 * scaleFactor) / scaleFactor
                radius: width / 2
                color: parent.pressed ? Colors.inkDim : parent.containsMouse ? Colors.inkDimmer : Colors.inkFaint
            }
        }
    }
}
