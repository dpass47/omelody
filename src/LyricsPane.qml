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
    property color appAccentForeground: theme.accentForeground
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
            if (idx < 0 || idx >= lyricsList.count)
                return
            const item = lyricsList.itemAtIndex(idx)
            if (item && !backend.reducedMotion) {
                const desiredY = item.y + item.height / 2 - lyricsList.height / 2
                lyricsScroll.scrollTo(desiredY, 340)
            } else {
                lyricsScroll.cancel()
                lyricsList.positionViewAtIndex(idx, ListView.Center)
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 12

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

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

            SleekIconButton {
                id: fetchLyricsHeaderBtn
                visible: backend.hasCurrentTrack
                enabled: !backend.fetchingLyrics
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                iconName: "refresh"
                iconSize: 13
                tooltipText: qsTr("Fetch synced lyrics")
                accentColor: root.appAccent
                foregroundColor: root.appAccent
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: backend.fetchLyricsForCurrentTrack()
            }

            SleekIconButton {
                Layout.preferredWidth: 26
                Layout.preferredHeight: 26
                iconName: "close"
                iconSize: 14
                accentColor: root.appAccent
                foregroundColor: root.appForeground
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: root.closeRequested()
            }
        }

        ListView {
            id: lyricsList
            visible: backend.lyricsModel.hasLyrics
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            model: backend.lyricsModel
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            SmoothWheelScroll {
                id: lyricsScroll
                flickable: lyricsList
                stepSize: 108
                duration: 260
                reducedMotion: backend.reducedMotion
            }

            delegate: Rectangle {
                id: lyricRow
                required property int index
                required property double timeSeconds
                required property string text
                required property bool active

                width: ListView.view.width
                height: lyricLabel.implicitHeight + 14
                radius: 8
                color: lyricRow.active
                       ? Qt.alpha(root.appAccent, 0.16)
                       : (lyricHover.hovered && lyricRow.timeSeconds >= 0 ? Qt.alpha(root.selectionColor, 0.4) : "transparent")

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
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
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
            spacing: 10

            Item { Layout.fillHeight: true }
            Icon {
                Layout.alignment: Qt.AlignHCenter
                name: "lyrics"
                size: 30
                color: Qt.alpha(root.mutedColor, 0.6)
            }
            Label {
                Layout.alignment: Qt.AlignHCenter
                text: backend.fetchingLyrics ? qsTr("Searching for lyrics…") : qsTr("No lyrics loaded yet")
                font.pixelSize: 14
                font.bold: true
                color: root.appForeground
            }
            Label {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: qsTr("Fetch timestamped live lyrics from LRCLIB, or place a matching .lrc file beside the track.")
                font.pixelSize: 12
                color: root.mutedColor
            }
            SleekButton {
                id: fetchLyricsEmptyBtn
                visible: backend.hasCurrentTrack
                enabled: !backend.fetchingLyrics
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: 4
                variant: "primary"
                text: backend.fetchingLyrics ? qsTr("Fetching…") : qsTr("Fetch synced lyrics")
                implicitHeight: 32
                cornerRadius: 16
                fontSize: 12
                horizontalPadding: 14
                accentColor: root.appAccent
                accentForeground: root.appAccentForeground
                foregroundColor: root.appForeground
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: backend.fetchLyricsForCurrentTrack()
            }
            Item { Layout.fillHeight: true }
        }
    }
}
