import QtQuick

QtObject {
    property int hp: 0
    property int boardWidth: 245
    property var cards: []
    property var positions: []
    property var result: []
    signal accepted()
    signal rejected()
    function initialize() {}
}
