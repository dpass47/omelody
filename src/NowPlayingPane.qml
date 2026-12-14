import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Spotify-inspired Now Playing right-side detail pane.
Rectangle {
    id: root
    objectName: "nowPlayingPane"

    property color panelColor: theme.background
    property color surfaceColor: theme.background
    property color borderColor: Qt.alpha(theme.colors.selection, 0.75)
    property color appAccent: theme.accent
    property color appForeground: theme.foreground
    property color mutedColor: theme.colors.muted

    signal closeRequested()
    signal openLyricsRequested()
    signal openEqRequested()
    signal openInfoRequested(real trackId)

    color: root.panelColor

    Rectangle {
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: 1
        color: root.borderColor
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 18
        spacing: 14

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label {
                Layout.fillWidth: true
                text: qsTr("Now playing")
                font.pixelSize: 15
                font.bold: true
                color: root.appForeground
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

        CoverArt {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(260, root.width - 36)
            artworkUrl: backend.currentArtworkUrl
            accentColor: backend.currentArtworkAccent
            fallbackAccent: root.appAccent
            cornerRadius: 10
            glyphSize: 56
            decodeSize: 400
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            Label {
                Layout.fillWidth: true
                text: backend.hasCurrentTrack ? backend.currentTitle : qsTr("Nothing playing")
                font.pixelSize: 18
                font.bold: true
                color: root.appForeground
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                text: backend.hasCurrentTrack
                      ? (backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist"))
                      : qsTr("Choose a track from your library")
                font.pixelSize: 13
                color: root.mutedColor
                elide: Text.ElideRight
            }
            Label {
                visible: backend.hasCurrentTrack && backend.currentAlbum !== ""
                Layout.fillWidth: true
                text: backend.currentAlbum
                font.pixelSize: 12
                color: Qt.alpha(root.mutedColor, 0.85)
                elide: Text.ElideRight
            }
        }

        // Quick action pills
        RowLayout {
            Layout.fillWidth: true
            visible: backend.hasCurrentTrack
            spacing: 8

            Button {
                id: npInfoBtn
                Layout.fillWidth: true
                focusPolicy: Qt.NoFocus
                Material.roundedScale: theme.radius
                onClicked: root.openInfoRequested(backend.currentTrackId)
                contentItem: RowLayout {
                    spacing: 6
                    Item { Layout.fillWidth: true }
                    Icon { name: "info"; size: 14; color: root.appForeground }
                    Label { text: qsTr("Info"); font.pixelSize: 12; color: root.appForeground }
                    Item { Layout.fillWidth: true }
                }
            }

            Button {
                Layout.fillWidth: true
                focusPolicy: Qt.NoFocus
                Material.roundedScale: theme.radius
                onClicked: root.openLyricsRequested()
                contentItem: RowLayout {
                    spacing: 6
                    Item { Layout.fillWidth: true }
                    Icon { name: "lyrics"; size: 14; color: backend.lyricsModel.hasLyrics ? root.appAccent : root.appForeground }
                    Label { text: qsTr("Lyrics"); font.pixelSize: 12; color: root.appForeground }
                    Item { Layout.fillWidth: true }
                }
            }

            Button {
                Layout.fillWidth: true
                focusPolicy: Qt.NoFocus
                Material.roundedScale: theme.radius
                onClicked: root.openEqRequested()
                contentItem: RowLayout {
                    spacing: 6
                    Item { Layout.fillWidth: true }
                    Icon { name: "eq"; size: 14; color: backend.eqEnabled ? root.appAccent : root.appForeground }
                    Label { text: qsTr("EQ"); font.pixelSize: 12; color: root.appForeground }
                    Item { Layout.fillWidth: true }
                }
            }
        }

        // Up next compact preview card
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: 8
            color: root.surfaceColor
            border.color: root.borderColor

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 8

                Label {
                    text: qsTr("Up next")
                    font.pixelSize: 11
                    font.bold: true
                    font.letterSpacing: 0.8
                    color: root.mutedColor
                }

                ListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: backend.queueModel
                    delegate: Rectangle {
                        id: npQRow
                        required property var queueItemId
                        required property string title
                        required property string artist
                        readonly property bool isCurrent: queueItemId === backend.currentQueueItemId

                        width: ListView.view.width
                        height: 40
                        radius: 6
                        color: isCurrent ? Qt.alpha(root.appAccent, 0.16)
                                         : (npQHover.hovered ? Qt.alpha(root.appForeground, 0.06) : "transparent")

                        HoverHandler { id: npQHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: backend.playQueueItem(npQRow.queueItemId)
                        }

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 1

                            Label {
                                Layout.fillWidth: true
                                text: npQRow.title
                                font.pixelSize: 12
                                font.bold: npQRow.isCurrent
                                color: npQRow.isCurrent ? root.appAccent : root.appForeground
                                elide: Text.ElideRight
                            }
                            Label {
                                Layout.fillWidth: true
                                text: npQRow.artist !== "" ? npQRow.artist : qsTr("Unknown artist")
                                font.pixelSize: 10
                                color: root.mutedColor
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }
}
