import QtQuick
import QtQuick.Controls

Rectangle {
    id: root

    property string artworkUrl: ""
    property string accentColor: ""
    property color fallbackAccent: theme.accent
    property real cornerRadius: Math.min(4, theme.radius)
    property int glyphSize: 16
    property int decodeSize: 128

    radius: cornerRadius
    clip: true
    color: {
        if (accentColor !== "")
            return Qt.darker(accentColor, 1.8)
        return theme.light ? Qt.darker(theme.background, 1.08) : Qt.lighter(theme.background, 1.35)
    }
    border.color: Qt.alpha(accentColor !== "" ? accentColor : fallbackAccent, 0.32)
    border.width: 1

    Label {
        anchors.centerIn: parent
        visible: coverImage.status !== Image.Ready
        text: "♪"
        font.pixelSize: root.glyphSize
        color: root.accentColor !== "" ? root.accentColor : root.fallbackAccent
    }

    Image {
        id: coverImage
        anchors.fill: parent
        source: root.artworkUrl
        asynchronous: true
        cache: true
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: root.decodeSize
        sourceSize.height: root.decodeSize
        visible: status === Image.Ready
    }
}
