import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Rectangle {
    id: root
    objectName: "miniPlayerView"

    property color appBackground: theme.background
    property color appForeground: theme.foreground
    property color appAccent: theme.accent
    property color appAccentForeground: theme.accentForeground
    property color mutedColor: theme.colors.muted
    property color selectionColor: theme.colors.selection

    signal expandRequested()

    color: root.appBackground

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
                fallbackAccent: root.appAccent
                cornerRadius: 8
                glyphSize: 26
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
                        color: root.appForeground
                        elide: Text.ElideRight
                    }

                    ToolButton {
                        id: expandBtn
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        focusPolicy: Qt.NoFocus
                        ToolTip.visible: hovered
                        ToolTip.text: qsTr("Exit mini-player")
                        contentItem: Item {
                            Icon {
                                anchors.centerIn: parent
                                name: "expand"
                                size: 15
                                color: expandBtn.hovered ? root.appAccent : root.mutedColor
                            }
                        }
                        onClicked: root.expandRequested()
                    }
                }

                Label {
                    Layout.fillWidth: true
                    text: backend.hasCurrentTrack
                          ? (backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist"))
                          : qsTr("Choose a track from your library")
                    font.pixelSize: 11
                    color: root.mutedColor
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    ToolButton {
                        id: miniShuffle
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        focusPolicy: Qt.NoFocus
                        contentItem: Item {
                            Icon {
                                anchors.centerIn: parent
                                name: "shuffle"
                                size: 14
                                color: backend.shuffle ? root.appAccent : root.mutedColor
                            }
                        }
                        onClicked: backend.toggleShuffle()
                    }

                    ToolButton {
                        id: miniPrev
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        enabled: backend.hasCurrentTrack
                        focusPolicy: Qt.NoFocus
                        contentItem: Item {
                            Icon {
                                anchors.centerIn: parent
                                name: "prev"
                                size: 14
                                color: miniPrev.enabled ? root.appForeground : Qt.alpha(root.mutedColor, 0.4)
                            }
                        }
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
                            color: miniPlayBtn.enabled ? root.appAccent : root.selectionColor
                        }
                        contentItem: Item {
                            Icon {
                                anchors.centerIn: parent
                                anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                                name: backend.playing ? "pause" : "play"
                                size: 14
                                color: miniPlayBtn.enabled ? root.appAccentForeground : root.mutedColor
                            }
                        }
                        onClicked: backend.togglePlayback()
                    }

                    ToolButton {
                        id: miniNext
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        enabled: backend.hasCurrentTrack
                        focusPolicy: Qt.NoFocus
                        contentItem: Item {
                            Icon {
                                anchors.centerIn: parent
                                name: "next"
                                size: 14
                                color: miniNext.enabled ? root.appForeground : Qt.alpha(root.mutedColor, 0.4)
                            }
                        }
                        onClicked: backend.nextTrack()
                    }

                    ToolButton {
                        id: miniRepeat
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        focusPolicy: Qt.NoFocus
                        contentItem: Item {
                            Icon {
                                anchors.centerIn: parent
                                name: backend.repeatMode === "one" ? "repeat-one" : "repeat"
                                size: 14
                                color: backend.repeatMode !== "off" ? root.appAccent : root.mutedColor
                            }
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
                color: root.mutedColor
            }

            SleekSlider {
                id: miniSeek
                Layout.fillWidth: true
                Layout.preferredHeight: 22
                accentColor: root.appAccent
                trackColor: Qt.alpha(root.appForeground, 0.16)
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
                color: root.mutedColor
            }
        }
    }
}
