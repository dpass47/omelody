import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import Omelody 1.0

Rectangle {
    id: root
    objectName: "miniPlayerView"

    property color appBackground: theme.background
    property color appForeground: theme.foreground
    property color appAccent: theme.accent
    property color appAccentForeground: theme.accentForeground
    property color mutedColor: theme.colors.muted
    property color selectionColor: theme.colors.selection
    property bool activeWindow: false

    signal expandRequested()
    signal visualizerRequested()

    color: root.appBackground
    clip: true

    VisualizerView {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 46
        miniMode: true
        engine: backend.audioEngine
        accent: backend.visualizerPalette === "theme"
                ? root.appAccent
                : (backend.currentArtworkAccent !== "" ? backend.currentArtworkAccent : root.appAccent)
        background: "transparent"
        colorPalette: backend.visualizerPalette
        customColor: backend.visualizerCustomColor
        sensitivity: backend.visualizerSensitivity
        reducedMotion: backend.reducedMotion
        active: backend.playing && root.activeWindow
        opacity: active ? 0.32 : 0.0
        visible: opacity > 0.01

        Behavior on opacity {
            NumberAnimation {
                duration: backend.reducedMotion ? 0 : 320
                easing.type: Easing.OutCubic
            }
        }
    }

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

                    SleekIconButton {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        iconName: "waveform"
                        iconSize: 14
                        tooltipText: qsTr("Visualizer")
                        accentColor: root.appAccent
                        foregroundColor: root.appAccent
                        mutedColor: root.mutedColor
                        reducedMotion: backend.reducedMotion
                        onClicked: root.visualizerRequested()
                    }

                    SleekIconButton {
                        id: expandBtn
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        iconName: "expand"
                        iconSize: 14
                        tooltipText: qsTr("Exit mini-player")
                        accentColor: root.appAccent
                        foregroundColor: root.appAccent
                        mutedColor: root.mutedColor
                        reducedMotion: backend.reducedMotion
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

                    SleekIconButton {
                        id: miniShuffle
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        iconName: "shuffle"
                        iconSize: 14
                        active: backend.shuffle
                        accentColor: root.appAccent
                        foregroundColor: root.appForeground
                        mutedColor: root.mutedColor
                        reducedMotion: backend.reducedMotion
                        onClicked: backend.toggleShuffle()
                    }

                    SleekIconButton {
                        id: miniPrev
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        enabled: backend.hasCurrentTrack
                        iconName: "prev"
                        iconSize: 14
                        accentColor: root.appAccent
                        foregroundColor: root.appForeground
                        mutedColor: root.appForeground
                        reducedMotion: backend.reducedMotion
                        onClicked: backend.previousTrack()
                    }

                    AbstractButton {
                        id: miniPlayBtn
                        implicitWidth: 34
                        implicitHeight: 34
                        Layout.minimumWidth: 34
                        Layout.preferredWidth: 34
                        Layout.maximumWidth: 34
                        Layout.preferredHeight: 34
                        enabled: backend.hasCurrentTrack || backend.totalTrackCount > 0
                        focusPolicy: Qt.NoFocus
                        hoverEnabled: true
                        scale: down && enabled ? 0.92 : (hovered && enabled ? 1.06 : 1.0)
                        Behavior on scale { NumberAnimation { duration: backend.reducedMotion ? 0 : 120; easing.type: Easing.OutCubic } }
                        HoverHandler { cursorShape: miniPlayBtn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor }
                        background: Rectangle {
                            radius: 17
                            color: miniPlayBtn.enabled
                                   ? (miniPlayBtn.hovered ? Qt.lighter(root.appAccent, 1.08) : root.appAccent)
                                   : root.selectionColor
                            Behavior on color { ColorAnimation { duration: backend.reducedMotion ? 0 : 130 } }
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

                    SleekIconButton {
                        id: miniNext
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        enabled: backend.hasCurrentTrack
                        iconName: "next"
                        iconSize: 14
                        accentColor: root.appAccent
                        foregroundColor: root.appForeground
                        mutedColor: root.appForeground
                        reducedMotion: backend.reducedMotion
                        onClicked: backend.nextTrack()
                    }

                    SleekIconButton {
                        id: miniRepeat
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        iconName: backend.repeatMode === "one" ? "repeat-one" : "repeat"
                        iconSize: 14
                        active: backend.repeatMode !== "off"
                        accentColor: root.appAccent
                        foregroundColor: root.appForeground
                        mutedColor: root.mutedColor
                        reducedMotion: backend.reducedMotion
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
