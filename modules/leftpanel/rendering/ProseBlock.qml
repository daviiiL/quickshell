pragma ComponentBehavior: Bound

import QtQuick
import "../controls"
import "../PanelActions.js" as Actions
import QtQuick.Controls
import qs.common
import qs.widgets
import "../../../common/Markdown.js" as Markdown

TextEdit {
    id: root

    required property var block
    property string role: "body"
    property bool expanded: false
    property int wrap: TextEdit.Wrap
    property bool ready: false
    readonly property bool canRender: ready && !!style && (wrap === TextEdit.NoWrap || width > 0)
    readonly property var roleMetrics: PanelTheme.chatFont.roles[role] ?? PanelTheme.chatFont.roles.body

    readonly property bool heavy: block.text.length >= 1500 || !!block.cell
    readonly property bool rule: block.kind === "prose" && !block.cell && Markdown.isRule(block.text)
    property string tones: readTones()
    property var style
    Binding on style {
        when: root.visible
        restoreMode: Binding.RestoreNone
        value: root.readStyle()
    }

    function readStyle(): var {
        const tone = root.tones.split(" ");
        const reading = expanded ? PanelTheme.expandedReading : PanelTheme.reading;
        return {
            link: tone[0],
            codeBg: tone[1],
            selectedInk: tone[2],
            quote: tone[3],
            ink: tone[4],
            hair: tone[5],
            prose: GlobalStates.darkMode ? PanelTheme.prose : tone[4],
            hoverLinks: true,
            reading: !block.cell,
            mono: Theme.font.family.mono,
            body: block.cell ? reading.cell : block.kind === "plain" ? roleMetrics : reading.body,
            headings: reading.headings,
            strongWeight: reading.strongWeight,
            listHeight: reading.listHeight,
            gap: reading.gap,
            listOutdent: 18
        };
    }
    readonly property var target: Markdown.urlParts(root.hoveredLink)
    readonly property rect endRect: {
        const metrics = [text, width, implicitHeight];
        return positionToRectangle(length);
    }

    signal typed(var event)

    function asciiHost(host: string): string {
        if (!/[^\x00-\x7f]/.test(host))
            return host;
        try {
            return Markdown.urlParts(new URL("https://" + host + "/").href).host || host;
        } catch (e) {
            return host;
        }
    }

    function targetHead(): string {
        const t = root.target;
        if (!t.safe)
            return t.head;
        return t.scheme === "mailto" ? t.head.slice(0, t.head.length - t.host.length) + root.asciiHost(t.host) : t.scheme + "://" + root.asciiHost(t.host) + t.port;
    }

    function readTones(): string {
        return [Colors.primary, Colors.surfaceContainerHigh, Colors.fgPrimary, Colors.inkDim, Colors.fgSurface, Colors.hairHot].join(" ");
    }

    function retone(): void {
        if (!root.visible) return;
        if (root.heavy)
            settle.restart();
        else
            root.tones = root.readTones();
    }

    onVisibleChanged: {
        if (!ready) return;
        if (visible)
            tones = readTones();
        else
            settle.stop();
    }

    Component.onCompleted: {
        tones = tones;
        ready = true;
    }

    Connections {
        target: root.visible ? Colors : null
        function onPrimaryChanged(): void { Qt.callLater(root.retone); }
        function onSurfaceContainerHighChanged(): void { Qt.callLater(root.retone); }
        function onHairHotChanged(): void { Qt.callLater(root.retone); }
        function onInkDimChanged(): void { Qt.callLater(root.retone); }
        function onFgSurfaceChanged(): void { Qt.callLater(root.retone); }
    }

    Timer {
        id: settle
        interval: 80
        onTriggered: root.tones = root.readTones()
    }

    Binding on font {
        when: root.visible
        restoreMode: Binding.RestoreNone
        value: root.expanded ? PanelTheme.chatFont.readingBody : PanelTheme.chatFont.fonts[root.role] ?? PanelTheme.chatFont.fonts.body
    }
    textFormat: TextEdit.RichText
    text: root.canRender ? Markdown.renderPart(root.block, root.style) : ""
    height: rule ? Theme.ui.mainBarHairWidth : implicitHeight
    clip: rule
    color: !style ? "transparent" : expanded ? style.prose
        : roleMetrics.color === "fgSurface" ? style.ink : Colors[roleMetrics.color]
    selectionColor: style?.link ?? "transparent"
    selectedTextColor: style?.selectedInk ?? "transparent"
    wrapMode: width > 0 ? wrap : TextEdit.NoWrap
    readOnly: true
    selectByMouse: true
    persistentSelection: false
    cursorVisible: false

    onActiveFocusChanged: if (!activeFocus) deselect()
    onTextChanged: {
        const html = block.memo?.out ?? "";
        quote.visible = html.startsWith("<blockquote ");
        hover.hasLinks = html.indexOf("<a ") >= 0;
        if (hover.href) hover.locate();
    }
    onWidthChanged: if (hover.href) hover.locate()

    Rectangle {
        id: quote
        visible: false
        width: 3
        height: parent.height
        radius: 1
        color: visible ? Colors.primary : "transparent"
    }

    Keys.onPressed: event => {
        if (Actions.isSelectionCopy(event, root)) {
            event.accepted = true;
            root.copy();
            return;
        }
        Actions.forwardTyping(event, root)
    }

    HoverHandler {
        id: hover
        property bool hasLinks: false
        enabled: root.visible && hasLinks
        cursorShape: root.hoveredLink ? Qt.PointingHandCursor : Qt.IBeamCursor
        readonly property string href: hovered && root.visible ? root.hoveredLink : ""
        property rect run

        onHrefChanged: if (href) locate()
        onPointChanged: {
            const p = point.position;
            if (href && (p.x < run.x || p.x >= run.right || p.y < run.y || p.y >= run.bottom))
                locate();
        }

        function locate(): void {
            const p = point.position;
            if (!root.visible || root.linkAt(p.x, p.y) !== href) {
                run = Qt.rect(0, 0, 0, 0);
                return;
            }
            const pos = root.positionAt(p.x, p.y);
            let box = root.positionToRectangle(pos);
            if (box.y > p.y && pos > 0)
                box = root.positionToRectangle(pos - 1);
            let left = Math.floor(p.x), right = left;
            for (const step of [3, 1]) {
                while (left >= step && p.x - left < 512 && root.linkAt(left - step, p.y) === href)
                    left -= step;
                while (right + step < root.width && right - p.x < 512 && root.linkAt(right + step, p.y) === href)
                    right += step;
            }
            run = Qt.rect(left, box.y, right + 1 - left, box.height);
        }
    }

    Rectangle {
        visible: hover.href !== ""
        x: hover.run.x
        y: Math.round(hover.run.bottom) - height
        width: hover.run.width
        height: Theme.ui.mainBarHairWidth
        color: visible ? Colors.primary : "transparent"
    }

    Timer {
        id: tipDelay
        interval: 500
        running: root.visible && root.hoveredLink !== ""
    }

    Loader {
        active: root.visible && root.hoveredLink !== "" && !tipDelay.running
        sourceComponent: ToolTip {
            id: tip
            parent: root
            x: Math.max(0, Math.min(hover.point.position.x, root.width - width))
            y: hover.point.position.y + 18
            visible: true
            closePolicy: Popup.NoAutoClose
            padding: 6
            leftPadding: 8
            rightPadding: 8
            width: Math.min(Math.max(tipHead.implicitWidth, tipRest.implicitWidth), 360) + leftPadding + rightPadding

            contentItem: Column {
                StyledText {
                    id: tipHead
                    width: parent.width
                    role: "caption"
                    text: root.targetHead()
                    textFormat: Text.PlainText
                    color: root.target.safe ? Colors.fgSurface : PanelTheme.alert
                    elide: Text.ElideMiddle
                    tooltipWhenTruncated: false
                }

                StyledText {
                    id: tipRest
                    width: parent.width
                    visible: text !== ""
                    role: "caption"
                    text: root.target.rest
                    textFormat: Text.PlainText
                    color: Colors.inkDimmer
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 4
                    tooltipWhenTruncated: false
                }
            }

            background: Rectangle {
                color: Colors.raised
                radius: Theme.ui.radius.sm
                border.width: Theme.ui.mainBarHairWidth
                border.color: Colors.hairHot
            }
        }
    }
}
