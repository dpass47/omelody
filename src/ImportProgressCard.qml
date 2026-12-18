import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: root
    objectName: "importProgressCard"
    required property string status
    required property color foregroundColor
    required property color surfaceColor
    required property color accentColor
    property bool reducedMotion: false

    implicitHeight: content.implicitHeight + 28
    radius: 12
    color: surfaceColor
    border.width: 1
    border.color: Qt.alpha(accentColor, 0.3)
    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Importing audio") + ". " + status

    RowLayout {
        id: content
        anchors.fill: parent
        anchors.margins: 14
        spacing: 14

        Rectangle {
            Layout.preferredWidth: 40
            Layout.preferredHeight: 40
            Layout.alignment: Qt.AlignTop
            radius: 12
            color: Qt.alpha(root.accentColor, 0.16)
            Icon { anchors.centerIn: parent; name: "music"; size: 19; color: root.accentColor }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 6
            Label {
                text: qsTr("Importing audio")
                color: root.foregroundColor
                font.bold: true
                font.pixelSize: 13
                Layout.fillWidth: true
            }
            Label {
                objectName: "importProgressText"
                text: root.status
                color: root.foregroundColor
                font.pixelSize: 12
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
            Rectangle {
                id: progressTrack
                objectName: "importActivityTrack"
                Layout.fillWidth: true
                Layout.preferredHeight: 3
                Layout.topMargin: 3
                radius: 2
                color: Qt.alpha(root.accentColor, 0.18)
                clip: true
                Rectangle {
                    id: activity
                    width: Math.max(12, progressTrack.width * 0.24)
                    height: parent.height
                    radius: 2
                    color: root.accentColor
                    x: 0
                    SequentialAnimation on x {
                        running: root.visible && !root.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { from: 0; to: Math.max(0, progressTrack.width - activity.width); duration: 1200; easing.type: Easing.InOutSine }
                        NumberAnimation { from: Math.max(0, progressTrack.width - activity.width); to: 0; duration: 1200; easing.type: Easing.InOutSine }
                    }
                }
            }
        }
    }
}
