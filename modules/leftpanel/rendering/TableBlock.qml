pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.common
import qs.widgets
import "../controls"
import "../../../common/TypeScale.js" as TS

Item {
    id: root

    required property var block
    readonly property var cells: block.columns
    readonly property int inset: TS.scale(14, PanelTheme.chatFont.rem)
    readonly property int rowHeight: PanelTheme.reading.cell.lineHeight
    readonly property int headerHeight: cells[0].lines.length * rowHeight
    readonly property int shift: Math.round((rowHeight - metrics.height) / 2)
    readonly property real naturalWidth: Math.ceil(grid.implicitWidth) + 2 * inset
    readonly property bool wide: flick.contentWidth > flick.width
    property alias scroll: flick.contentX

    signal linkActivated(string link)
    signal typed(var event)

    implicitHeight: flick.height + (wide && flick.ScrollBar.horizontal ? flick.ScrollBar.horizontal.height + 2 : 0)

    FontMetrics {
        id: metrics
        font: PanelTheme.chatFont.fonts.body
    }

    Rectangle {
        width: root.width
        height: root.headerHeight
        radius: 8
        bottomLeftRadius: root.cells[root.cells.length - 1].row ? 0 : radius
        bottomRightRadius: bottomLeftRadius
        color: root.visible ? PanelTheme.tableHeader : "transparent"
    }

    Rectangle {
        width: root.width
        height: flick.height
        radius: 8
        color: "transparent"
        border.color: root.visible ? Colors.hairHot : "transparent"
    }

    Repeater {
        model: root.block.breaks ?? []
        Rectangle {
            required property int modelData
            y: root.headerHeight + modelData * root.rowHeight
            x: 1
            width: root.width - 2
            height: 1
            color: root.visible ? Colors.hair : "transparent"
        }
    }

    Rectangle {
        x: 1
        y: root.headerHeight
        width: root.width - 2
        height: 1
        visible: flick.height > y
        color: root.visible ? Colors.lineOn : "transparent"
    }

    Flickable {
        id: flick
        width: root.width
        height: grid.implicitHeight
        contentWidth: root.naturalWidth
        contentHeight: height
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.HorizontalFlick

        ScrollBar.horizontal: bar.object as StyledScrollBar
        ScrollBar.onHorizontalChanged: if (!flick.ScrollBar.horizontal) flick.cancelFlick()

        Instantiator {
            id: bar
            active: root.visible
            delegate: StyledScrollBar {
                parent: root
                y: root.height - height
                width: flick.width
            }
        }

        GridLayout {
            id: grid
            x: root.inset
            y: -root.shift
            width: Math.max(implicitWidth, flick.width - 2 * root.inset)
            columnSpacing: TS.scale(28, PanelTheme.chatFont.rem)
            rowSpacing: 1

            Repeater {
                id: columns
                model: root.cells.length

                Item {
                    id: cell
                    required property int index
                    readonly property var document: root.block.columns[index]
                    Layout.row: document.row
                    Layout.column: document.col
                    Layout.alignment: Qt.AlignLeft | Qt.AlignTop
                    Layout.fillWidth: true
                    implicitWidth: Math.max(1, Math.ceil(edit.implicitWidth))
                    implicitHeight: edit.implicitHeight

                    ProseBlock {
                        id: edit
                        width: Math.max(1, cell.width)
                        block: cell.document
                        role: cell.document.row ? "body" : "bodyStrong"
                        wrap: TextEdit.NoWrap
                        horizontalAlignment: cell.document.align === "right" ? TextEdit.AlignRight
                            : cell.document.align === "center" ? TextEdit.AlignHCenter : TextEdit.AlignLeft
                        onLinkActivated: link => root.linkActivated(link)
                        onTyped: event => root.typed(event)
                    }
                }
            }
        }
    }
}
