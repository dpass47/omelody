import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

Rectangle {
    id: root

    property var covers: []
    property real cornerRadius: Math.min(4, theme.radius)

    radius: cornerRadius
    clip: true
    color: theme.light ? Qt.darker(theme.background, 1.08) : Qt.lighter(theme.background, 1.35)
    border.color: Qt.alpha(theme.accent, 0.32)
    border.width: 1

    Label {
        anchors.centerIn: parent
        visible: !root.covers || root.covers.length === 0
        text: "☷"
        font.pixelSize: Math.max(14, root.width * 0.34)
        color: theme.accent
    }

    Image {
        anchors.fill: parent
        visible: root.covers && root.covers.length === 1
        source: root.covers && root.covers.length === 1 ? root.covers[0] : ""
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 160
        sourceSize.height: 160
    }

    Grid {
        anchors.fill: parent
        visible: root.covers && root.covers.length >= 2
        columns: 2
        rows: 2

        Repeater {
            model: 4
            delegate: Image {
                required property int index
                width: root.width / 2
                height: root.height / 2
                asynchronous: true
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 96
                sourceSize.height: 96
                source: root.covers && root.covers.length >= 2
                        ? root.covers[index % root.covers.length]
                        : ""
            }
        }
    }
}
