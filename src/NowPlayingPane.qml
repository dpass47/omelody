import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Spotify-inspired Now Playing right-side detail pane.
Rectangle {
    id: root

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
    signal contextMenuRequested()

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

        CoverArt {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(260, root.width - 36)
            artworkUrl: backend.currentArtworkUrl
            accentColor: backend.currentArtworkAccent
            fallbackAccent: root.appAccent
            cornerRadius: 10
            glyphSize: 56
            decodeSize: 400
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onClicked: root.contextMenuRequested()
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 3

            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    text: backend.hasCurrentTrack ? backend.currentTitle : qsTr("Nothing playing")
                    font.pixelSize: 18
                    font.bold: true
                    color: root.appForeground
                    elide: Text.ElideRight
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: root.contextMenuRequested()
                    }
                }
                SleekIconButton {
                    objectName: "nowPlayingFavoriteButton"
                    Layout.preferredWidth: 32
                    Layout.preferredHeight: 32
                    enabled: backend.currentTrackInLibrary
                    focusPolicy: Qt.TabFocus
                    iconName: backend.currentTrackFavorite ? "heart-filled" : "heart"
                    active: backend.currentTrackFavorite
                    tooltipText: active ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                    Accessible.name: tooltipText
                    accentColor: root.appAccent
                    foregroundColor: root.appForeground
                    mutedColor: root.mutedColor
                    reducedMotion: backend.reducedMotion
                    onClicked: backend.toggleFavorite(backend.currentTrackId)
                }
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

            // Lossless / Codec / Bitrate signal badge
            Rectangle {
                visible: backend.hasCurrentTrack && backend.currentAudioBadge !== ""
                Layout.topMargin: 4
                implicitWidth: npBadgeRow.implicitWidth + 14
                implicitHeight: 22
                radius: 11
                color: backend.currentIsLossless
                       ? Qt.alpha(root.appAccent, 0.16)
                       : Qt.alpha(root.appForeground, 0.07)
                border.color: backend.currentIsLossless
                              ? Qt.alpha(root.appAccent, 0.42)
                              : Qt.alpha(root.appForeground, 0.12)

                Row {
                    id: npBadgeRow
                    anchors.centerIn: parent
                    spacing: 5

                    Rectangle {
                        visible: backend.currentIsLossless
                        anchors.verticalCenter: parent.verticalCenter
                        width: 6
                        height: 6
                        radius: 3
                        color: root.appAccent
                    }

                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: backend.currentAudioBadge
                        font.pixelSize: 10
                        font.bold: true
                        color: backend.currentIsLossless ? root.appAccent : root.mutedColor
                    }
                }
            }
        }

        // Quick action pills
        RowLayout {
            Layout.fillWidth: true
            visible: backend.hasCurrentTrack
            spacing: 6

            SleekButton {
                id: npInfoBtn
                Layout.fillWidth: true
                variant: "subtle"
                iconName: "info"
                iconSize: 13
                text: qsTr("Info")
                implicitHeight: 30
                cornerRadius: 15
                fontSize: 11
                horizontalPadding: 8
                accentColor: root.appAccent
                foregroundColor: root.appForeground
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: root.openInfoRequested(backend.currentTrackId)
            }

            SleekButton {
                Layout.fillWidth: true
                variant: "subtle"
                iconName: "lyrics"
                iconSize: 13
                useCustomIconColor: backend.lyricsModel.hasLyrics
                iconColor: root.appAccent
                text: qsTr("Lyrics")
                implicitHeight: 30
                cornerRadius: 15
                fontSize: 11
                horizontalPadding: 8
                accentColor: root.appAccent
                foregroundColor: root.appForeground
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: root.openLyricsRequested()
            }

            SleekButton {
                Layout.fillWidth: true
                variant: "subtle"
                iconName: "eq"
                iconSize: 13
                useCustomIconColor: backend.eqEnabled
                iconColor: root.appAccent
                text: qsTr("EQ")
                implicitHeight: 30
                cornerRadius: 15
                fontSize: 11
                horizontalPadding: 8
                accentColor: root.appAccent
                foregroundColor: root.appForeground
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: root.openEqRequested()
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
                    id: npQueueList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    boundsBehavior: Flickable.StopAtBounds
                    model: backend.queueModel

                    Connections {
                        target: backend
                        function onPlaybackChanged() {
                            if (root.visible && backend.currentQueueIndex >= 0 && backend.currentQueueIndex < npQueueList.count)
                                npQueueList.positionViewAtIndex(backend.currentQueueIndex, ListView.Beginning)
                        }
                    }

                    SmoothWheelScroll {
                        flickable: npQueueList
                        stepSize: 196
                        duration: 165
                        reducedMotion: backend.reducedMotion
                    }
                    delegate: Rectangle {
                        id: npQRow
                        required property int index
                        required property var queueItemId
                        required property string title
                        required property string artist
                        readonly property bool isCurrent: queueItemId === backend.currentQueueItemId
                        readonly property bool isPlayed: backend.currentQueueIndex >= 0 && index < backend.currentQueueIndex

                        width: ListView.view.width
                        height: 40
                        radius: 6
                        opacity: isPlayed ? 0.48 : 1.0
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
