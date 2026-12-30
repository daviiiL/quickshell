pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.common
import qs.widgets
import "../controls"

Item {
    id: root

    required property var block
    readonly property var cells: block.columns
    readonly property int inset: 12
    readonly property int rowHeight: PanelTheme.reading.cell.lineHeight
    readonly property int headerHeight: cells[0].lines.length * rowHeight + 6
    readonly property real naturalWidth: Math.ceil(grid.implicitWidth) + 2 * inset
    readonly property bool wide: flick.contentWidth > flick.width
    property alias scroll: flick.contentX

    signal linkActivated(string link)
    signal typed(string text)

    implicitHeight: flick.height + (wide && flick.ScrollBar.horizontal ? flick.ScrollBar.horizontal.height + 2 : 0)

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
            y: root.headerHeight + 3 + modelData * root.rowHeight
            x: 1
            width: root.width - 2
            height: 1
            color: root.visible ? Colors.hair : "transparent"
        }
    }

    Rectangle {
        y: root.headerHeight
        width: root.width
        height: 1
        visible: flick.height > y
        color: root.visible ? Colors.hairHot : "transparent"
    }

    Flickable {
        id: flick
        width: root.width
        height: grid.implicitHeight + 6
        contentWidth: root.naturalWidth
        contentHeight: grid.implicitHeight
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
            y: 3
            width: Math.max(implicitWidth, flick.width - 2 * root.inset)
            columnSpacing: 24
            rowSpacing: 6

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
                    implicitWidth: Math.max(1, Math.ceil(edit.implicitWidth))
                    implicitHeight: edit.implicitHeight

                    ProseBlock {
                        id: edit
                        width: Math.max(1, cell.width)
                        block: cell.document
                        role: cell.document.row ? "body" : "bodyStrong"
                        wrap: TextEdit.NoWrap
                        onLinkActivated: link => root.linkActivated(link)
                        onTyped: text => root.typed(text)
                    }
                }
            }
        }
    }
}
