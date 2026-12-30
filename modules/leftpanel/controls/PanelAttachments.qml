pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import qs.common
import qs.services
import qs.widgets

ListView {
    id: root

    property var files: []
    property bool tabChain: true
    property color surface: Colors.raised
    readonly property int tagHeight: Math.max(28, Theme.font.roles.caption.lineHeight + 12)
    readonly property int nameMax: count
        ? Math.max(56, Math.min(160, Math.floor((width - (count - 1) * 6) / count) - 65)) : 160
    signal removed(int index)

    function focusedIndex(): int {
        for (const item of contentItem.children) {
            if (item.activeFocus && item.intent === "removeFile") return item.index;
        }
        return -1;
    }

    function go(index: int, reason: int): bool {
        if (index < 0 || index >= count) return false;
        positionViewAtIndex(index, ListView.Contain);
        const tag = itemAtIndex(index);
        if (tag) tag.forceActiveFocus(reason);
        return !!tag;
    }

    function shownName(file: var, label: string): string {
        const name = typeof file?.name === "string" ? file.name : "";
        return name && !file.owned && !/^data:/i.test(file.uri || "") ? name : label.replace(/^\[|\]$/g, "");
    }

    function filePath(file: var): string {
        const uri = typeof file?.uri === "string" ? file.uri : "";
        return /^file:\/\//i.test(uri) ? decodeURIComponent(uri.replace(/^file:\/\//i, "")) : "";
    }

    function shownPath(file: var): string {
        const path = filePath(file), home = Opencode.home;
        if (!path) return "Pasted image";
        return home && (path === home || path.startsWith(home + "/")) ? "~" + path.slice(home.length) : path;
    }

    function copyPath(file: var): void {
        const path = filePath(file);
        if (path) Opencode.copyText(path);
        else Opencode.toast("Pasted image has no file path");
    }

    height: count ? 32 : 0
    orientation: ListView.Horizontal
    spacing: 6
    clip: true
    delegate: Rectangle {
        id: tag

        required property int index
        required property string modelData
        readonly property string intent: "removeFile"
        readonly property bool picture: modelData.startsWith("[Image")
        readonly property string name: root.shownName(root.files[index], modelData)
        readonly property bool removeHovered: enabled && area.containsMouse
        readonly property bool removeDown: enabled && ((area.pressed && area.containsMouse) || keyDown !== 0)
        property int keyDown: 0

        function remove(): void {
            if (enabled && visible) root.removed(index);
        }

        width: 65 + label.width
        height: root.tagHeight
        radius: Theme.ui.radius.sm
        color: "transparent"
        border.width: activeFocus ? 2 : Theme.ui.mainBarHairWidth
        border.color: activeFocus ? PanelTheme.primary : enabled ? Colors.hairHot : Colors.hair
        activeFocusOnTab: root.tabChain && (enabled || activeFocus)
        Accessible.role: Accessible.Button
        Accessible.name: "Remove " + modelData + ": " + (root.files[index]?.name || "")
        Accessible.description: root.filePath(root.files[index]) ? "Click to copy path" : ""
        Accessible.onPressAction: remove()
        onActiveFocusChanged: {
            if (activeFocus) root.positionViewAtIndex(index, ListView.Contain);
            else keyDown = 0;
        }
        onEnabledChanged: if (!enabled) keyDown = 0
        Keys.onPressed: event => {
            if (![Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) return;
            if (enabled && !event.isAutoRepeat) keyDown = event.key;
            event.accepted = true;
        }
        Keys.onReleased: event => {
            if (event.isAutoRepeat || keyDown !== event.key) return;
            keyDown = 0;
            event.accepted = true;
            remove();
        }

        HoverHandler { id: hover }

        ToolTip {
            id: tip
            visible: hover.hovered
            delay: 500
            text: root.shownPath(root.files[tag.index])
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

        MaterialSymbol {
            objectName: "tagIcon"
            x: 7
            anchors.verticalCenter: parent.verticalCenter
            width: Theme.font.icons.sm
            horizontalAlignment: Text.AlignHCenter
            icon: tag.picture ? "image" : "draft"
            iconRole: "sm"
            fontColor: tag.enabled ? Colors.inkDimmer : PanelTheme.muted
        }

        StyledText {
            id: label
            objectName: "tagName"
            x: 7 + Theme.font.icons.sm + 6
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Math.ceil(implicitWidth), root.nameMax)
            role: "caption"
            textFormat: Text.PlainText
            text: tag.name
            elide: Text.ElideMiddle
            color: tag.enabled ? Colors.inkDim : PanelTheme.muted
            tooltipWhenTruncated: false
        }

        MouseArea {
            objectName: "tagBody"
            anchors.left: parent.left
            anchors.right: area.left
            height: parent.height
            enabled: tag.enabled
            cursorShape: tag.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.copyPath(root.files[tag.index])
        }

        MouseArea {
            id: area
            objectName: "tagRemove"
            anchors.right: parent.right
            width: 28
            height: parent.height
            enabled: tag.enabled
            hoverEnabled: true
            cursorShape: tag.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            Accessible.role: Accessible.Button
            Accessible.name: "Remove " + tag.name
            Accessible.onPressAction: tag.remove()
            onClicked: tag.remove()

            Rectangle {
                objectName: "tagTint"
                anchors.fill: parent
                anchors.margins: tag.border.width
                anchors.leftMargin: 0
                topRightRadius: Math.max(0, tag.radius - tag.border.width)
                bottomRightRadius: topRightRadius
                color: Qt.alpha(PanelTheme.alert, tag.removeDown ? 0.22 : tag.removeHovered ? 0.12 : 0)
            }

            Rectangle {
                objectName: "tagLine"
                y: tag.border.width
                width: Theme.ui.mainBarHairWidth
                height: parent.height - 2 * tag.border.width
                color: tag.activeFocus ? PanelTheme.primary : tag.enabled ? Colors.hairHot : Colors.hair
            }

            MaterialSymbol {
                objectName: "tagGlyph"
                anchors.centerIn: parent
                icon: "close"
                iconRole: "sm"
                fontColor: !tag.enabled ? PanelTheme.muted
                    : tag.removeHovered || (area.pressed && area.containsMouse) ? PanelTheme.alert
                    : tag.activeFocus ? Colors.fgSurface : Colors.inkDim
            }
        }
    }

    WheelHandler {
        enabled: root.contentWidth > root.width
        acceptedDevices: PointerDevice.Mouse
        onWheel: event => {
            const to = root.contentX - (event.angleDelta.y || event.angleDelta.x) / 2;
            root.contentX = Math.max(root.originX, Math.min(root.originX + root.contentWidth - root.width, to));
        }
    }

    Rectangle {
        objectName: "fadeStart"
        parent: root
        z: 2
        width: 22
        height: root.tagHeight
        visible: root.count > 0 && !root.atXBeginning
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: root.surface }
            GradientStop { position: 1; color: Qt.alpha(root.surface, 0) }
        }
    }

    Rectangle {
        objectName: "fadeEnd"
        parent: root
        z: 2
        anchors.right: parent.right
        width: 22
        height: root.tagHeight
        visible: root.count > 0 && !root.atXEnd
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: Qt.alpha(root.surface, 0) }
            GradientStop { position: 1; color: root.surface }
        }
    }
}
