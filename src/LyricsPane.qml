import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Dedicated full-stage Apple Music / Spotify-inspired Karaoke Lyrics view.
// Mutually exclusive with the Visualizer stage so lyrics stay crisp and unobstructed.
Rectangle {
    id: root
    objectName: "lyricsPane"

    property color appBackground: theme.background
    property color panelColor: theme.light ? Qt.darker(theme.background, 1.04) : Qt.lighter(theme.background, 1.12)
    property color borderColor: Qt.alpha(theme.colors.selection, 0.75)
    property color appAccent: theme.accent
    property color appAccentForeground: theme.accentForeground
    property color appForeground: theme.foreground
    property color mutedColor: theme.colors.muted
    property color selectionColor: theme.colors.selection
    property color ambientTint: theme.accent
    property bool appLight: theme.light

    readonly property bool compactMode: root.width < 820
    readonly property color stageBaseColor: root.appBackground

    signal closeRequested()

    color: root.stageBaseColor
    clip: true

    // Soft ambient album-art color wash that transitions gently between songs
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop {
                position: 0.0
                color: Qt.alpha(root.ambientTint, root.appLight ? 0.20 : 0.30)
                Behavior on color { ColorAnimation { duration: backend.reducedMotion ? 0 : 420; easing.type: Easing.OutCubic } }
            }
            GradientStop {
                position: 0.52
                color: Qt.alpha(root.ambientTint, root.appLight ? 0.08 : 0.14)
                Behavior on color { ColorAnimation { duration: backend.reducedMotion ? 0 : 420; easing.type: Easing.OutCubic } }
            }
            GradientStop {
                position: 1.0
                color: root.stageBaseColor
            }
        }
    }

    // Swallow clicks so they never pass through to the library underneath
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
    }

    function centerActiveLine(animated) {
        const idx = backend.lyricsModel.activeIndex
        if (idx < 0 || idx >= lyricsList.count)
            return
        const item = lyricsList.itemAtIndex(idx)
        if (item) {
            // Position active karaoke line slightly above center (~38% down) for effortless look-ahead
            const desiredY = item.y + item.height * 0.5 - lyricsList.height * 0.38
            if (animated && !backend.reducedMotion)
                lyricsScroll.scrollTo(desiredY, 380)
            else
                lyricsScroll.scrollTo(desiredY, 0)
        } else {
            lyricsScroll.cancel()
            lyricsList.positionViewAtIndex(idx, ListView.Center)
        }
    }

    onVisibleChanged: {
        if (visible)
            Qt.callLater(() => root.centerActiveLine(false))
    }

    Connections {
        target: backend.lyricsModel
        function onActiveIndexChanged() {
            if (root.visible)
                root.centerActiveLine(true)
        }
        function onChanged() {
            if (root.visible)
                Qt.callLater(() => root.centerActiveLine(false))
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: root.compactMode ? 18 : 34
        anchors.rightMargin: root.compactMode ? 18 : 34
        anchors.topMargin: 16
        anchors.bottomMargin: 16
        spacing: 12

        // Minimal floating top bar
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            // Compact-width track header (shown when left album column collapses)
            RowLayout {
                visible: root.compactMode && backend.hasCurrentTrack
                Layout.fillWidth: true
                spacing: 10

                CoverArt {
                    Layout.preferredWidth: 38
                    Layout.preferredHeight: 38
                    artworkUrl: backend.currentArtworkUrl
                    accentColor: backend.currentArtworkAccent
                    fallbackAccent: root.appAccent
                    cornerRadius: 6
                    glyphSize: 16
                    decodeSize: 80
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1
                    Label {
                        Layout.fillWidth: true
                        text: backend.currentTitle
                        font.pixelSize: 14
                        font.bold: true
                        color: root.appForeground
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist")
                        font.pixelSize: 11
                        color: root.mutedColor
                        elide: Text.ElideRight
                    }
                }
            }

            RowLayout {
                visible: !root.compactMode || !backend.hasCurrentTrack
                spacing: 8

                Icon {
                    name: "lyrics"
                    size: 16
                    color: root.appAccent
                }
                Label {
                    text: qsTr("Lyrics")
                    font.pixelSize: 15
                    font.bold: true
                    color: root.appForeground
                }
            }

            Item {
                visible: !root.compactMode || !backend.hasCurrentTrack
                Layout.fillWidth: true
            }

            // Synced / Plain status pill
            Rectangle {
                visible: backend.lyricsModel.hasLyrics
                implicitWidth: syncStatusLbl.implicitWidth + 16
                implicitHeight: 24
                radius: 12
                color: backend.lyricsModel.synced
                       ? Qt.alpha(root.appAccent, 0.16)
                       : Qt.alpha(root.appForeground, 0.07)
                border.color: backend.lyricsModel.synced
                              ? Qt.alpha(root.appAccent, 0.4)
                              : Qt.alpha(root.appForeground, 0.12)

                Label {
                    id: syncStatusLbl
                    anchors.centerIn: parent
                    text: backend.lyricsModel.synced ? qsTr("Synced") : qsTr("Plain")
                    font.pixelSize: 10
                    font.bold: true
                    color: backend.lyricsModel.synced ? root.appAccent : root.mutedColor
                }
            }

            SleekIconButton {
                id: fetchLyricsHeaderBtn
                visible: backend.hasCurrentTrack
                enabled: !backend.fetchingLyrics
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                iconName: "refresh"
                iconSize: 14
                tooltipText: qsTr("Fetch synced lyrics")
                accentColor: root.appAccent
                foregroundColor: root.appAccent
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: backend.fetchLyricsForCurrentTrack()
            }

            SleekIconButton {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                iconName: "close"
                iconSize: 15
                tooltipText: qsTr("Close") + " (Esc)"
                accentColor: root.appAccent
                foregroundColor: root.appForeground
                mutedColor: root.mutedColor
                reducedMotion: backend.reducedMotion
                onClicked: root.closeRequested()
            }
        }

        // Main stage body: Left cover anchor (wide/standard) + Right hero karaoke column
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 40

            // Left album-art showcase column (hidden on narrow screens)
            ColumnLayout {
                id: leftCoverCol
                visible: !root.compactMode && backend.hasCurrentTrack
                Layout.fillWidth: false
                Layout.minimumWidth: 224
                Layout.preferredWidth: Math.min(260, Math.max(224, Math.round(root.width * 0.27)))
                Layout.maximumWidth: 264
                Layout.alignment: Qt.AlignVCenter
                spacing: 16

                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth: Math.min(236, leftCoverCol.Layout.preferredWidth)
                    Layout.preferredHeight: Layout.preferredWidth

                    // Soft tinted cover glow halo
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -10
                        radius: 22
                        color: Qt.alpha(root.ambientTint, root.appLight ? 0.14 : 0.22)
                        Behavior on color { ColorAnimation { duration: backend.reducedMotion ? 0 : 400 } }
                    }

                    CoverArt {
                        anchors.fill: parent
                        artworkUrl: backend.currentArtworkUrl
                        accentColor: backend.currentArtworkAccent
                        fallbackAccent: root.appAccent
                        cornerRadius: 14
                        glyphSize: 64
                        decodeSize: 480
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Label {
                        Layout.fillWidth: true
                        text: backend.currentTitle
                        font.pixelSize: 20
                        font.bold: true
                        color: root.appForeground
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist")
                        font.pixelSize: 14
                        color: Qt.alpha(root.appForeground, 0.72)
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: backend.currentAlbum !== ""
                        Layout.fillWidth: true
                        text: backend.currentAlbum
                        font.pixelSize: 12
                        color: root.mutedColor
                        elide: Text.ElideRight
                    }

                    Rectangle {
                        visible: backend.currentAudioBadge !== ""
                        Layout.topMargin: 6
                        implicitWidth: lyricsBadgeRow.implicitWidth + 14
                        implicitHeight: 22
                        radius: 11
                        color: backend.currentIsLossless
                               ? Qt.alpha(root.appAccent, 0.18)
                               : Qt.alpha(root.appForeground, 0.08)
                        border.color: backend.currentIsLossless
                                      ? Qt.alpha(root.appAccent, 0.44)
                                      : Qt.alpha(root.appForeground, 0.14)

                        Row {
                            id: lyricsBadgeRow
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
            }

            // Hero Karaoke Lyrics Column
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    id: lyricsList
                    visible: backend.lyricsModel.hasLyrics
                    anchors.fill: parent
                    clip: true
                    spacing: root.compactMode ? 14 : 18
                    topMargin: Math.round(height * 0.28)
                    bottomMargin: Math.round(height * 0.42)
                    model: backend.lyricsModel
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                    SmoothWheelScroll {
                        id: lyricsScroll
                        flickable: lyricsList
                        stepSize: 124
                        duration: 270
                        reducedMotion: backend.reducedMotion
                    }

                    delegate: Item {
                        id: lyricRow
                        required property int index
                        required property double timeSeconds
                        required property string text
                        required property bool active

                        readonly property bool synced: backend.lyricsModel.synced
                        readonly property bool isPast: synced && backend.lyricsModel.activeIndex >= 0
                                                       && index < backend.lyricsModel.activeIndex
                        readonly property bool interactive: timeSeconds >= 0

                        width: Math.min(ListView.view.width - 12, 720)
                        height: lyricLabel.implicitHeight + 18

                        Rectangle {
                            anchors.fill: parent
                            radius: 12
                            color: lyricHover.hovered && lyricRow.interactive
                                   ? Qt.alpha(root.appForeground, root.appLight ? 0.06 : 0.08)
                                   : "transparent"
                            Behavior on color { ColorAnimation { duration: backend.reducedMotion ? 0 : 140 } }
                        }

                        // Subtle active karaoke accent bar
                        Rectangle {
                            anchors.left: parent.left
                            anchors.leftMargin: 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 3
                            height: lyricRow.active ? Math.max(18, lyricLabel.implicitHeight - 4) : 0
                            opacity: lyricRow.active ? 1.0 : 0.0
                            radius: 1.5
                            color: root.appAccent

                            Behavior on height {
                                NumberAnimation { duration: backend.reducedMotion ? 0 : 220; easing.type: Easing.OutCubic }
                            }
                            Behavior on opacity {
                                NumberAnimation { duration: backend.reducedMotion ? 0 : 200; easing.type: Easing.OutCubic }
                            }
                        }

                        HoverHandler { id: lyricHover }

                        MouseArea {
                            anchors.fill: parent
                            enabled: lyricRow.interactive
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: backend.seekPlayback(lyricRow.timeSeconds)
                        }

                        Label {
                            id: lyricLabel
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: 16
                            anchors.rightMargin: 14
                            wrapMode: Text.Wrap
                            text: lyricRow.text
                            lineHeight: 1.24
                            font.pixelSize: lyricRow.active
                                            ? (root.compactMode ? 24 : 29)
                                            : (root.compactMode ? 19 : 22)
                            font.weight: lyricRow.active ? Font.Bold : Font.DemiBold
                            color: root.appForeground
                            transformOrigin: Item.Left
                            scale: lyricRow.active ? 1.02 : 1.0
                            opacity: {
                                if (!lyricRow.synced)
                                    return 0.88
                                if (lyricRow.active)
                                    return 1.0
                                if (lyricHover.hovered)
                                    return 0.85
                                return lyricRow.isPast ? 0.28 : 0.50
                            }

                            Behavior on opacity {
                                NumberAnimation {
                                    duration: backend.reducedMotion ? 0 : 240
                                    easing.type: Easing.OutCubic
                                }
                            }
                            Behavior on scale {
                                NumberAnimation {
                                    duration: backend.reducedMotion ? 0 : 240
                                    easing.type: Easing.OutCubic
                                }
                            }
                        }
                    }
                }

                // Soft top & bottom gradient edge fades matching the ambient backdrop seamlessly
                Rectangle {
                    visible: backend.lyricsModel.hasLyrics
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 48
                    enabled: false
                    gradient: Gradient {
                        GradientStop {
                            position: 0.0
                            color: Qt.tint(root.stageBaseColor, Qt.alpha(root.ambientTint, root.appLight ? 0.17 : 0.26))
                        }
                        GradientStop { position: 1.0; color: "transparent" }
                    }
                }

                Rectangle {
                    visible: backend.lyricsModel.hasLyrics
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 58
                    enabled: false
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: "transparent" }
                        GradientStop { position: 1.0; color: Qt.alpha(root.stageBaseColor, 0.94) }
                    }
                }

                // Clean empty / fetching state
                ColumnLayout {
                    visible: !backend.lyricsModel.hasLyrics
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 32, 380)
                    spacing: 12

                    Icon {
                        Layout.alignment: Qt.AlignHCenter
                        name: "lyrics"
                        size: 36
                        color: Qt.alpha(root.mutedColor, 0.6)
                    }
                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: backend.fetchingLyrics ? qsTr("Searching for lyrics…") : qsTr("No lyrics loaded yet")
                        font.pixelSize: 17
                        font.bold: true
                        color: root.appForeground
                    }
                    Label {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: qsTr("Fetch timestamped live lyrics from LRCLIB, or place a matching .lrc file beside the track.")
                        font.pixelSize: 13
                        color: root.mutedColor
                    }
                    SleekButton {
                        id: fetchLyricsEmptyBtn
                        visible: backend.hasCurrentTrack
                        enabled: !backend.fetchingLyrics
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 6
                        variant: "primary"
                        text: backend.fetchingLyrics ? qsTr("Fetching…") : qsTr("Fetch synced lyrics")
                        implicitHeight: 34
                        cornerRadius: 17
                        fontSize: 12
                        horizontalPadding: 16
                        accentColor: root.appAccent
                        accentForeground: root.appAccentForeground
                        foregroundColor: root.appForeground
                        mutedColor: root.mutedColor
                        reducedMotion: backend.reducedMotion
                        onClicked: backend.fetchLyricsForCurrentTrack()
                    }
                }
            }
        }
    }
}
