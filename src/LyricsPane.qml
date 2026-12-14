import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    objectName: "lyricsPane"

    property color panelColor: theme.light ? Qt.darker(theme.background, 1.04) : Qt.lighter(theme.background, 1.12)
    property color borderColor: Qt.alpha(theme.colors.selection, 0.75)
    property color appAccent: theme.accent
    property color appForeground: theme.foreground
    property color mutedColor: theme.colors.muted
    property color selectionColor: theme.colors.selection

    signal closeRequested()

    color: root.panelColor

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: 1
        color: root.borderColor
    }

    Connections {
        target: backend.lyricsModel
        function onActiveIndexChanged() {
            const idx = backend.lyricsModel.activeIndex
            if (idx >= 0 && idx < lyricsList.count)
                lyricsList.positionViewAtIndex(idx, ListView.Center)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: qsTr("Lyrics")
                font.pixelSize: 15
                font.bold: true
                color: root.appForeground
            }

            Label {
                visible: backend.lyricsModel.hasLyrics
                text: backend.lyricsModel.synced ? qsTr("Synced") : qsTr("Plain")
                font.pixelSize: 10
                font.bold: true
                color: backend.lyricsModel.synced ? root.appAccent : root.mutedColor
            }

            ToolButton {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                focusPolicy: Qt.NoFocus
                contentItem: Item {
                    Icon { anchors.centerIn: parent; name: "close"; size: 15; color: root.mutedColor }
                }
                onClicked: root.closeRequested()
            }
        }

        ListView {
            id: lyricsList
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: backend.lyricsModel
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Rectangle {
                id: lyricRow
                required property int index
                required property double timeSeconds
                required property string text
                required property bool active

                width: ListView.view.width
                height: lyricLabel.implicitHeight + 12
                radius: 6
                color: lyricRow.active
                       ? Qt.alpha(root.appAccent, 0.14)
                       : (lyricHover.hovered && lyricRow.timeSeconds >= 0 ? Qt.alpha(root.selectionColor, 0.35) : "transparent")

                HoverHandler { id: lyricHover }

                MouseArea {
                    anchors.fill: parent
                    enabled: lyricRow.timeSeconds >= 0
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: backend.seekPlayback(lyricRow.timeSeconds)
                }

                Label {
                    id: lyricLabel
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    wrapMode: Text.Wrap
                    text: lyricRow.text
                    font.pixelSize: lyricRow.active ? 15 : 13
                    font.bold: lyricRow.active
                    color: lyricRow.active ? root.appAccent : Qt.alpha(root.appForeground, backend.lyricsModel.synced ? 0.65 : 0.9)
                }
            }
        }

        ColumnLayout {
            visible: !backend.lyricsModel.hasLyrics
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Item { Layout.fillHeight: true }
            Icon {
                Layout.alignment: Qt.AlignHCenter
                name: "lyrics"
                size: 28
                color: Qt.alpha(root.mutedColor, 0.6)
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("No lyrics found")
                font.pixelSize: 14
                font.bold: true
                color: root.appForeground
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("Place a matching .lrc file beside the track or embed lyrics in its metadata tags.")
                font.pixelSize: 12
                color: root.mutedColor
            }
            Item { Layout.fillHeight: true }
        }
    }
}
