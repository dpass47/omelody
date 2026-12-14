import QtQuick

Rectangle {
    id: root

    property var covers: []
    property color appAccent: theme.accent
    property real cornerRadius: 6

    radius: cornerRadius
    clip: true
    color: theme.light ? Qt.darker(theme.background, 1.08) : Qt.lighter(theme.background, 1.35)
    border.color: Qt.alpha(root.appAccent, 0.30)
    border.width: 1

    Icon {
        anchors.centerIn: parent
        visible: !root.covers || root.covers.length === 0
        name: "playlist"
        size: Math.max(16, root.width * 0.36)
        color: root.appAccent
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
