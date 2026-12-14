import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    objectName: "lyricsPane"

    property color borderColor: Qt.alpha(theme.colors.selection, 0.75)
    signal closeRequested()

    color: theme.light ? Qt.darker(theme.background, 1.04) : Qt.lighter(theme.background, 1.12)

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
        anchors.margins: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: qsTr("Lyrics")
                font.pixelSize: 16
                font.bold: true
            }

            Label {
                visible: backend.lyricsModel.hasLyrics
                text: backend.lyricsModel.synced ? qsTr("Synced") : qsTr("Plain")
                font.pixelSize: 10
                font.bold: true
                color: backend.lyricsModel.synced ? theme.accent : theme.colors.muted
            }

            ToolButton {
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                text: "×"
                focusPolicy: Qt.NoFocus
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
                radius: Math.min(4, theme.radius)
                color: lyricRow.active
                       ? Qt.alpha(theme.accent, 0.14)
                       : (lyricHover.hovered && lyricRow.timeSeconds >= 0 ? Qt.alpha(theme.colors.selection, 0.35) : "transparent")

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
                    color: lyricRow.active ? theme.accent : Qt.alpha(theme.foreground, backend.lyricsModel.synced ? 0.65 : 0.9)
                }
            }
        }

        ColumnLayout {
            visible: !backend.lyricsModel.hasLyrics
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            Item { Layout.fillHeight: true }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: qsTr("No lyrics found")
                font.pixelSize: 14
                font.bold: true
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("Place a matching .lrc file beside the track or embed lyrics in its metadata tags.")
                font.pixelSize: 12
                color: theme.colors.muted
            }
            Item { Layout.fillHeight: true }
        }
    }
}
