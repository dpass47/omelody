import QtQuick
import QtQuick.Controls

ScrollBar {
    id: root
    required property Flickable flickable
    required property color foregroundColor
    required property color accentColor
    property bool reducedMotion: false
    property var wheelHandler: null

    policy: ScrollBar.AlwaysOn
    visible: flickable.contentHeight > flickable.height + 0.5
    width: 14
    leftPadding: 4
    rightPadding: 4
    onPressedChanged: if (pressed && wheelHandler) wheelHandler.cancel()
    background: Item {}
    contentItem: Rectangle {
        implicitWidth: 6
        radius: width / 2
        color: root.pressed ? root.accentColor : root.foregroundColor
        opacity: root.pressed || root.hovered ? 1 : 0.65
        Behavior on opacity { NumberAnimation { duration: root.reducedMotion ? 0 : 120 } }
        Behavior on color { ColorAnimation { duration: root.reducedMotion ? 0 : 120 } }
    }
}
