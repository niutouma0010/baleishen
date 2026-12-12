import QtQuick
import QtQuick.Controls
import Fk
import LunarLtk.Pages.Popups

GraphicsBox {
    id: root
    required property var dataModel
    property var placements: []
    property int topLayer: 0
    readonly property url cardBack: SkinBank.searchBuiltinPic("/image/card/", "card-back")
    readonly property real availableHeight: parent?.roomArea?.height ?? parent?.height ?? 520
    readonly property int columns: Math.max(1, Math.min(dataModel.cards.length,
        Math.floor((width - 24) / 48)))
    readonly property real handCardWidth: Math.min(66, (width - 24) / columns - 6)
    readonly property real handCardHeight: Math.round(handCardWidth * 1.28)

    width: Math.min((parent?.width ?? 800) * 0.92, 760)
    height: field.height + hand.height + 108
    title.text: "拖动手牌遮盖武将牌和勾玉"

    function place(index, x, y) {
        const copy = placements.slice()
        copy[index] = [Math.round(Math.max(0, Math.min(dataModel.boardWidth - 92, x))),
                       Math.round(Math.max(0, Math.min(26, y))), ++topLayer]
        placements = copy
    }

    Component.onCompleted: {
        placements = dataModel.positions.slice()
        for (const row of placements)
            if (row)
                topLayer = Math.max(topLayer, row[2])
    }

    Item {
        id: field
        anchors.top: parent.top
        anchors.topMargin: root.title.height + 8
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(root.width - 24, 315, root.dataModel.boardWidth * 1.05,
                        Math.max(140, root.availableHeight * 0.37) * root.dataModel.boardWidth / 144)
        height: unit * 144
        readonly property real unit: width / root.dataModel.boardWidth
        clip: true

        Rectangle {
            anchors.fill: parent
            color: "#18191c"
            radius: 4
        }

        Item {
            width: (root.dataModel.hp === 0 ? 99 : root.dataModel.hp > 5 ? 227 : 245) * field.unit
            height: 130 * field.unit
            clip: true
            Image {
                width: 245 * field.unit
                height: parent.height
                source: "images/hp" + Math.max(1, Math.min(5, root.dataModel.hp)) + ".png"
            }
        }

        Repeater {
            model: Math.max(0, root.dataModel.hp - 5)
            Rectangle {
                required property int index
                x: (215 + index * 23) * field.unit
                y: 53 * field.unit
                width: 20 * field.unit
                height: width
                radius: width / 2
                color: "#cba75c"
                border.color: "#f6d690"
            }
        }

        Repeater {
            model: root.dataModel.cards
            Image {
                id: placed
                required property int index
                required property var modelData
                readonly property var row: root.placements[index]
                visible: !!row && !modelData.revealed
                source: root.cardBack
                x: row ? row[0] * field.unit : 0
                y: row ? row[1] * field.unit : 0
                z: row ? row[2] : 0
                width: 92 * field.unit
                height: 118 * field.unit

                MouseArea {
                    anchors.fill: parent
                    property point grip
                    onPressed: mouse => {
                        grip = Qt.point(mouse.x, mouse.y)
                        root.place(placed.index, placed.row[0], placed.row[1])
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return
                        const point = mapToItem(field, mouse.x, mouse.y)
                        root.place(placed.index, (point.x - grip.x) / field.unit,
                                   (point.y - grip.y) / field.unit)
                    }
                }
            }
        }
    }

    Flickable {
        id: hand
        anchors.top: field.bottom
        anchors.topMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.width - 24
        height: Math.min(grid.height, Math.max(root.handCardHeight, root.availableHeight * 0.36))
        contentWidth: width
        contentHeight: grid.height
        clip: true
        ScrollBar.vertical: ScrollBar {}

        Grid {
            id: grid
            anchors.horizontalCenter: parent.horizontalCenter
            columns: root.columns
            spacing: 6

            Repeater {
                model: root.dataModel.cards
                delegate: Rectangle {
                    id: handCard
                    required property int index
                    required property var modelData
                    width: root.handCardWidth
                    height: root.handCardHeight
                    radius: 4
                    clip: true
                    color: "#252525"

                    Image {
                        anchors.fill: parent
                        source: SkinBank.getCardPicture(handCard.modelData.name)
                        fillMode: Image.PreserveAspectCrop
                    }

                    Text {
                        anchors.top: parent.top
                        anchors.left: parent.left
                        anchors.margins: 3
                        text: ({ spade: "♠", heart: "♥", club: "♣", diamond: "♦" }[handCard.modelData.suit] ?? "")
                            + handCard.modelData.number
                        color: "white"
                        style: Text.Outline
                        styleColor: "#222222"
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 19
                        color: "#d91b1b1b"
                        Text {
                            anchors.fill: parent
                            color: "white"
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            elide: Text.ElideRight
                            font.pixelSize: 10
                            text: handCard.modelData.revealed ? "已翻开" : handCard.modelData.label
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: !handCard.modelData.revealed
                        preventStealing: true
                        onPositionChanged: mouse => {
                            if (!pressed) return
                            const point = mapToItem(root, mouse.x, mouse.y)
                            preview.x = point.x - preview.width / 2
                            preview.y = point.y - preview.height / 2
                            preview.visible = true
                        }
                        onReleased: mouse => {
                            const point = mapToItem(field, mouse.x, mouse.y)
                            if (preview.visible && point.x >= 0 && point.x <= field.width
                                    && point.y >= 0 && point.y <= field.height) {
                                root.place(handCard.index, point.x / field.unit - 46,
                                           point.y / field.unit - 59)
                            }
                            preview.visible = false
                        }
                        onCanceled: preview.visible = false
                    }
                }
            }
        }
    }

    Image {
        id: preview
        z: 1000
        visible: false
        width: 92 * field.unit
        height: 118 * field.unit
        source: root.cardBack
    }

    Button {
        anchors.top: hand.bottom
        anchors.topMargin: 8
        anchors.horizontalCenter: parent.horizontalCenter
        text: "确认"
        onClicked: {
            root.dataModel.result = root.placements
            root.dataModel.accepted()
        }
    }
}
