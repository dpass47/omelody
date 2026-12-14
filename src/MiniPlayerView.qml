import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    objectName: "miniPlayerView"

    signal expandRequested()

    color: theme.background

    function formatTime(seconds) {
        if (seconds === undefined || seconds === null || seconds < 0 || isNaN(seconds))
            return "—:—"
        const total = Math.floor(seconds)
        const mins = Math.floor(total / 60)
        const secs = total % 60
        return mins + ":" + (secs < 10 ? "0" + secs : "" + secs)
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 14
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            CoverArt {
                Layout.preferredWidth: 78
                Layout.preferredHeight: 78
                artworkUrl: backend.currentArtworkUrl
                accentColor: backend.currentArtworkAccent
                glyphSize: 28
                decodeSize: 160
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Label {
                        Layout.fillWidth: true
                        text: backend.hasCurrentTrack ? backend.currentTitle : qsTr("Nothing playing")
                        font.pixelSize: 14
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    ToolButton {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        text: "⤢"
                        focusPolicy: Qt.NoFocus
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Exit mini-player")
                        onClicked: root.expandRequested()
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: backend.hasCurrentTrack
                          ? (backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist"))
                          : qsTr("Choose a track from your library")
                    font.pixelSize: 11
                    color: theme.colors.muted
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    ToolButton {
                        id: miniShuffle
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        text: "⇄"
                        focusPolicy: Qt.NoFocus
                        contentItem: Label {
                            text: miniShuffle.text
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            color: backend.shuffle ? theme.accent : theme.colors.muted
                            font.pixelSize: 12
                        }
                        onClicked: backend.toggleShuffle()
                    }

                    ToolButton {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        text: "◀"
                        enabled: backend.hasCurrentTrack
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.previousTrack()
                    }

                    Button {
                        id: miniPlayBtn
                        implicitWidth: 34
                        implicitHeight: 34
                        Layout.minimumWidth: 34
                        Layout.preferredWidth: 34
                        Layout.maximumWidth: 34
                        Layout.preferredHeight: 34
                        topInset: 0
                        bottomInset: 0
                        leftInset: 0
                        rightInset: 0
                        padding: 0
                        leftPadding: 0
                        rightPadding: 0
                        topPadding: 0
                        bottomPadding: 0
                        highlighted: true
                        enabled: backend.hasCurrentTrack || backend.totalTrackCount > 0
                        focusPolicy: Qt.NoFocus
                        background: Rectangle {
                            radius: 17
                            color: miniPlayBtn.enabled ? theme.accent : theme.colors.selection
                        }
                        contentItem: Label {
                            text: backend.playing ? "Ⅱ" : "▶"
                            color: miniPlayBtn.enabled ? theme.accentForeground : theme.colors.muted
                            font.pixelSize: 12
                            font.bold: true
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }
                        onClicked: backend.togglePlayback()
                    }

                    ToolButton {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        text: "▶"
                        enabled: backend.hasCurrentTrack
                        focusPolicy: Qt.NoFocus
                        onClicked: backend.nextTrack()
                    }

                    ToolButton {
                        id: miniRepeat
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        text: backend.repeatMode === "one" ? "↻1" : "↻"
                        focusPolicy: Qt.NoFocus
                        contentItem: Label {
                            text: miniRepeat.text
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            color: backend.repeatMode !== "off" ? theme.accent : theme.colors.muted
                            font.pixelSize: 12
                        }
                        onClicked: backend.cycleRepeat()
                    }

                    Item { Layout.fillWidth: true }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Label {
                Layout.preferredWidth: 34
                horizontalAlignment: Text.AlignRight
                text: root.formatTime(miniSeek.pressed ? miniSeek.value : backend.positionSeconds)
                font.pixelSize: 10
                color: theme.colors.muted
            }

            Slider {
                id: miniSeek
                Layout.fillWidth: true
                Layout.preferredHeight: 24
                topPadding: 2
                bottomPadding: 2
                from: 0
                to: Math.max(1, backend.durationSeconds)
                enabled: backend.hasCurrentTrack && backend.durationSeconds > 0
                focusPolicy: Qt.NoFocus
                value: pressed ? value : backend.positionSeconds
                onPressedChanged: {
                    if (!pressed && enabled)
                        backend.seekPlayback(value)
                }
            }

            Label {
                Layout.preferredWidth: 34
                text: root.formatTime(backend.durationSeconds > 0 ? backend.durationSeconds : -1)
                font.pixelSize: 10
                color: theme.colors.muted
            }
        }
    }
}
