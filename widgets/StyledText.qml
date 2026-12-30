import QtQuick
import QtQuick.Controls
import qs.common
import "../common/TypeScale.js" as TS

Text {
    id: root

    property string role: "body"
    property bool caps: false
    property bool tooltipWhenTruncated: true

    property var typeScale: Theme.font
    readonly property string resolvedRole: typeScale.roles[role] !== undefined ? role : "body"
    readonly property var roleMetrics: typeScale.roles[resolvedRole]
    readonly property font roleFont: typeScale.fonts[resolvedRole]

    property bool _completed: false
    onRoleChanged: if (_completed) checkRole()
    Component.onCompleted: { _completed = true; checkRole(); measureNaturalLine(); }
    function checkRole(): void {
        if (typeScale.roles[role] === undefined)
            console.warn("[StyledText] unknown role", role);
    }

    font.family: root.roleFont.family
    font.pixelSize: root.roleFont.pixelSize
    font.weight: root.roleFont.weight
    font.letterSpacing: root.caps
        ? Math.round(TS.CAPS_TRACK_PX * root.typeScale.rem / TS.REM_BASE * 100) / 100
        : root.roleFont.letterSpacing
    font.capitalization: root.caps ? Font.AllUppercase : Font.MixedCase
    readonly property bool _richFlow: root.textFormat === Text.RichText || root.textFormat === Text.MarkdownText
    property FontMetrics _naturalLine: null
    on_RichFlowChanged: measureNaturalLine()
    function measureNaturalLine(): void {
        if (!root._richFlow || root._naturalLine)
            return;
        const metrics = Qt.createQmlObject("import QtQuick; FontMetrics {}", root);
        metrics.font = Qt.binding(() => root.font);
        root._naturalLine = metrics;
    }
    lineHeight: !root._richFlow
        ? root.roleMetrics.lineHeight
        : root._naturalLine ? root.roleMetrics.lineHeight / root._naturalLine.lineSpacing : 1
    lineHeightMode: root._richFlow ? Text.ProportionalHeight : Text.FixedHeight
    color: Colors[root.roleMetrics.color]

    elide: Text.ElideRight
    wrapMode: Text.NoWrap
    maximumLineCount: 1
    verticalAlignment: Text.AlignVCenter

    readonly property Item hoverScope: root.Window.contentItem ?? root
    readonly property bool hoverWanted: root.tooltipWhenTruncated && root.truncated && root.visible

    HoverHandler {
        id: hover
        parent: root.hoverWanted ? root.hoverScope : root
        enabled: root.hoverWanted
        onEnabledChanged: if (!enabled) root.tipShown = false
    }
    Component.onDestruction: hover.parent = root

    readonly property bool pointerInside: hover.enabled && hover.hovered
        && root.containsScenePoint(hover.point.scenePosition)
    onPointerInsideChanged: if (!pointerInside) root.tipShown = false

    function containsScenePoint(sp: point): bool {
        const p = root.mapFromItem(null, sp.x, sp.y);
        if (p.x < 0 || p.y < 0 || p.x >= root.width || p.y >= root.height)
            return false;
        for (let a = root.parent; a; a = a.parent) {
            if (!a.clip) continue;
            const q = a.mapFromItem(null, sp.x, sp.y);
            if (q.x < 0 || q.y < 0 || q.x >= a.width || q.y >= a.height)
                return false;
        }
        return true;
    }

    property bool tipShown: false

    Timer {
        interval: 500
        running: root.pointerInside && !root.tipShown
        onTriggered: root.tipShown = true
    }

    Loader {
        active: root.tipShown
        sourceComponent: ToolTip {
            id: tip
            parent: root
            visible: true
            onClosed: root.tipShown = false
            closePolicy: Popup.NoAutoClose
            text: root.text
            padding: 6
            leftPadding: 8
            rightPadding: 8
            width: Math.min(implicitWidth, 360 + leftPadding + rightPadding)

            contentItem: Text {
                text: tip.text
                textFormat: root.textFormat
                font: Theme.font.fonts.caption
                lineHeight: Theme.font.roles.caption.lineHeight
                lineHeightMode: Text.FixedHeight
                color: Colors[Theme.font.roles.caption.color]
                wrapMode: Text.Wrap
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
