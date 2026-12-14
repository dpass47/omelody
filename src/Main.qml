import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import Omelody 1.0

ApplicationWindow {
    id: win
    width: 1220
    height: 780
    minimumWidth: 780
    minimumHeight: 560
    visible: true
    title: "Omelody"
    color: win.appBackground

    // Resolved appearance & custom accent layer (defaults cleanly to live Omarchy desktop palette)
    readonly property bool appLight: {
        if (backend.themeMode === "light")
            return true
        if (backend.themeMode === "dark" || backend.themeMode === "amoled")
            return false
        return theme.light
    }
    readonly property color appBackground: {
        if (backend.themeMode === "amoled")
            return "#000000"
        if (backend.themeMode === "dark")
            return "#121212"
        if (backend.themeMode === "light")
            return "#f6f7f9"
        return theme.background
    }
    readonly property color appForeground: {
        if (backend.themeMode === "amoled" || backend.themeMode === "dark")
            return "#f2f3f5"
        if (backend.themeMode === "light")
            return "#14161a"
        return theme.foreground
    }
    readonly property color appAccent: backend.customAccent !== "" ? backend.customAccent : theme.accent
    readonly property color appAccentForeground: {
        const c = Qt.color(appAccent)
        const lum = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
        return lum > 0.56 ? "#111111" : "#ffffff"
    }
    readonly property color panelColor: {
        if (backend.themeMode === "amoled")
            return "#09090b"
        if (backend.themeMode === "dark")
            return "#18181b"
        if (backend.themeMode === "light")
            return "#eceef2"
        return theme.light ? Qt.darker(theme.background, 1.04) : Qt.lighter(theme.background, 1.12)
    }
    readonly property color surfaceColor: {
        if (backend.themeMode === "amoled")
            return "#141418"
        if (backend.themeMode === "dark")
            return "#222227"
        if (backend.themeMode === "light")
            return "#e3e6ec"
        return theme.light ? Qt.darker(theme.background, 1.07) : Qt.lighter(theme.background, 1.22)
    }
    readonly property color cardColor: {
        if (backend.themeMode === "amoled")
            return "#111115"
        if (backend.themeMode === "dark")
            return "#1c1c21"
        if (backend.themeMode === "light")
            return "#ffffff"
        return theme.light ? Qt.lighter(theme.background, 1.03) : Qt.lighter(theme.background, 1.16)
    }
    readonly property color mutedColor: {
        if (backend.themeMode === "amoled" || backend.themeMode === "dark")
            return "#9ca3af"
        if (backend.themeMode === "light")
            return "#5a6270"
        return theme.colors.muted
    }
    readonly property color selectionColor: {
        if (backend.themeMode === "amoled")
            return "#202028"
        if (backend.themeMode === "dark")
            return "#2a2a32"
        if (backend.themeMode === "light")
            return "#dce1ea"
        return theme.colors.selection
    }
    readonly property color borderColor: Qt.alpha(selectionColor, 0.72)
    readonly property color ambientTint: backend.currentArtworkAccent !== "" ? backend.currentArtworkAccent : win.appAccent

    Material.theme: win.appLight ? Material.Light : Material.Dark
    Material.accent: win.appAccent
    Material.background: win.appBackground
    Material.foreground: win.appForeground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft

    // 0: All songs, 1: Albums, 2: Artists, 3: Favorites, 4: Playlists, 5: Visualizer, 6: Settings
    property int currentView: 0
    property bool queueOpen: false
    property bool lyricsOpen: false
    property bool nowPlayingOpen: false
    property bool visualizerCustomizeOpen: false
    property bool miniPlayer: false
    property bool fullscreenVisualizer: false
    property real pendingPlaylistTrackId: 0
    property real renamePlaylistId: 0
    property string renamePlaylistInitial: ""

    function enterMiniPlayer() {
        if (miniPlayer)
            return
        fullscreenVisualizer = false
        miniPlayer = true
        miniWindow.show()
        miniWindow.raise()
        miniWindow.requestActivate()
        win.hide()
    }

    function exitMiniPlayer() {
        if (!miniPlayer)
            return
        miniPlayer = false
        win.show()
        win.raise()
        win.requestActivate()
        miniWindow.hide()
    }

    function toggleMiniPlayer() {
        if (miniPlayer)
            exitMiniPlayer()
        else
            enterMiniPlayer()
    }

    function toggleQueue() {
        queueOpen = !queueOpen
        if (queueOpen) {
            lyricsOpen = false
            nowPlayingOpen = false
        }
    }

    function toggleLyrics() {
        lyricsOpen = !lyricsOpen
        if (lyricsOpen) {
            queueOpen = false
            nowPlayingOpen = false
        }
    }

    function toggleNowPlaying() {
        nowPlayingOpen = !nowPlayingOpen
        if (nowPlayingOpen) {
            queueOpen = false
            lyricsOpen = false
        }
    }

    // Single-key shortcuts are disabled while typing in search, theme hex input, or dialogs.
    readonly property bool typing: searchField.activeFocus || customHexField.activeFocus || vizCustomHexField.activeFocus
                                   || newPlaylistDialog.opened || renamePlaylistDialog.opened
                                   || playlistPickerPopup.opened || eqPopup.opened || trackInfoDialog.opened

    readonly property int effectivePage: {
        if (currentView === 5)
            return 7 // Visualizer always accessible
        if (currentView === 6)
            return 8 // Settings always accessible
        if (backend.totalTrackCount === 0 && !backend.scanning)
            return 0 // Empty welcome state
        if (backend.searchActive)
            return 1 // Live search results
        if (currentView === 0)
            return 2 // All songs
        if (currentView === 1)
            return 3 // Albums / album detail
        if (currentView === 2)
            return 4 // Artists / artist detail
        if (currentView === 3)
            return 5 // Favorites
        return 6     // Playlists
    }

    function formatTime(seconds) {
        if (seconds === undefined || seconds === null || seconds < 0 || isNaN(seconds))
            return "—:—"
        const total = Math.floor(seconds)
        const mins = Math.floor(total / 60)
        const secs = total % 60
        return mins + ":" + (secs < 10 ? "0" + secs : "" + secs)
    }

    function selectView(index) {
        fullscreenVisualizer = false
        currentView = index
        if (backend.searchActive)
            backend.clearSearch()
        if (index !== 1)
            backend.closeAlbum()
        if (index !== 2)
            backend.closeArtist()
    }

    function openPlaylistPicker(trackId) {
        pendingPlaylistTrackId = trackId
        playlistPickerPopup.open()
    }

    // Keyboard shortcuts
    Shortcut { sequence: "Space"; enabled: !win.typing; onActivated: backend.togglePlayback() }
    Shortcut { sequence: "Left"; enabled: !win.typing; onActivated: backend.seekRelative(-5) }
    Shortcut { sequence: "Right"; enabled: !win.typing; onActivated: backend.seekRelative(5) }
    Shortcut { sequence: "Ctrl+Left"; onActivated: backend.previousTrack() }
    Shortcut { sequence: "Ctrl+Right"; onActivated: backend.nextTrack() }
    Shortcut { sequence: "Ctrl+M"; onActivated: backend.toggleMute() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { win.fullscreenVisualizer = false; searchField.forceActiveFocus(); searchField.selectAll() } }
    Shortcut { sequence: "1"; enabled: !win.typing; onActivated: win.selectView(0) }
    Shortcut { sequence: "2"; enabled: !win.typing; onActivated: win.selectView(1) }
    Shortcut { sequence: "3"; enabled: !win.typing; onActivated: win.selectView(2) }
    Shortcut { sequence: "4"; enabled: !win.typing; onActivated: win.selectView(3) }
    Shortcut { sequence: "5"; enabled: !win.typing; onActivated: win.selectView(4) }
    Shortcut { sequence: "6"; enabled: !win.typing; onActivated: win.selectView(5) }
    Shortcut { sequence: "7"; enabled: !win.typing; onActivated: win.selectView(6) }
    Shortcut { sequence: "U"; enabled: !win.typing && !win.miniPlayer; onActivated: win.toggleQueue() }
    Shortcut { sequence: "L"; enabled: !win.typing && !win.miniPlayer; onActivated: win.toggleLyrics() }
    Shortcut { sequence: "N"; enabled: !win.typing && !win.miniPlayer; onActivated: win.toggleNowPlaying() }
    Shortcut { sequence: "M"; enabled: !win.typing; onActivated: win.toggleMiniPlayer() }
    Shortcut { sequence: "E"; enabled: !win.typing; onActivated: eqPopup.opened ? eqPopup.close() : eqPopup.open() }
    Shortcut { sequence: "I"; enabled: !win.typing && backend.hasCurrentTrack; onActivated: trackInfoDialog.openForTrack(backend.currentTrackId) }
    Shortcut { sequence: "F"; enabled: !win.typing && !win.miniPlayer && win.currentView === 5; onActivated: win.fullscreenVisualizer = !win.fullscreenVisualizer }
    Shortcut { sequence: "V"; enabled: !win.typing && !win.miniPlayer && win.currentView === 5; onActivated: win.visualizerCustomizeOpen = !win.visualizerCustomizeOpen }
    Shortcut {
        sequence: "Escape"
        enabled: !helpPopup.opened && !newPlaylistDialog.opened && !renamePlaylistDialog.opened
                 && !playlistPickerPopup.opened && !eqPopup.opened && !trackInfoDialog.opened
        onActivated: {
            if (win.miniPlayer) {
                win.toggleMiniPlayer()
            } else if (win.fullscreenVisualizer) {
                win.fullscreenVisualizer = false
            } else if (searchField.activeFocus || backend.searchActive) {
                backend.clearSearch()
                searchField.focus = false
            } else if (backend.selectedAlbumTitle !== "") {
                backend.closeAlbum()
            } else if (backend.selectedArtistName !== "") {
                backend.closeArtist()
            } else if (win.queueOpen) {
                win.queueOpen = false
            } else if (win.lyricsOpen) {
                win.lyricsOpen = false
            } else if (win.nowPlayingOpen) {
                win.nowPlayingOpen = false
            }
        }
    }
    Shortcut { sequence: "?"; enabled: !win.typing; onActivated: helpPopup.opened ? helpPopup.close() : helpPopup.open() }
    Shortcut { sequence: "Q"; enabled: !win.typing; onActivated: Qt.quit() }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top workspace: Sidebar + Content + Right Drawer (Now Playing / Lyrics / Queue)
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Left Navigation Sidebar
                Rectangle {
                    id: sidebar
                    visible: !win.fullscreenVisualizer
                    Layout.preferredWidth: 242
                    Layout.fillHeight: true
                    color: win.panelColor

                    Rectangle {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        width: 1
                        color: win.borderColor
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 5

                        // Brand header
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 6
                            Layout.bottomMargin: 18
                            spacing: 10

                            Rectangle {
                                Layout.preferredWidth: 30
                                Layout.preferredHeight: 30
                                radius: 15
                                color: Qt.alpha(win.appAccent, 0.16)
                                border.color: Qt.alpha(win.appAccent, 0.45)
                                border.width: 1

                                Icon {
                                    anchors.centerIn: parent
                                    name: "disc"
                                    size: 18
                                    color: win.appAccent
                                }
                            }
                            Label {
                                text: "omelody"
                                font.pixelSize: 19
                                font.bold: true
                                font.letterSpacing: -0.3
                                color: win.appForeground
                            }
                            Item { Layout.fillWidth: true }
                        }

                        Label {
                            text: qsTr("LIBRARY")
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.2
                            color: win.mutedColor
                            Layout.leftMargin: 10
                            Layout.bottomMargin: 4
                        }

                        Repeater {
                            model: [
                                { idx: 0, icon: "music", label: qsTr("All songs") },
                                { idx: 1, icon: "disc", label: qsTr("Albums") },
                                { idx: 2, icon: "artist", label: qsTr("Artists") },
                                { idx: 3, icon: "heart", label: qsTr("Favorites") },
                                { idx: 4, icon: "playlist", label: qsTr("Playlists") },
                                { idx: 5, icon: "waveform", label: qsTr("Visualizer") },
                                { idx: 6, icon: "settings", label: qsTr("Settings") }
                            ]
                            delegate: Rectangle {
                                id: navItem
                                required property var modelData
                                readonly property bool active: win.currentView === modelData.idx

                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: 8
                                color: active ? Qt.alpha(win.appAccent, win.appLight ? 0.14 : 0.16)
                                              : (navHover.hovered ? Qt.alpha(win.selectionColor, 0.55) : "transparent")

                                HoverHandler { id: navHover }

                                Rectangle {
                                    visible: navItem.active
                                    anchors.left: parent.left
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 3
                                    height: 18
                                    radius: 1.5
                                    color: win.appAccent
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.selectView(navItem.modelData.idx)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 10
                                    spacing: 11

                                    Icon {
                                        name: navItem.modelData.icon
                                        size: 17
                                        strokeWidth: navItem.active ? 2.1 : 1.75
                                        color: navItem.active ? win.appAccent : win.mutedColor
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: navItem.modelData.label
                                        font.pixelSize: 13
                                        font.bold: navItem.active
                                        color: navItem.active ? win.appForeground : Qt.alpha(win.appForeground, 0.82)
                                        elide: Text.ElideRight
                                    }
                                }
                            }
                        }

                        // Music library folders list
                        Label {
                            visible: backend.sourcesModel.count > 0
                            text: qsTr("FOLDERS")
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.2
                            color: win.mutedColor
                            Layout.leftMargin: 10
                            Layout.topMargin: 16
                            Layout.bottomMargin: 2
                        }

                        ListView {
                            visible: backend.sourcesModel.count > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.maximumHeight: 160
                            clip: true
                            model: backend.sourcesModel
                            spacing: 2
                            delegate: RowLayout {
                                id: srcRow
                                required property var sourceId
                                required property string name
                                required property string path
                                required property int trackCount

                                width: ListView.view.width
                                height: 34
                                spacing: 4

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 10
                                    spacing: 0

                                    Label {
                                        Layout.fillWidth: true
                                        text: srcRow.name
                                        font.pixelSize: 12
                                        color: win.appForeground
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: qsTr("%Ln tracks", "", srcRow.trackCount)
                                        font.pixelSize: 10
                                        color: win.mutedColor
                                        elide: Text.ElideRight
                                    }
                                }

                                ToolButton {
                                    id: srcRescanBtn
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    focusPolicy: Qt.NoFocus
                                    Material.roundedScale: theme.radius
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTr("Rescan folder")
                                    contentItem: Item {
                                        Icon {
                                            anchors.centerIn: parent
                                            name: "refresh"
                                            size: 14
                                            color: srcRescanBtn.hovered ? win.appAccent : win.mutedColor
                                        }
                                    }
                                    onClicked: backend.rescanSource(srcRow.sourceId)
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        Button {
                            id: addFolderSidebarBtn
                            Layout.fillWidth: true
                            enabled: !backend.scanning
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            onClicked: backend.chooseFolder()
                            contentItem: RowLayout {
                                spacing: 8
                                Item { Layout.fillWidth: true }
                                Icon {
                                    name: "folder-plus"
                                    size: 15
                                    color: win.appForeground
                                }
                                Label {
                                    text: backend.scanning ? qsTr("Scanning…") : qsTr("Add music folder")
                                    font.pixelSize: 12
                                    font.bold: true
                                    color: win.appForeground
                                }
                                Item { Layout.fillWidth: true }
                            }
                        }
                    }
                }

                // Center Content Area (with subtle Spotify/Apple-style ambient album-art glow)
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Rectangle {
                        anchors.fill: parent
                        visible: backend.ambientGlow && !win.fullscreenVisualizer
                        gradient: Gradient {
                            GradientStop {
                                position: 0.0
                                color: Qt.alpha(win.ambientTint, win.appLight ? 0.14 : 0.22)
                            }
                            GradientStop {
                                position: 0.36
                                color: Qt.alpha(win.ambientTint, win.appLight ? 0.03 : 0.05)
                            }
                            GradientStop {
                                position: 0.62
                                color: "transparent"
                            }
                        }
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        spacing: 0

                        // Top bar
                        RowLayout {
                            visible: !win.fullscreenVisualizer
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.topMargin: 18
                            Layout.bottomMargin: 12
                            spacing: 14

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Label {
                                    text: qsTr("YOUR LIBRARY")
                                    font.pixelSize: 10
                                    font.bold: true
                                    font.letterSpacing: 1.2
                                    color: win.mutedColor
                                }
                                Label {
                                    objectName: "viewHeading"
                                    text: {
                                        if (backend.searchActive)
                                            return qsTr("Search")
                                        if (win.currentView === 0)
                                            return qsTr("All songs")
                                        if (win.currentView === 1)
                                            return backend.selectedAlbumTitle !== "" ? backend.selectedAlbumTitle : qsTr("Albums")
                                        if (win.currentView === 2)
                                            return backend.selectedArtistName !== "" ? backend.selectedArtistName : qsTr("Artists")
                                        if (win.currentView === 3)
                                            return qsTr("Favorites")
                                        if (win.currentView === 4)
                                            return qsTr("Playlists")
                                        if (win.currentView === 5)
                                            return qsTr("Visualizer")
                                        return qsTr("Settings")
                                    }
                                    font.pixelSize: 28
                                    font.bold: true
                                    color: win.appForeground
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }

                            // Pill search box
                            Rectangle {
                                Layout.preferredWidth: Math.min(340, win.width * 0.32)
                                Layout.preferredHeight: 38
                                radius: 19
                                color: win.surfaceColor
                                border.color: searchField.activeFocus ? win.appAccent : win.borderColor
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 6
                                    spacing: 8

                                    Icon {
                                        name: "search"
                                        size: 15
                                        color: searchField.activeFocus ? win.appAccent : win.mutedColor
                                    }

                                    TextField {
                                        id: searchField
                                        objectName: "searchField"
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        placeholderText: qsTr("Search songs, albums, artists")
                                        placeholderTextColor: win.mutedColor
                                        color: win.appForeground
                                        font.pixelSize: 13
                                        text: backend.searchQuery
                                        verticalAlignment: Text.AlignVCenter
                                        background: Item {}
                                        leftPadding: 0
                                        rightPadding: 0
                                        topPadding: 0
                                        bottomPadding: 0
                                        onTextEdited: backend.setSearchQuery(text)
                                    }

                                    ToolButton {
                                        visible: backend.searchActive
                                        Layout.preferredWidth: 26
                                        Layout.preferredHeight: 26
                                        focusPolicy: Qt.NoFocus
                                        ToolTip.visible: hovered
                                        ToolTip.text: qsTr("Clear search")
                                        contentItem: Item {
                                            Icon { anchors.centerIn: parent; name: "close"; size: 13; color: win.mutedColor }
                                        }
                                        onClicked: {
                                            backend.clearSearch()
                                            searchField.focus = false
                                        }
                                    }
                                }
                            }
                        }

                        // Status / error banners
                        Rectangle {
                            visible: !win.fullscreenVisualizer && backend.errorMessage !== ""
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.bottomMargin: 8
                            Layout.preferredHeight: 40
                            radius: 8
                            color: Qt.alpha(theme.colors.red, 0.16)
                            border.color: Qt.alpha(theme.colors.red, 0.45)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 8

                                Label {
                                    Layout.fillWidth: true
                                    text: backend.errorMessage
                                    color: win.appForeground
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                ToolButton {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    focusPolicy: Qt.NoFocus
                                    contentItem: Item {
                                        Icon { anchors.centerIn: parent; name: "close"; size: 14; color: win.mutedColor }
                                    }
                                    onClicked: backend.dismissMessages()
                                }
                            }
                        }

                        Rectangle {
                            visible: !win.fullscreenVisualizer && backend.statusMessage !== "" && backend.errorMessage === ""
                            Layout.fillWidth: true
                            Layout.leftMargin: 24
                            Layout.rightMargin: 24
                            Layout.bottomMargin: 8
                            Layout.preferredHeight: 38
                            radius: 8
                            color: Qt.alpha(theme.colors.green, 0.15)
                            border.color: Qt.alpha(theme.colors.green, 0.4)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 8
                                spacing: 8

                                Label {
                                    Layout.fillWidth: true
                                    text: backend.statusMessage
                                    color: win.appForeground
                                    font.pixelSize: 12
                                    elide: Text.ElideRight
                                }
                                ToolButton {
                                    Layout.preferredWidth: 28
                                    Layout.preferredHeight: 28
                                    focusPolicy: Qt.NoFocus
                                    contentItem: Item {
                                        Icon { anchors.centerIn: parent; name: "close"; size: 14; color: win.mutedColor }
                                    }
                                    onClicked: backend.dismissMessages()
                                }
                            }
                        }

                        Rectangle {
                            visible: !win.fullscreenVisualizer
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: win.borderColor
                        }

                        // Page stack
                        StackLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            currentIndex: win.effectivePage

                            // Page 0: Empty welcome state
                            Item {
                                ColumnLayout {
                                    anchors.centerIn: parent
                                    width: Math.min(parent.width - 48, 440)
                                    spacing: 14

                                    Rectangle {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 96
                                        Layout.preferredHeight: 96
                                        radius: 48
                                        color: win.surfaceColor
                                        border.color: Qt.alpha(win.appAccent, 0.55)
                                        border.width: 2

                                        Icon {
                                            anchors.centerIn: parent
                                            name: "disc"
                                            size: 46
                                            color: win.appAccent
                                        }
                                    }

                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: qsTr("Your music belongs here.")
                                        font.pixelSize: 24
                                        font.bold: true
                                        color: win.appForeground
                                    }

                                    Label {
                                        Layout.fillWidth: true
                                        horizontalAlignment: Text.AlignHCenter
                                        wrapMode: Text.Wrap
                                        text: qsTr("Choose a local music folder and Omelody will privately index it. Nothing is uploaded or modified.")
                                        color: win.mutedColor
                                        font.pixelSize: 13
                                    }

                                    Button {
                                        id: emptyChooseBtn
                                        objectName: "emptyChooseBtn"
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.topMargin: 8
                                        text: qsTr("Choose music folder")
                                        highlighted: true
                                        focusPolicy: Qt.NoFocus
                                        Material.roundedScale: theme.radius
                                        onClicked: backend.chooseFolder()
                                        contentItem: Label {
                                            text: emptyChooseBtn.text
                                            font: emptyChooseBtn.font
                                            color: win.appAccentForeground
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                        }
                                    }
                                }
                            }

                            // Page 1: Search results
                            Item {
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 20
                                    spacing: 12

                                    RowLayout {
                                        Layout.fillWidth: true
                                        visible: backend.searchAlbumsModel.count > 0 || backend.searchArtistsModel.count > 0
                                        spacing: 16

                                        ColumnLayout {
                                            visible: backend.searchAlbumsModel.count > 0
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Label {
                                                text: qsTr("Albums")
                                                font.pixelSize: 12
                                                font.bold: true
                                                color: win.mutedColor
                                            }

                                            ListView {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 62
                                                orientation: ListView.Horizontal
                                                spacing: 10
                                                clip: true
                                                model: backend.searchAlbumsModel
                                                delegate: Rectangle {
                                                    id: srAlbum
                                                    required property string title
                                                    required property string artist
                                                    required property string artworkUrl
                                                    required property string artworkAccent

                                                    width: 214
                                                    height: 58
                                                    radius: 8
                                                    color: win.surfaceColor
                                                    border.color: win.borderColor

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: {
                                                            backend.clearSearch()
                                                            win.currentView = 1
                                                            backend.openAlbum(srAlbum.title, srAlbum.artist)
                                                        }
                                                    }

                                                    RowLayout {
                                                        anchors.fill: parent
                                                        anchors.margins: 6
                                                        spacing: 8

                                                        CoverArt {
                                                            Layout.preferredWidth: 44
                                                            Layout.preferredHeight: 44
                                                            artworkUrl: srAlbum.artworkUrl
                                                            accentColor: srAlbum.artworkAccent
                                                            fallbackAccent: win.appAccent
                                                            decodeSize: 96
                                                        }
                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 2
                                                            Label {
                                                                Layout.fillWidth: true
                                                                text: srAlbum.title
                                                                font.pixelSize: 12
                                                                font.bold: true
                                                                color: win.appForeground
                                                                elide: Text.ElideRight
                                                            }
                                                            Label {
                                                                Layout.fillWidth: true
                                                                text: srAlbum.artist
                                                                font.pixelSize: 11
                                                                color: win.mutedColor
                                                                elide: Text.ElideRight
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            visible: backend.searchArtistsModel.count > 0
                                            Layout.preferredWidth: Math.min(280, parent.width * 0.35)
                                            spacing: 6

                                            Label {
                                                text: qsTr("Artists")
                                                font.pixelSize: 12
                                                font.bold: true
                                                color: win.mutedColor
                                            }

                                            ListView {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 62
                                                orientation: ListView.Horizontal
                                                spacing: 8
                                                clip: true
                                                model: backend.searchArtistsModel
                                                delegate: Button {
                                                    id: srArtist
                                                    required property string name
                                                    text: srArtist.name
                                                    focusPolicy: Qt.NoFocus
                                                    Material.roundedScale: theme.radius
                                                    onClicked: {
                                                        backend.clearSearch()
                                                        win.currentView = 2
                                                        backend.openArtist(srArtist.name)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Label {
                                        text: qsTr("Songs")
                                        font.pixelSize: 12
                                        font.bold: true
                                        color: win.mutedColor
                                    }

                                    TrackListView {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: backend.searchTracksModel
                                        currentTrackId: backend.currentTrackId
                                        isPlaying: backend.playing
                                        appLight: win.appLight
                                        appAccent: win.appAccent
                                        appForeground: win.appForeground
                                        mutedColor: win.mutedColor
                                        selectionColor: win.selectionColor
                                        emptyText: qsTr("No matching tracks found")
                                        onPlayRequested: trackId => backend.playTrack(trackId)
                                        onFavoriteToggled: trackId => backend.toggleFavorite(trackId)
                                        onPlaylistPickerRequested: trackId => win.openPlaylistPicker(trackId)
                                        onEnqueueRequested: trackId => backend.enqueueTrack(trackId, false)
                                        onInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                                    }
                                }
                            }

                            // Page 2: All songs + Smart views + Sorting
                            Item {
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 20
                                    anchors.rightMargin: 20
                                    anchors.topMargin: 12
                                    anchors.bottomMargin: 8
                                    spacing: 10

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: [
                                                    { id: "all", label: qsTr("All") },
                                                    { id: "recent", label: qsTr("Recently played") },
                                                    { id: "most_played", label: qsTr("Most played") },
                                                    { id: "added", label: qsTr("Recently added") },
                                                    { id: "duplicates", label: qsTr("Duplicates") }
                                                ]
                                                delegate: Button {
                                                    id: filterChip
                                                    required property var modelData
                                                    text: modelData.label
                                                    highlighted: backend.smartFilter === modelData.id
                                                    focusPolicy: Qt.NoFocus
                                                    implicitHeight: 34
                                                    topInset: 0
                                                    bottomInset: 0
                                                    leftPadding: 10
                                                    rightPadding: 10
                                                    Material.roundedScale: theme.radius
                                                    onClicked: backend.setSmartFilter(modelData.id)
                                                    contentItem: Label {
                                                        text: filterChip.text
                                                        font.pixelSize: 12
                                                        font.bold: filterChip.highlighted
                                                        color: filterChip.highlighted ? win.appAccentForeground : win.appForeground
                                                        horizontalAlignment: Text.AlignHCenter
                                                        verticalAlignment: Text.AlignVCenter
                                                    }
                                                }
                                            }
                                        }

                                        Label {
                                            text: qsTr("%Ln tracks", "", backend.tracksModel.count)
                                            font.pixelSize: 12
                                            color: win.mutedColor
                                        }

                                        ComboBox {
                                            id: sortCombo
                                            visible: backend.smartFilter === "all"
                                            Layout.preferredWidth: 148
                                            readonly property var keys: ["title", "artist", "album", "year", "duration", "added", "plays"]
                                            model: [
                                                qsTr("Sort: Title"),
                                                qsTr("Sort: Artist"),
                                                qsTr("Sort: Album"),
                                                qsTr("Sort: Year"),
                                                qsTr("Sort: Time"),
                                                qsTr("Sort: Added"),
                                                qsTr("Sort: Plays")
                                            ]
                                            currentIndex: Math.max(0, keys.indexOf(backend.trackSortBy))
                                            focusPolicy: Qt.NoFocus
                                            Material.roundedScale: theme.radius
                                            onActivated: index => backend.setTrackSort(keys[index], backend.trackSortAscending)
                                        }

                                        ToolButton {
                                            id: sortDirBtn
                                            visible: backend.smartFilter === "all"
                                            Layout.preferredWidth: 32
                                            Layout.preferredHeight: 32
                                            focusPolicy: Qt.NoFocus
                                            ToolTip.visible: hovered
                                            ToolTip.text: qsTr("Toggle sort direction")
                                            contentItem: Item {
                                                Icon {
                                                    anchors.centerIn: parent
                                                    name: backend.trackSortAscending ? "arrow-up" : "arrow-down"
                                                    size: 15
                                                    color: sortDirBtn.hovered ? win.appAccent : win.mutedColor
                                                }
                                            }
                                            onClicked: backend.setTrackSort(backend.trackSortBy, !backend.trackSortAscending)
                                        }
                                    }

                                    TrackListView {
                                        objectName: "allSongsList"
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        model: backend.tracksModel
                                        sortEnabled: backend.smartFilter === "all"
                                        sortBy: backend.trackSortBy
                                        sortAscending: backend.trackSortAscending
                                        currentTrackId: backend.currentTrackId
                                        isPlaying: backend.playing
                                        appLight: win.appLight
                                        appAccent: win.appAccent
                                        appForeground: win.appForeground
                                        mutedColor: win.mutedColor
                                        selectionColor: win.selectionColor
                                        emptyText: backend.smartFilter === "duplicates"
                                                   ? qsTr("No duplicate tracks found")
                                                   : qsTr("No tracks in this view yet")
                                        onPlayRequested: trackId => backend.playLibraryTrack(trackId)
                                        onFavoriteToggled: trackId => backend.toggleFavorite(trackId)
                                        onPlaylistPickerRequested: trackId => win.openPlaylistPicker(trackId)
                                        onEnqueueRequested: trackId => backend.enqueueTrack(trackId, false)
                                        onInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                                        onSortRequested: col => backend.toggleTrackSort(col)
                                    }
                                }
                            }

                            // Page 3: Albums grid (hover play overlay) + Album detail (gradient hero)
                            Item {
                                StackLayout {
                                    anchors.fill: parent
                                    currentIndex: backend.selectedAlbumTitle === "" ? 0 : 1

                                    // Albums grid
                                    Item {
                                        GridView {
                                            id: albumGrid
                                            anchors.fill: parent
                                            anchors.margins: 20
                                            clip: true
                                            cellWidth: 202
                                            cellHeight: 256
                                            model: backend.albumsModel
                                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                                            delegate: Item {
                                                id: albumCard
                                                required property string title
                                                required property string artist
                                                required property int trackCount
                                                required property int totalDurationSeconds
                                                required property string artworkUrl
                                                required property string artworkAccent

                                                width: albumGrid.cellWidth
                                                height: albumGrid.cellHeight

                                                Rectangle {
                                                    anchors.fill: parent
                                                    anchors.margins: 7
                                                    radius: 10
                                                    color: cardHover.hovered ? win.surfaceColor : win.cardColor
                                                    border.color: cardHover.hovered ? Qt.alpha(win.appAccent, 0.35) : Qt.alpha(win.borderColor, 0.6)
                                                    border.width: 1

                                                    HoverHandler { id: cardHover }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: backend.openAlbum(albumCard.title, albumCard.artist)
                                                    }

                                                    ColumnLayout {
                                                        anchors.fill: parent
                                                        anchors.margins: 10
                                                        spacing: 7

                                                        Item {
                                                            Layout.fillWidth: true
                                                            Layout.preferredHeight: 168

                                                            CoverArt {
                                                                anchors.fill: parent
                                                                artworkUrl: albumCard.artworkUrl
                                                                accentColor: albumCard.artworkAccent
                                                                fallbackAccent: win.appAccent
                                                                cornerRadius: 8
                                                                glyphSize: 38
                                                                decodeSize: 320
                                                            }

                                                            // Spotify-style hover-revealed circular Play overlay button
                                                            Rectangle {
                                                                id: cardPlayFab
                                                                width: 42
                                                                height: 42
                                                                radius: 21
                                                                anchors.right: parent.right
                                                                anchors.bottom: parent.bottom
                                                                anchors.rightMargin: 8
                                                                anchors.bottomMargin: cardHover.hovered ? 8 : 2
                                                                opacity: cardHover.hovered ? 1.0 : 0.0
                                                                visible: opacity > 0.01
                                                                color: win.appAccent
                                                                border.color: Qt.alpha(win.appBackground, 0.45)
                                                                border.width: 1

                                                                Behavior on opacity { NumberAnimation { duration: 140 } }
                                                                Behavior on anchors.bottomMargin { NumberAnimation { duration: 140 } }

                                                                Icon {
                                                                    anchors.centerIn: parent
                                                                    anchors.horizontalCenterOffset: 1
                                                                    name: "play"
                                                                    size: 16
                                                                    color: win.appAccentForeground
                                                                }

                                                                MouseArea {
                                                                    anchors.fill: parent
                                                                    cursorShape: Qt.PointingHandCursor
                                                                    onClicked: mouse => {
                                                                        mouse.accepted = true
                                                                        backend.playAlbum(albumCard.title, albumCard.artist)
                                                                    }
                                                                }
                                                            }
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: albumCard.title
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                            elide: Text.ElideRight
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: albumCard.artist
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Album detail with gradient Hero Header
                                    Item {
                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 20
                                            spacing: 14

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 176
                                                radius: 12
                                                border.color: win.borderColor
                                                border.width: 1
                                                gradient: Gradient {
                                                    orientation: Gradient.Vertical
                                                    GradientStop {
                                                        position: 0.0
                                                        color: Qt.alpha(backend.selectedAlbumAccent !== "" ? backend.selectedAlbumAccent : win.appAccent, win.appLight ? 0.22 : 0.30)
                                                    }
                                                    GradientStop {
                                                        position: 1.0
                                                        color: win.panelColor
                                                    }
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 16
                                                    spacing: 18

                                                    CoverArt {
                                                        Layout.preferredWidth: 142
                                                        Layout.preferredHeight: 142
                                                        artworkUrl: backend.selectedAlbumArtworkUrl
                                                        accentColor: backend.selectedAlbumAccent
                                                        fallbackAccent: win.appAccent
                                                        cornerRadius: 10
                                                        glyphSize: 42
                                                        decodeSize: 320
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 5

                                                        Button {
                                                            flat: true
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.closeAlbum()
                                                            contentItem: RowLayout {
                                                                spacing: 6
                                                                Icon { name: "back"; size: 14; color: win.mutedColor }
                                                                Label { text: qsTr("All albums"); font.pixelSize: 12; color: win.mutedColor }
                                                            }
                                                        }

                                                        Label {
                                                            text: qsTr("ALBUM")
                                                            font.pixelSize: 10
                                                            font.bold: true
                                                            font.letterSpacing: 1.2
                                                            color: win.mutedColor
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: backend.selectedAlbumTitle
                                                            font.pixelSize: 26
                                                            font.bold: true
                                                            color: win.appForeground
                                                            elide: Text.ElideRight
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: backend.selectedAlbumArtist + " · " + qsTr("%Ln tracks", "", backend.detailTracksModel.count)
                                                            font.pixelSize: 13
                                                            color: win.mutedColor
                                                            elide: Text.ElideRight
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.alignment: Qt.AlignBottom
                                                        spacing: 8

                                                        Button {
                                                            id: playAlbumBtn
                                                            highlighted: true
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.playAlbum(backend.selectedAlbumTitle, backend.selectedAlbumArtist)
                                                            contentItem: RowLayout {
                                                                spacing: 8
                                                                Icon { name: "play"; size: 14; color: win.appAccentForeground }
                                                                Label {
                                                                    text: qsTr("Play album")
                                                                    font.pixelSize: 13
                                                                    font.bold: true
                                                                    color: win.appAccentForeground
                                                                }
                                                            }
                                                        }

                                                        Button {
                                                            Layout.fillWidth: true
                                                            text: qsTr("Set cover")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.chooseAlbumCover(backend.selectedAlbumTitle, backend.selectedAlbumArtist)
                                                        }
                                                    }
                                                }
                                            }

                                            TrackListView {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                model: backend.detailTracksModel
                                                showAlbumColumn: false
                                                currentTrackId: backend.currentTrackId
                                                isPlaying: backend.playing
                                                appLight: win.appLight
                                                appAccent: win.appAccent
                                                appForeground: win.appForeground
                                                mutedColor: win.mutedColor
                                                selectionColor: win.selectionColor
                                                onPlayRequested: trackId => backend.playDetailTrack(trackId)
                                                onFavoriteToggled: trackId => backend.toggleFavorite(trackId)
                                                onPlaylistPickerRequested: trackId => win.openPlaylistPicker(trackId)
                                                onEnqueueRequested: trackId => backend.enqueueTrack(trackId, false)
                                                onInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                                            }
                                        }
                                    }
                                }
                            }

                            // Page 4: Artists grid + Artist detail (gradient hero)
                            Item {
                                StackLayout {
                                    anchors.fill: parent
                                    currentIndex: backend.selectedArtistName === "" ? 0 : 1

                                    // Artists grid
                                    Item {
                                        GridView {
                                            id: artistGrid
                                            anchors.fill: parent
                                            anchors.margins: 20
                                            clip: true
                                            cellWidth: 194
                                            cellHeight: 160
                                            model: backend.artistsModel
                                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                                            delegate: Item {
                                                id: artistCard
                                                required property string name
                                                required property int albumCount
                                                required property int trackCount

                                                width: artistGrid.cellWidth
                                                height: artistGrid.cellHeight

                                                Rectangle {
                                                    anchors.fill: parent
                                                    anchors.margins: 7
                                                    radius: 10
                                                    color: artistHover.hovered ? win.surfaceColor : win.cardColor
                                                    border.color: artistHover.hovered ? Qt.alpha(win.appAccent, 0.35) : Qt.alpha(win.borderColor, 0.6)
                                                    border.width: 1

                                                    HoverHandler { id: artistHover }

                                                    MouseArea {
                                                        anchors.fill: parent
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: backend.openArtist(artistCard.name)
                                                    }

                                                    ColumnLayout {
                                                        anchors.fill: parent
                                                        anchors.margins: 14
                                                        spacing: 7

                                                        Rectangle {
                                                            Layout.preferredWidth: 58
                                                            Layout.preferredHeight: 58
                                                            radius: 29
                                                            color: Qt.alpha(win.appAccent, 0.16)
                                                            border.color: Qt.alpha(win.appAccent, 0.45)

                                                            Label {
                                                                anchors.centerIn: parent
                                                                text: artistCard.name.length > 0 ? artistCard.name.charAt(0).toUpperCase() : "A"
                                                                font.pixelSize: 22
                                                                font.bold: true
                                                                color: win.appAccent
                                                            }
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: artistCard.name
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                            elide: Text.ElideRight
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: qsTr("%Ln tracks", "", artistCard.trackCount)
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Artist detail hero
                                    Item {
                                        ColumnLayout {
                                            anchors.fill: parent
                                            anchors.margins: 20
                                            spacing: 14

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 140
                                                radius: 12
                                                border.color: win.borderColor
                                                border.width: 1
                                                gradient: Gradient {
                                                    GradientStop { position: 0.0; color: Qt.alpha(win.appAccent, win.appLight ? 0.18 : 0.25) }
                                                    GradientStop { position: 1.0; color: win.panelColor }
                                                }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 16
                                                    spacing: 16

                                                    Rectangle {
                                                        Layout.preferredWidth: 96
                                                        Layout.preferredHeight: 96
                                                        radius: 48
                                                        color: Qt.alpha(win.appAccent, 0.20)
                                                        border.color: Qt.alpha(win.appAccent, 0.55)
                                                        border.width: 2

                                                        Label {
                                                            anchors.centerIn: parent
                                                            text: backend.selectedArtistName.length > 0 ? backend.selectedArtistName.charAt(0).toUpperCase() : "A"
                                                            font.pixelSize: 36
                                                            font.bold: true
                                                            color: win.appAccent
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 4

                                                        Button {
                                                            flat: true
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.closeArtist()
                                                            contentItem: RowLayout {
                                                                spacing: 6
                                                                Icon { name: "back"; size: 14; color: win.mutedColor }
                                                                Label { text: qsTr("All artists"); font.pixelSize: 12; color: win.mutedColor }
                                                            }
                                                        }

                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: backend.selectedArtistName
                                                            font.pixelSize: 26
                                                            font.bold: true
                                                            color: win.appForeground
                                                            elide: Text.ElideRight
                                                        }

                                                        Label {
                                                            text: qsTr("%Ln tracks", "", backend.detailTracksModel.count)
                                                            font.pixelSize: 12
                                                            color: win.mutedColor
                                                        }
                                                    }

                                                    Button {
                                                        id: playArtistBtn
                                                        Layout.alignment: Qt.AlignBottom
                                                        highlighted: true
                                                        focusPolicy: Qt.NoFocus
                                                        Material.roundedScale: theme.radius
                                                        onClicked: backend.playArtist(backend.selectedArtistName)
                                                        contentItem: RowLayout {
                                                            spacing: 8
                                                            Icon { name: "play"; size: 14; color: win.appAccentForeground }
                                                            Label {
                                                                text: qsTr("Play artist")
                                                                font.pixelSize: 13
                                                                font.bold: true
                                                                color: win.appAccentForeground
                                                            }
                                                        }
                                                    }
                                                }
                                            }

                                            TrackListView {
                                                Layout.fillWidth: true
                                                Layout.fillHeight: true
                                                model: backend.detailTracksModel
                                                currentTrackId: backend.currentTrackId
                                                isPlaying: backend.playing
                                                appLight: win.appLight
                                                appAccent: win.appAccent
                                                appForeground: win.appForeground
                                                mutedColor: win.mutedColor
                                                selectionColor: win.selectionColor
                                                onPlayRequested: trackId => backend.playDetailTrack(trackId)
                                                onFavoriteToggled: trackId => backend.toggleFavorite(trackId)
                                                onPlaylistPickerRequested: trackId => win.openPlaylistPicker(trackId)
                                                onEnqueueRequested: trackId => backend.enqueueTrack(trackId, false)
                                                onInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                                            }
                                        }
                                    }
                                }
                            }

                            // Page 5: Favorites
                            Item {
                                TrackListView {
                                    anchors.fill: parent
                                    anchors.margins: 20
                                    model: backend.favoritesModel
                                    sortEnabled: true
                                    sortBy: backend.trackSortBy
                                    sortAscending: backend.trackSortAscending
                                    currentTrackId: backend.currentTrackId
                                    isPlaying: backend.playing
                                    appLight: win.appLight
                                    appAccent: win.appAccent
                                    appForeground: win.appForeground
                                    mutedColor: win.mutedColor
                                    selectionColor: win.selectionColor
                                    emptyText: qsTr("Click the heart icon on any song to collect your favorites here")
                                    onPlayRequested: trackId => backend.playFavoriteTrack(trackId)
                                    onFavoriteToggled: trackId => backend.toggleFavorite(trackId)
                                    onPlaylistPickerRequested: trackId => win.openPlaylistPicker(trackId)
                                    onEnqueueRequested: trackId => backend.enqueueTrack(trackId, false)
                                    onInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                                    onSortRequested: col => backend.toggleTrackSort(col)
                                }
                            }

                            // Page 6: Playlists (with 2x2 cover collages, rename, M3U import/export, gradient hero)
                            Item {
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 20
                                    spacing: 20

                                    // Left playlist list
                                    ColumnLayout {
                                        Layout.fillWidth: false
                                        Layout.minimumWidth: 264
                                        Layout.preferredWidth: 264
                                        Layout.maximumWidth: 264
                                        Layout.fillHeight: true
                                        spacing: 10

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Button {
                                                id: newPlaylistBtn
                                                Layout.fillWidth: true
                                                text: qsTr("+ New playlist")
                                                highlighted: true
                                                focusPolicy: Qt.NoFocus
                                                Material.roundedScale: theme.radius
                                                onClicked: newPlaylistDialog.open()
                                                contentItem: Label {
                                                    text: newPlaylistBtn.text
                                                    font: newPlaylistBtn.font
                                                    color: win.appAccentForeground
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                }
                                            }

                                            Button {
                                                text: qsTr("Import")
                                                focusPolicy: Qt.NoFocus
                                                Material.roundedScale: theme.radius
                                                ToolTip.visible: hovered
                                                ToolTip.text: qsTr("Import M3U/M3U8 playlist")
                                                onClicked: backend.chooseImportPlaylist()
                                            }
                                        }

                                        ListView {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            clip: true
                                            spacing: 4
                                            model: backend.playlistsModel
                                            delegate: Rectangle {
                                                id: plItem
                                                required property var playlistId
                                                required property string name
                                                required property int trackCount
                                                required property string cover0
                                                required property string cover1
                                                required property string cover2
                                                required property string cover3
                                                readonly property bool selected: playlistId === backend.selectedPlaylistId
                                                readonly property var coverList: [cover0, cover1, cover2, cover3].filter(c => c !== "")

                                                width: ListView.view.width
                                                height: 54
                                                radius: 8
                                                color: selected ? Qt.alpha(win.appAccent, win.appLight ? 0.14 : 0.16)
                                                                : (plHover.hovered ? Qt.alpha(win.selectionColor, 0.5) : "transparent")

                                                HoverHandler { id: plHover }

                                                RowLayout {
                                                    anchors.fill: parent
                                                    anchors.leftMargin: 8
                                                    anchors.rightMargin: 4
                                                    spacing: 8

                                                    PlaylistCollage {
                                                        Layout.preferredWidth: 38
                                                        Layout.preferredHeight: 38
                                                        covers: plItem.coverList
                                                        appAccent: win.appAccent
                                                    }

                                                    Item {
                                                        Layout.fillWidth: true
                                                        Layout.fillHeight: true

                                                        MouseArea {
                                                            anchors.fill: parent
                                                            cursorShape: Qt.PointingHandCursor
                                                            onClicked: backend.selectPlaylist(plItem.playlistId)
                                                        }

                                                        ColumnLayout {
                                                            anchors.fill: parent
                                                            spacing: 1

                                                            Label {
                                                                Layout.fillWidth: true
                                                                text: plItem.name
                                                                font.pixelSize: 13
                                                                font.bold: plItem.selected
                                                                color: plItem.selected ? win.appAccent : win.appForeground
                                                                elide: Text.ElideRight
                                                            }
                                                            Label {
                                                                Layout.fillWidth: true
                                                                text: qsTr("%Ln tracks", "", plItem.trackCount)
                                                                font.pixelSize: 10
                                                                color: win.mutedColor
                                                            }
                                                        }
                                                    }

                                                    ToolButton {
                                                        Layout.preferredWidth: 26
                                                        Layout.preferredHeight: 26
                                                        focusPolicy: Qt.NoFocus
                                                        ToolTip.visible: hovered
                                                        ToolTip.text: qsTr("Rename playlist")
                                                        contentItem: Item {
                                                            Icon { anchors.centerIn: parent; name: "edit"; size: 13; color: win.mutedColor }
                                                        }
                                                        onClicked: {
                                                            win.renamePlaylistId = plItem.playlistId
                                                            win.renamePlaylistInitial = plItem.name
                                                            renamePlaylistDialog.open()
                                                        }
                                                    }

                                                    ToolButton {
                                                        Layout.preferredWidth: 26
                                                        Layout.preferredHeight: 26
                                                        focusPolicy: Qt.NoFocus
                                                        ToolTip.visible: hovered
                                                        ToolTip.text: qsTr("Delete playlist")
                                                        contentItem: Item {
                                                            Icon { anchors.centerIn: parent; name: "close"; size: 13; color: win.mutedColor }
                                                        }
                                                        onClicked: backend.deletePlaylist(plItem.playlistId)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Right playlist detail
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        spacing: 14

                                        Rectangle {
                                            visible: backend.selectedPlaylistId > 0
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 136
                                            radius: 12
                                            border.color: win.borderColor
                                            border.width: 1
                                            gradient: Gradient {
                                                GradientStop { position: 0.0; color: Qt.alpha(win.appAccent, win.appLight ? 0.16 : 0.22) }
                                                GradientStop { position: 1.0; color: win.panelColor }
                                            }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.margins: 16
                                                spacing: 16

                                                PlaylistCollage {
                                                    Layout.preferredWidth: 102
                                                    Layout.preferredHeight: 102
                                                    covers: backend.selectedPlaylistCovers
                                                    appAccent: win.appAccent
                                                    cornerRadius: 8
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 4

                                                    Label {
                                                        text: qsTr("PLAYLIST")
                                                        font.pixelSize: 10
                                                        font.bold: true
                                                        font.letterSpacing: 1.2
                                                        color: win.mutedColor
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: backend.selectedPlaylistName
                                                        font.pixelSize: 24
                                                        font.bold: true
                                                        color: win.appForeground
                                                        elide: Text.ElideRight
                                                    }
                                                    Label {
                                                        text: qsTr("%Ln tracks", "", backend.playlistTracksModel.count)
                                                        font.pixelSize: 12
                                                        color: win.mutedColor
                                                    }
                                                }

                                                Button {
                                                    Layout.alignment: Qt.AlignBottom
                                                    text: qsTr("Export M3U8")
                                                    enabled: backend.playlistTracksModel.count > 0
                                                    focusPolicy: Qt.NoFocus
                                                    Material.roundedScale: theme.radius
                                                    onClicked: backend.chooseExportPlaylist(backend.selectedPlaylistId)
                                                }

                                                Button {
                                                    id: playPlaylistBtn
                                                    Layout.alignment: Qt.AlignBottom
                                                    enabled: backend.playlistTracksModel.count > 0
                                                    highlighted: true
                                                    focusPolicy: Qt.NoFocus
                                                    Material.roundedScale: theme.radius
                                                    onClicked: backend.playPlaylist(backend.selectedPlaylistId)
                                                    contentItem: RowLayout {
                                                        spacing: 8
                                                        Icon { name: "play"; size: 14; color: win.appAccentForeground }
                                                        Label {
                                                            text: qsTr("Play playlist")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appAccentForeground
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        TrackListView {
                                            visible: backend.selectedPlaylistId > 0
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            model: backend.playlistTracksModel
                                            playlistMode: true
                                            currentTrackId: backend.currentTrackId
                                            isPlaying: backend.playing
                                            appLight: win.appLight
                                            appAccent: win.appAccent
                                            appForeground: win.appForeground
                                            mutedColor: win.mutedColor
                                            selectionColor: win.selectionColor
                                            emptyText: qsTr("Use the playlist button on any song to add it here")
                                            onPlayRequested: trackId => backend.playPlaylistTrack(backend.selectedPlaylistId, trackId)
                                            onMoveRequested: (trackId, toIndex) => backend.movePlaylistTrack(backend.selectedPlaylistId, trackId, toIndex)
                                            onRemoveRequested: trackId => backend.removeFromPlaylist(backend.selectedPlaylistId, trackId)
                                        }

                                        Label {
                                            visible: backend.selectedPlaylistId <= 0
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            horizontalAlignment: Text.AlignHCenter
                                            verticalAlignment: Text.AlignVCenter
                                            text: qsTr("Create or select a playlist")
                                            color: win.mutedColor
                                        }
                                    }
                                }
                            }

                            // Page 7: Live Native PCM/FFT & RHI Shader Visualizer
                            Item {
                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: win.fullscreenVisualizer ? 0 : 20
                                    spacing: win.fullscreenVisualizer ? 0 : 12

                                    RowLayout {
                                        visible: !win.fullscreenVisualizer
                                        Layout.fillWidth: true
                                        spacing: 8

                                        Flow {
                                            Layout.fillWidth: true
                                            spacing: 6

                                            Repeater {
                                                model: [
                                                    { id: 0, label: qsTr("Hybrid") },
                                                    { id: 1, label: qsTr("Spectrum") },
                                                    { id: 2, label: qsTr("Scope") },
                                                    { id: 3, label: qsTr("Bloom") },
                                                    { id: 4, label: qsTr("Nebula") },
                                                    { id: 5, label: qsTr("Tunnel") },
                                                    { id: 6, label: qsTr("Bricks") },
                                                    { id: 7, label: qsTr("Nova") },
                                                    { id: 8, label: qsTr("TubeAmp") },
                                                    { id: 9, label: qsTr("Nightrider") },
                                                    { id: 10, label: qsTr("LED Burst") }
                                                ]
                                                delegate: Button {
                                                    id: modeBtn
                                                    required property var modelData
                                                    text: modelData.label
                                                    highlighted: backend.visualizerMode === modelData.id
                                                    focusPolicy: Qt.NoFocus
                                                    implicitHeight: 34
                                                    topInset: 0
                                                    bottomInset: 0
                                                    leftPadding: 10
                                                    rightPadding: 10
                                                    Material.roundedScale: theme.radius
                                                    onClicked: backend.setVisualizerMode(modelData.id)
                                                    contentItem: Label {
                                                        text: modeBtn.text
                                                        font.pixelSize: 12
                                                        font.bold: modeBtn.highlighted
                                                        color: modeBtn.highlighted ? win.appAccentForeground : win.appForeground
                                                        horizontalAlignment: Text.AlignHCenter
                                                        verticalAlignment: Text.AlignVCenter
                                                    }
                                                }
                                            }
                                        }

                                        Button {
                                            id: vizCustomizeBtn
                                            highlighted: win.visualizerCustomizeOpen
                                            focusPolicy: Qt.NoFocus
                                            implicitHeight: 34
                                            topInset: 0
                                            bottomInset: 0
                                            leftPadding: 12
                                            rightPadding: 12
                                            Material.roundedScale: theme.radius
                                            onClicked: win.visualizerCustomizeOpen = !win.visualizerCustomizeOpen
                                            contentItem: RowLayout {
                                                spacing: 6
                                                Icon {
                                                    name: "palette"
                                                    size: 14
                                                    color: vizCustomizeBtn.highlighted ? win.appAccentForeground : win.appForeground
                                                }
                                                Label {
                                                    text: qsTr("Customize")
                                                    font.pixelSize: 12
                                                    font.bold: vizCustomizeBtn.highlighted
                                                    color: vizCustomizeBtn.highlighted ? win.appAccentForeground : win.appForeground
                                                }
                                            }
                                        }

                                        Button {
                                            text: qsTr("Fullscreen")
                                            focusPolicy: Qt.NoFocus
                                            implicitHeight: 34
                                            topInset: 0
                                            bottomInset: 0
                                            leftPadding: 12
                                            rightPadding: 12
                                            Material.roundedScale: theme.radius
                                            onClicked: win.fullscreenVisualizer = true
                                        }
                                    }

                                    // Collapsible Visualizer Studio customization bar
                                    Rectangle {
                                        id: vizStudioPanel
                                        objectName: "vizStudioPanel"
                                        visible: win.visualizerCustomizeOpen && !win.fullscreenVisualizer
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: vizStudioCol.implicitHeight + 24
                                        radius: 10
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        ColumnLayout {
                                            id: vizStudioCol
                                            anchors.fill: parent
                                            anchors.margins: 12
                                            spacing: 10

                                            // Row 1: Color palettes + custom hex
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 10

                                                Label {
                                                    Layout.preferredWidth: 74
                                                    text: qsTr("Colors")
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    color: win.mutedColor
                                                }

                                                Flow {
                                                    Layout.fillWidth: true
                                                    spacing: 6

                                                    Repeater {
                                                        model: [
                                                            { id: "auto", label: qsTr("Album"), c0: win.ambientTint, c1: win.appAccent },
                                                            { id: "theme", label: qsTr("Theme"), c0: win.appAccent, c1: Qt.lighter(win.appAccent, 1.3) },
                                                            { id: "neon", label: qsTr("Neon"), c0: "#00f5d4", c1: "#f15bb5" },
                                                            { id: "sunset", label: qsTr("Sunset"), c0: "#ff595e", c1: "#ffca3a" },
                                                            { id: "aurora", label: qsTr("Aurora"), c0: "#34d399", c1: "#818cf8" },
                                                            { id: "fire", label: qsTr("Inferno"), c0: "#dc2626", c1: "#fde047" },
                                                            { id: "ocean", label: qsTr("Ocean"), c0: "#2563eb", c1: "#a5f3fc" },
                                                            { id: "rainbow", label: qsTr("Prism"), c0: "#ec4899", c1: "#38bdf8" },
                                                            { id: "custom", label: qsTr("Custom"), c0: backend.visualizerCustomColor, c1: backend.visualizerCustomColor }
                                                        ]
                                                        delegate: Button {
                                                            id: palChip
                                                            required property var modelData
                                                            highlighted: backend.visualizerPalette === modelData.id
                                                            focusPolicy: Qt.NoFocus
                                                            implicitHeight: 30
                                                            topInset: 0
                                                            bottomInset: 0
                                                            leftPadding: 10
                                                            rightPadding: 10
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.setVisualizerPalette(modelData.id)
                                                            contentItem: RowLayout {
                                                                spacing: 6
                                                                Rectangle {
                                                                    Layout.preferredWidth: 12
                                                                    Layout.preferredHeight: 12
                                                                    radius: 6
                                                                    border.color: palChip.highlighted ? win.appAccentForeground : Qt.alpha(win.appForeground, 0.25)
                                                                    border.width: 1
                                                                    gradient: Gradient {
                                                                        orientation: Gradient.Horizontal
                                                                        GradientStop { position: 0.0; color: palChip.modelData.c0 }
                                                                        GradientStop { position: 1.0; color: palChip.modelData.c1 }
                                                                    }
                                                                }
                                                                Label {
                                                                    text: palChip.modelData.label
                                                                    font.pixelSize: 11
                                                                    font.bold: palChip.highlighted
                                                                    color: palChip.highlighted ? win.appAccentForeground : win.appForeground
                                                                }
                                                            }
                                                        }
                                                    }

                                                    TextField {
                                                        id: vizCustomHexField
                                                        visible: backend.visualizerPalette === "custom"
                                                        width: 96
                                                        implicitHeight: 30
                                                        placeholderText: "#00f5d4"
                                                        text: backend.visualizerCustomColor
                                                        font.pixelSize: 11
                                                        topPadding: 4
                                                        bottomPadding: 4
                                                        Material.roundedScale: theme.radius
                                                        onAccepted: backend.setVisualizerCustomColor(text)
                                                    }

                                                    Button {
                                                        visible: backend.visualizerPalette === "custom"
                                                        text: qsTr("Apply")
                                                        focusPolicy: Qt.NoFocus
                                                        implicitHeight: 30
                                                        topInset: 0
                                                        bottomInset: 0
                                                        Material.roundedScale: theme.radius
                                                        onClicked: backend.setVisualizerCustomColor(vizCustomHexField.text)
                                                    }
                                                }
                                            }

                                            // Row 2: Style + Sensitivity + Feature toggles (wraps cleanly at any width)
                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 10

                                                Label {
                                                    Layout.preferredWidth: 74
                                                    text: qsTr("Style")
                                                    font.pixelSize: 12
                                                    font.bold: true
                                                    color: win.mutedColor
                                                }

                                                Flow {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    Repeater {
                                                        model: [
                                                            { id: "bars", label: qsTr("Smooth") },
                                                            { id: "mirror", label: qsTr("Mirror") },
                                                            { id: "led", label: qsTr("LED") },
                                                            { id: "glow", label: qsTr("Neon glow") }
                                                        ]
                                                        delegate: Button {
                                                            id: styleChip
                                                            required property var modelData
                                                            text: modelData.label
                                                            highlighted: backend.visualizerBarStyle === modelData.id
                                                            focusPolicy: Qt.NoFocus
                                                            implicitHeight: 28
                                                            topInset: 0
                                                            bottomInset: 0
                                                            leftPadding: 10
                                                            rightPadding: 10
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.setVisualizerBarStyle(modelData.id)
                                                            contentItem: Label {
                                                                text: styleChip.text
                                                                font.pixelSize: 11
                                                                font.bold: styleChip.highlighted
                                                                color: styleChip.highlighted ? win.appAccentForeground : win.appForeground
                                                                horizontalAlignment: Text.AlignHCenter
                                                                verticalAlignment: Text.AlignVCenter
                                                            }
                                                        }
                                                    }

                                                    Row {
                                                        spacing: 6
                                                        height: 28

                                                        Label {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            text: qsTr("Reactivity")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }

                                                        SleekSlider {
                                                            id: vizSensSlider
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 96
                                                            accentColor: win.appAccent
                                                            trackColor: Qt.alpha(win.appForeground, 0.16)
                                                            from: 0.4
                                                            to: 2.2
                                                            stepSize: 0.1
                                                            focusPolicy: Qt.NoFocus
                                                            value: pressed ? value : backend.visualizerSensitivity
                                                            onMoved: backend.setVisualizerSensitivity(value)
                                                        }

                                                        Label {
                                                            anchors.verticalCenter: parent.verticalCenter
                                                            width: 30
                                                            text: backend.visualizerSensitivity.toFixed(1) + "×"
                                                            font.pixelSize: 11
                                                            color: win.appAccent
                                                        }
                                                    }

                                                    CheckBox {
                                                        height: 28
                                                        padding: 2
                                                        text: qsTr("Peaks")
                                                        checked: backend.visualizerPeakCaps
                                                        focusPolicy: Qt.NoFocus
                                                        font.pixelSize: 11
                                                        onToggled: backend.setVisualizerPeakCaps(checked)
                                                    }

                                                    CheckBox {
                                                        height: 28
                                                        padding: 2
                                                        text: qsTr("Spin")
                                                        checked: backend.visualizerBloomSpin
                                                        focusPolicy: Qt.NoFocus
                                                        font.pixelSize: 11
                                                        onToggled: backend.setVisualizerBloomSpin(checked)
                                                    }

                                                    CheckBox {
                                                        height: 28
                                                        padding: 2
                                                        text: qsTr("Stage glow")
                                                        checked: backend.visualizerShowGrid
                                                        focusPolicy: Qt.NoFocus
                                                        font.pixelSize: 11
                                                        onToggled: backend.setVisualizerShowGrid(checked)
                                                    }

                                                    CheckBox {
                                                        height: 28
                                                        padding: 2
                                                        text: qsTr("Lyrics")
                                                        checked: backend.visualizerLyricsOverlay
                                                        focusPolicy: Qt.NoFocus
                                                        font.pixelSize: 11
                                                        onToggled: backend.setVisualizerLyricsOverlay(checked)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    Rectangle {
                                        id: vizStage
                                        readonly property bool lyricsOverlayActive: backend.visualizerLyricsOverlay
                                                                                    && backend.lyricsModel.hasLyrics
                                                                                    && backend.lyricsModel.synced
                                                                                    && backend.lyricsModel.activeLine !== ""
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: win.fullscreenVisualizer ? 0 : 10
                                        clip: true
                                        color: win.appBackground
                                        border.color: win.fullscreenVisualizer ? "transparent" : Qt.alpha(visualizer.primaryColor, 0.42)
                                        border.width: win.fullscreenVisualizer ? 0 : 1

                                        VisualizerView {
                                            id: visualizer
                                            objectName: "visualizer"
                                            anchors.fill: parent
                                            engine: backend.audioEngine
                                            accent: backend.visualizerPalette === "theme"
                                                    ? win.appAccent
                                                    : (backend.currentArtworkAccent !== "" ? backend.currentArtworkAccent : win.appAccent)
                                            background: win.appBackground
                                            mode: backend.visualizerMode
                                            reducedMotion: backend.reducedMotion
                                            colorPalette: backend.visualizerPalette
                                            customColor: backend.visualizerCustomColor
                                            sensitivity: backend.visualizerSensitivity
                                            barStyle: backend.visualizerBarStyle
                                            peakCaps: backend.visualizerPeakCaps
                                            showGrid: backend.visualizerShowGrid
                                            bloomSpin: backend.visualizerBloomSpin
                                            trackTitle: backend.hasCurrentTrack ? backend.currentTitle : ""
                                            trackArtist: backend.hasCurrentTrack ? backend.currentArtist : ""
                                            hideCenterBanner: vizStage.lyricsOverlayActive
                                            active: win.currentView === 5 && win.visible && !win.miniPlayer
                                            visible: backend.visualizerMode !== 4 && backend.visualizerMode !== 5
                                        }

                                        // GPU RHI fragment shader modes (Nebula & Tunnel)
                                        Loader {
                                            anchors.fill: parent
                                            active: (backend.visualizerMode === 4 || backend.visualizerMode === 5)
                                                    && win.currentView === 5 && win.visible && !win.miniPlayer
                                            sourceComponent: ShaderEffect {
                                                property real uTime: visualizer.shaderTime
                                                property real uBass: visualizer.bassLevel
                                                property real uMid: visualizer.midLevel
                                                property real uTreble: visualizer.trebleLevel
                                                property real uRms: visualizer.rmsLevel
                                                property real uAspect: height > 0 ? width / height : 1.0
                                                property color uAccent: visualizer.primaryColor
                                                property color uBg: win.appBackground
                                                fragmentShader: backend.visualizerMode === 4
                                                                ? "qrc:/shaders/nebula.frag.qsb"
                                                                : "qrc:/shaders/tunnel.frag.qsb"
                                            }
                                        }

                                        // Concert-style popping & fading synchronized lyrics overlay
                                        Item {
                                            id: vizLyricsOverlay
                                            objectName: "vizLyricsOverlay"
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.verticalCenter: parent.verticalCenter
                                            anchors.verticalCenterOffset: win.fullscreenVisualizer ? -36 : 0
                                            height: vizLyricsCol.implicitHeight + 36
                                            visible: vizStage.lyricsOverlayActive
                                            enabled: false

                                            property real popOffset: 0

                                            Connections {
                                                target: backend.lyricsModel
                                                function onActiveIndexChanged() {
                                                    if (!vizStage.lyricsOverlayActive)
                                                        return
                                                    lyricPopAnim.stop()
                                                    if (backend.reducedMotion) {
                                                        vizActiveLyric.opacity = 1.0
                                                        vizActiveLyric.scale = 1.0
                                                        vizLyricsOverlay.popOffset = 0
                                                    } else {
                                                        lyricPopAnim.start()
                                                    }
                                                }
                                            }

                                            ParallelAnimation {
                                                id: lyricPopAnim
                                                NumberAnimation {
                                                    target: vizActiveLyric
                                                    property: "opacity"
                                                    from: 0.0
                                                    to: 1.0
                                                    duration: 300
                                                    easing.type: Easing.OutCubic
                                                }
                                                NumberAnimation {
                                                    target: vizActiveLyric
                                                    property: "scale"
                                                    from: 0.90
                                                    to: 1.0
                                                    duration: 320
                                                    easing.type: Easing.OutBack
                                                }
                                                NumberAnimation {
                                                    target: vizLyricsOverlay
                                                    property: "popOffset"
                                                    from: 16
                                                    to: 0
                                                    duration: 300
                                                    easing.type: Easing.OutCubic
                                                }
                                            }

                                            // Soft translucent vignette pill so lyrics stay crisp over any visualizer palette
                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: Math.min(vizStage.width - 64, Math.max(360, vizLyricsCol.implicitWidth + 64))
                                                height: vizLyricsCol.implicitHeight + 36
                                                radius: 18
                                                color: Qt.alpha(win.appBackground, win.appLight ? 0.68 : 0.54)
                                                border.color: Qt.alpha(visualizer.primaryColor, 0.28)
                                                border.width: 1
                                            }

                                            ColumnLayout {
                                                id: vizLyricsCol
                                                anchors.centerIn: parent
                                                width: Math.min(vizStage.width - 112, 760)
                                                spacing: win.fullscreenVisualizer ? 12 : 8

                                                Label {
                                                    visible: backend.lyricsModel.previousLine !== ""
                                                    Layout.fillWidth: true
                                                    horizontalAlignment: Text.AlignHCenter
                                                    wrapMode: Text.Wrap
                                                    text: backend.lyricsModel.previousLine
                                                    font.pixelSize: win.fullscreenVisualizer ? 18 : 14
                                                    color: Qt.alpha(win.appForeground, 0.34)
                                                }

                                                Label {
                                                    id: vizActiveLyric
                                                    Layout.fillWidth: true
                                                    horizontalAlignment: Text.AlignHCenter
                                                    wrapMode: Text.Wrap
                                                    text: backend.lyricsModel.activeLine
                                                    font.pixelSize: win.fullscreenVisualizer ? 34 : 24
                                                    font.bold: true
                                                    color: win.appLight ? win.appForeground : "#ffffff"
                                                    transform: Translate { y: vizLyricsOverlay.popOffset }
                                                }

                                                Label {
                                                    visible: backend.lyricsModel.nextLine !== ""
                                                    Layout.fillWidth: true
                                                    horizontalAlignment: Text.AlignHCenter
                                                    wrapMode: Text.Wrap
                                                    text: backend.lyricsModel.nextLine
                                                    font.pixelSize: win.fullscreenVisualizer ? 19 : 15
                                                    color: Qt.alpha(visualizer.primaryColor, 0.62)
                                                }
                                            }
                                        }

                                        // Fullscreen track HUD
                                        Rectangle {
                                            visible: win.fullscreenVisualizer
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            anchors.bottom: parent.bottom
                                            anchors.margins: 24
                                            height: 76
                                            radius: 12
                                            color: Qt.alpha(win.appBackground, 0.80)
                                            border.color: Qt.alpha(win.appAccent, 0.35)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 16
                                                anchors.rightMargin: 16
                                                spacing: 14

                                                CoverArt {
                                                    Layout.preferredWidth: 48
                                                    Layout.preferredHeight: 48
                                                    artworkUrl: backend.currentArtworkUrl
                                                    accentColor: backend.currentArtworkAccent
                                                    fallbackAccent: win.appAccent
                                                    decodeSize: 96
                                                }

                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 2
                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: backend.hasCurrentTrack ? backend.currentTitle : qsTr("Nothing playing")
                                                        font.pixelSize: 15
                                                        font.bold: true
                                                        color: win.appForeground
                                                        elide: Text.ElideRight
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: backend.hasCurrentTrack
                                                              ? (backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist"))
                                                              : ""
                                                        font.pixelSize: 12
                                                        color: win.mutedColor
                                                        elide: Text.ElideRight
                                                    }
                                                }

                                                ToolButton {
                                                    Layout.preferredWidth: 34
                                                    Layout.preferredHeight: 34
                                                    focusPolicy: Qt.NoFocus
                                                    ToolTip.visible: hovered
                                                    ToolTip.text: qsTr("Lyrics")
                                                    contentItem: Item {
                                                        Icon {
                                                            anchors.centerIn: parent
                                                            name: "lyrics"
                                                            size: 16
                                                            color: backend.visualizerLyricsOverlay ? win.appAccent : win.mutedColor
                                                        }
                                                    }
                                                    onClicked: backend.setVisualizerLyricsOverlay(!backend.visualizerLyricsOverlay)
                                                }

                                                ToolButton {
                                                    Layout.preferredWidth: 34
                                                    Layout.preferredHeight: 34
                                                    enabled: backend.hasCurrentTrack
                                                    focusPolicy: Qt.NoFocus
                                                    contentItem: Item {
                                                        Icon { anchors.centerIn: parent; name: "prev"; size: 15; color: win.appForeground }
                                                    }
                                                    onClicked: backend.previousTrack()
                                                }

                                                Button {
                                                    id: fsPlayBtn
                                                    implicitWidth: 38
                                                    implicitHeight: 38
                                                    Layout.minimumWidth: 38
                                                    Layout.preferredWidth: 38
                                                    Layout.maximumWidth: 38
                                                    Layout.preferredHeight: 38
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
                                                    focusPolicy: Qt.NoFocus
                                                    background: Rectangle {
                                                        radius: 19
                                                        color: win.appAccent
                                                    }
                                                    contentItem: Item {
                                                        Icon {
                                                            anchors.centerIn: parent
                                                            anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                                                            name: backend.playing ? "pause" : "play"
                                                            size: 15
                                                            color: win.appAccentForeground
                                                        }
                                                    }
                                                    onClicked: backend.togglePlayback()
                                                }

                                                ToolButton {
                                                    Layout.preferredWidth: 34
                                                    Layout.preferredHeight: 34
                                                    focusPolicy: Qt.NoFocus
                                                    ToolTip.visible: hovered
                                                    ToolTip.text: qsTr("Lyrics")
                                                    contentItem: Item {
                                                        Icon {
                                                            anchors.centerIn: parent
                                                            name: "lyrics"
                                                            size: 16
                                                            color: backend.visualizerLyricsOverlay ? win.appAccent : win.mutedColor
                                                        }
                                                    }
                                                    onClicked: backend.setVisualizerLyricsOverlay(!backend.visualizerLyricsOverlay)
                                                }

                                                ToolButton {
                                                    Layout.preferredWidth: 34
                                                    Layout.preferredHeight: 34
                                                    enabled: backend.hasCurrentTrack
                                                    focusPolicy: Qt.NoFocus
                                                    contentItem: Item {
                                                        Icon { anchors.centerIn: parent; name: "next"; size: 15; color: win.appForeground }
                                                    }
                                                    onClicked: backend.nextTrack()
                                                }

                                                Button {
                                                    text: qsTr("Exit fullscreen (Esc)")
                                                    focusPolicy: Qt.NoFocus
                                                    Material.roundedScale: theme.radius
                                                    onClicked: win.fullscreenVisualizer = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }

                            // Page 8: Settings
                            Item {
                                Flickable {
                                    anchors.fill: parent
                                    anchors.margins: 24
                                    contentWidth: width
                                    contentHeight: settingsCol.implicitHeight
                                    clip: true

                                    ColumnLayout {
                                        id: settingsCol
                                        width: parent.width
                                        spacing: 20

                                        // Appearance & Theme Customizer Card
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: themeCard.implicitHeight + 36
                                            radius: 10
                                            color: win.panelColor
                                            border.color: win.borderColor

                                            ColumnLayout {
                                                id: themeCard
                                                anchors.fill: parent
                                                anchors.margins: 18
                                                spacing: 14

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 12

                                                    Rectangle {
                                                        Layout.preferredWidth: 38
                                                        Layout.preferredHeight: 38
                                                        radius: 19
                                                        color: Qt.alpha(win.appAccent, 0.16)
                                                        border.color: Qt.alpha(win.appAccent, 0.45)

                                                        Icon {
                                                            anchors.centerIn: parent
                                                            name: "palette"
                                                            size: 19
                                                            color: win.appAccent
                                                        }
                                                    }

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 2

                                                        Label {
                                                            text: qsTr("Appearance & theme")
                                                            font.pixelSize: 16
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Follow your active desktop palette or customize Omelody's appearance and accent color.")
                                                            font.pixelSize: 12
                                                            color: win.mutedColor
                                                        }
                                                    }
                                                }

                                                // Surface mode selector
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    Label {
                                                        Layout.preferredWidth: 112
                                                        text: qsTr("Mode")
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                        color: win.appForeground
                                                    }

                                                    RowLayout {
                                                        spacing: 6
                                                        Repeater {
                                                            model: [
                                                                { id: "desktop", label: qsTr("Desktop") },
                                                                { id: "dark", label: qsTr("Dark") },
                                                                { id: "amoled", label: qsTr("AMOLED") },
                                                                { id: "light", label: qsTr("Light") }
                                                            ]
                                                            delegate: Button {
                                                                id: themeModeBtn
                                                                required property var modelData
                                                                text: modelData.label
                                                                highlighted: backend.themeMode === modelData.id
                                                                focusPolicy: Qt.NoFocus
                                                                Material.roundedScale: theme.radius
                                                                onClicked: backend.setThemeMode(modelData.id)
                                                                contentItem: Label {
                                                                    text: themeModeBtn.text
                                                                    font.pixelSize: 12
                                                                    font.bold: themeModeBtn.highlighted
                                                                    color: themeModeBtn.highlighted ? win.appAccentForeground : win.appForeground
                                                                    horizontalAlignment: Text.AlignHCenter
                                                                    verticalAlignment: Text.AlignVCenter
                                                                }
                                                            }
                                                        }
                                                    }
                                                    Item { Layout.fillWidth: true }
                                                }

                                                // Accent color swatches + custom hex input
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    Label {
                                                        Layout.preferredWidth: 112
                                                        text: qsTr("Accent color")
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                        color: win.appForeground
                                                    }

                                                    Flow {
                                                        Layout.fillWidth: true
                                                        spacing: 8

                                                        // Follow desktop accent reset pill
                                                        Button {
                                                            id: desktopAccentBtn
                                                            highlighted: backend.customAccent === ""
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: {
                                                                backend.setCustomAccent("")
                                                                customHexField.text = ""
                                                            }
                                                            contentItem: RowLayout {
                                                                spacing: 6
                                                                Item { Layout.fillWidth: true }
                                                                Rectangle {
                                                                    Layout.preferredWidth: 10
                                                                    Layout.preferredHeight: 10
                                                                    radius: 5
                                                                    color: theme.accent
                                                                    border.color: desktopAccentBtn.highlighted ? win.appAccentForeground : "transparent"
                                                                    border.width: 1
                                                                }
                                                                Label {
                                                                    text: qsTr("Desktop")
                                                                    font.pixelSize: 12
                                                                    font.bold: desktopAccentBtn.highlighted
                                                                    color: desktopAccentBtn.highlighted ? win.appAccentForeground : win.appForeground
                                                                }
                                                                Item { Layout.fillWidth: true }
                                                            }
                                                        }

                                                        Repeater {
                                                            model: [
                                                                "#1db954",
                                                                "#fa2d48",
                                                                "#a855f7",
                                                                "#38bdf8",
                                                                "#fb923c",
                                                                "#ffd60a",
                                                                "#34d399",
                                                                "#ec4899"
                                                            ]
                                                            delegate: Item {
                                                                id: swatchItem
                                                                required property string modelData
                                                                readonly property bool selected: backend.customAccent.toLowerCase() === modelData.toLowerCase()

                                                                width: 32
                                                                height: 44

                                                                Rectangle {
                                                                    anchors.centerIn: parent
                                                                    width: swatchItem.selected ? 30 : 24
                                                                    height: swatchItem.selected ? 30 : 24
                                                                    radius: width / 2
                                                                    color: swatchItem.modelData
                                                                    border.color: swatchItem.selected ? win.appForeground : Qt.alpha(win.appForeground, 0.25)
                                                                    border.width: swatchItem.selected ? 2.5 : 1

                                                                    MouseArea {
                                                                        anchors.fill: parent
                                                                        cursorShape: Qt.PointingHandCursor
                                                                        onClicked: {
                                                                            backend.setCustomAccent(swatchItem.modelData)
                                                                            customHexField.text = swatchItem.modelData
                                                                        }
                                                                    }
                                                                }
                                                            }
                                                        }

                                                        TextField {
                                                            id: customHexField
                                                            width: 102
                                                            placeholderText: "#1db954"
                                                            text: backend.customAccent
                                                            font.pixelSize: 12
                                                            Material.roundedScale: theme.radius
                                                            onAccepted: backend.setCustomAccent(text)
                                                        }

                                                        Button {
                                                            text: qsTr("Apply")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.setCustomAccent(customHexField.text)
                                                        }
                                                    }
                                                }

                                                // Ambient album-art glow toggle
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("Album-art ambient glow")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Softly tints the library header with the dominant color of the currently playing cover.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }

                                                    Switch {
                                                        checked: backend.ambientGlow
                                                        focusPolicy: Qt.NoFocus
                                                        onToggled: backend.setAmbientGlow(checked)
                                                    }
                                                }
                                            }
                                        }

                                        // Library folders card
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: foldersCard.implicitHeight + 36
                                            radius: 10
                                            color: win.panelColor
                                            border.color: win.borderColor

                                            ColumnLayout {
                                                id: foldersCard
                                                anchors.fill: parent
                                                anchors.margins: 18
                                                spacing: 10

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 2
                                                        Label {
                                                            text: qsTr("Music folders")
                                                            font.pixelSize: 16
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Folders are indexed read-only and watched automatically. Source files are never modified.")
                                                            font.pixelSize: 12
                                                            color: win.mutedColor
                                                        }
                                                    }
                                                    Button {
                                                        id: settingsAddFolderBtn
                                                        text: qsTr("Add folder")
                                                        highlighted: true
                                                        focusPolicy: Qt.NoFocus
                                                        Material.roundedScale: theme.radius
                                                        onClicked: backend.chooseFolder()
                                                        contentItem: Label {
                                                            text: settingsAddFolderBtn.text
                                                            font: settingsAddFolderBtn.font
                                                            color: win.appAccentForeground
                                                            horizontalAlignment: Text.AlignHCenter
                                                            verticalAlignment: Text.AlignVCenter
                                                        }
                                                    }
                                                }

                                                Repeater {
                                                    model: backend.sourcesModel
                                                    delegate: RowLayout {
                                                        id: settingSrcRow
                                                        required property var sourceId
                                                        required property string name
                                                        required property string path
                                                        required property int trackCount

                                                        Layout.fillWidth: true
                                                        spacing: 10

                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 1
                                                            Label {
                                                                Layout.fillWidth: true
                                                                text: settingSrcRow.path
                                                                font.pixelSize: 13
                                                                color: win.appForeground
                                                                elide: Text.ElideMiddle
                                                            }
                                                            Label {
                                                                text: qsTr("%Ln tracks", "", settingSrcRow.trackCount)
                                                                font.pixelSize: 11
                                                                color: win.mutedColor
                                                            }
                                                        }

                                                        Button {
                                                            text: qsTr("Rescan")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.rescanSource(settingSrcRow.sourceId)
                                                        }
                                                        Button {
                                                            text: qsTr("Remove")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.removeSource(settingSrcRow.sourceId)
                                                        }
                                                    }
                                                }
                                            }
                                        }

                                        // Metadata, artwork & synced lyrics card
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: artCard.implicitHeight + 36
                                            radius: 10
                                            color: win.panelColor
                                            border.color: win.borderColor

                                            ColumnLayout {
                                                id: artCard
                                                anchors.fill: parent
                                                anchors.margins: 18
                                                spacing: 14

                                                Label {
                                                    text: qsTr("Metadata, artwork & lyrics")
                                                    font.pixelSize: 16
                                                    font.bold: true
                                                    color: win.appForeground
                                                }

                                                // 0. Automatic check on launch
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("Check for missing metadata on launch")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Quietly checks on startup for unknown albums, missing covers, and missing synced lyrics, fetching only what is missing.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }

                                                    Switch {
                                                        checked: backend.autoFetchMissingOnLaunch
                                                        focusPolicy: Qt.NoFocus
                                                        onToggled: backend.setAutoFetchMissingOnLaunch(checked)
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Qt.alpha(win.selectionColor, 0.5)
                                                }

                                                // 1. Missing album artwork
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    Label {
                                                        text: qsTr("Missing album art")
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                        color: win.appForeground
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("Embedded and local sidecar artwork stay offline. This manual action runs fast parallel lookups across Deezer and iTunes, caching high-resolution covers locally.")
                                                        font.pixelSize: 11
                                                        color: win.mutedColor
                                                    }
                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 10

                                                        Button {
                                                            id: fetchArtBtn
                                                            text: backend.fetchingArtwork
                                                                  ? qsTr("Fetching %1 / %2…").arg(backend.artworkProgressCurrent).arg(backend.artworkProgressTotal)
                                                                  : qsTr("Fetch missing artwork")
                                                            enabled: !backend.fetchingArtwork && backend.totalTrackCount > 0
                                                            highlighted: true
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.fetchMissingArtwork()
                                                            contentItem: Label {
                                                                text: fetchArtBtn.text
                                                                font: fetchArtBtn.font
                                                                color: win.appAccentForeground
                                                                horizontalAlignment: Text.AlignHCenter
                                                                verticalAlignment: Text.AlignVCenter
                                                            }
                                                        }

                                                        Button {
                                                            visible: backend.fetchingArtwork
                                                            text: qsTr("Cancel")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.cancelArtworkFetch()
                                                        }

                                                        Button {
                                                            text: qsTr("Clean artwork cache")
                                                            enabled: !backend.fetchingArtwork
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.pruneArtworkCache()
                                                        }
                                                    }
                                                    ProgressBar {
                                                        visible: backend.fetchingArtwork && backend.artworkProgressTotal > 0
                                                        Layout.fillWidth: true
                                                        from: 0
                                                        to: Math.max(1, backend.artworkProgressTotal)
                                                        value: backend.artworkProgressCurrent
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Qt.alpha(win.selectionColor, 0.5)
                                                }

                                                // 2. Unknown album metadata matcher
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    Label {
                                                        text: qsTr("Unknown album matching")
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                        color: win.appForeground
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("Links tracks missing album or artist tags to their real album, year, track number, and cover art using duration-verified Deezer & iTunes lookups. Source files stay untouched.")
                                                        font.pixelSize: 11
                                                        color: win.mutedColor
                                                    }
                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 10

                                                        Button {
                                                            id: matchMetaBtn
                                                            text: backend.matchingMetadata
                                                                  ? qsTr("Matching %1 / %2…").arg(backend.metadataProgressCurrent).arg(backend.metadataProgressTotal)
                                                                  : qsTr("Match unknown albums")
                                                            enabled: !backend.matchingMetadata && backend.totalTrackCount > 0
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.matchUnknownAlbums()
                                                        }

                                                        Button {
                                                            visible: backend.matchingMetadata
                                                            text: qsTr("Cancel")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.cancelMetadataMatch()
                                                        }
                                                    }
                                                    ProgressBar {
                                                        visible: backend.matchingMetadata && backend.metadataProgressTotal > 0
                                                        Layout.fillWidth: true
                                                        from: 0
                                                        to: Math.max(1, backend.metadataProgressTotal)
                                                        value: backend.metadataProgressCurrent
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Qt.alpha(win.selectionColor, 0.5)
                                                }

                                                // 3. Synced lyrics via LRCLIB
                                                ColumnLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 10

                                                        ColumnLayout {
                                                            Layout.fillWidth: true
                                                            spacing: 1
                                                            Label {
                                                                text: qsTr("Auto-fetch synced lyrics")
                                                                font.pixelSize: 13
                                                                font.bold: true
                                                                color: win.appForeground
                                                            }
                                                            Label {
                                                                Layout.fillWidth: true
                                                                wrapMode: Text.Wrap
                                                                text: qsTr("Automatically fetches timestamped live follow-along lyrics from LRCLIB when playing tracks without local .lrc files, caching them locally.")
                                                                font.pixelSize: 11
                                                                color: win.mutedColor
                                                            }
                                                        }

                                                        Switch {
                                                            checked: backend.autoFetchLyrics
                                                            focusPolicy: Qt.NoFocus
                                                            onToggled: backend.setAutoFetchLyrics(checked)
                                                        }
                                                    }

                                                    RowLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 10

                                                        Button {
                                                            id: fetchLyricsBatchBtn
                                                            text: backend.fetchingLyricsBatch
                                                                  ? qsTr("Fetching lyrics %1 / %2…").arg(backend.lyricsProgressCurrent).arg(backend.lyricsProgressTotal)
                                                                  : qsTr("Fetch missing lyrics")
                                                            enabled: !backend.fetchingLyricsBatch && backend.totalTrackCount > 0
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.fetchMissingLyrics()
                                                        }

                                                        Button {
                                                            visible: backend.fetchingLyricsBatch
                                                            text: qsTr("Cancel")
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.cancelLyricsFetch()
                                                        }
                                                    }
                                                    ProgressBar {
                                                        visible: backend.fetchingLyricsBatch && backend.lyricsProgressTotal > 0
                                                        Layout.fillWidth: true
                                                        from: 0
                                                        to: Math.max(1, backend.lyricsProgressTotal)
                                                        value: backend.lyricsProgressCurrent
                                                    }
                                                }
                                            }
                                        }

                                        // Audio playback & output card
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: audioCard.implicitHeight + 36
                                            radius: 10
                                            color: win.panelColor
                                            border.color: win.borderColor

                                            ColumnLayout {
                                                id: audioCard
                                                anchors.fill: parent
                                                anchors.margins: 18
                                                spacing: 14

                                                Label {
                                                    text: qsTr("Audio & playback")
                                                    font.pixelSize: 16
                                                    font.bold: true
                                                    color: win.appForeground
                                                }

                                                // Output device row
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("Output device")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            text: qsTr("Switches audio output live via PipeWire or PulseAudio.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }

                                                    ComboBox {
                                                        id: outputDeviceBox
                                                        Layout.preferredWidth: 260
                                                        model: backend.outputDevices
                                                        textRole: "name"
                                                        currentIndex: backend.outputDeviceIndex
                                                        focusPolicy: Qt.NoFocus
                                                        Material.roundedScale: theme.radius
                                                        onActivated: index => backend.setOutputDeviceByIndex(index)
                                                    }

                                                    ToolButton {
                                                        id: refreshOutBtn
                                                        Layout.preferredWidth: 34
                                                        Layout.preferredHeight: 34
                                                        focusPolicy: Qt.NoFocus
                                                        ToolTip.visible: hovered
                                                        ToolTip.text: qsTr("Refresh output devices")
                                                        contentItem: Item {
                                                            Icon {
                                                                anchors.centerIn: parent
                                                                name: "refresh"
                                                                size: 15
                                                                color: refreshOutBtn.hovered ? win.appAccent : win.mutedColor
                                                            }
                                                        }
                                                        onClicked: backend.refreshOutputDevices()
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Qt.alpha(win.selectionColor, 0.5)
                                                }

                                                // Gapless playback toggle
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("Gapless playback")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Pre-queues the next track for seamless album transitions. Turning on crossfade disables gapless mode.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }

                                                    Switch {
                                                        checked: backend.gapless
                                                        focusPolicy: Qt.NoFocus
                                                        onToggled: backend.setGapless(checked)
                                                    }
                                                }

                                                // Crossfade slider
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    Label {
                                                        Layout.preferredWidth: 110
                                                        text: qsTr("Crossfade")
                                                        font.pixelSize: 13
                                                        color: win.appForeground
                                                    }

                                                    SleekSlider {
                                                        id: crossfadeSlider
                                                        Layout.fillWidth: true
                                                        accentColor: win.appAccent
                                                        trackColor: Qt.alpha(win.appForeground, 0.16)
                                                        from: 0
                                                        to: 12
                                                        stepSize: 0.5
                                                        focusPolicy: Qt.NoFocus
                                                        value: pressed ? value : backend.crossfadeSeconds
                                                        onMoved: backend.setCrossfadeSeconds(value)
                                                    }

                                                    Label {
                                                        Layout.preferredWidth: 52
                                                        horizontalAlignment: Text.AlignRight
                                                        text: backend.crossfadeSeconds > 0.1
                                                              ? backend.crossfadeSeconds.toFixed(1) + " s"
                                                              : qsTr("Off")
                                                        font.pixelSize: 12
                                                        color: backend.crossfadeSeconds > 0.1 ? win.appAccent : win.mutedColor
                                                    }
                                                }

                                                Rectangle {
                                                    Layout.fillWidth: true
                                                    Layout.preferredHeight: 1
                                                    color: Qt.alpha(win.selectionColor, 0.5)
                                                }

                                                // ReplayGain mode + preamp
                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 8

                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("ReplayGain")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            text: qsTr("Normalizes loudness using embedded ReplayGain tags with peak limiting.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }

                                                    Repeater {
                                                        model: [
                                                            { id: "off", label: qsTr("Off") },
                                                            { id: "track", label: qsTr("Track") },
                                                            { id: "album", label: qsTr("Album") }
                                                        ]
                                                        delegate: Button {
                                                            id: rgBtn
                                                            required property var modelData
                                                            text: modelData.label
                                                            highlighted: backend.replayGainMode === modelData.id
                                                            focusPolicy: Qt.NoFocus
                                                            Material.roundedScale: theme.radius
                                                            onClicked: backend.setReplayGainMode(modelData.id)
                                                            contentItem: Label {
                                                                text: rgBtn.text
                                                                font: rgBtn.font
                                                                color: rgBtn.highlighted ? win.appAccentForeground : win.appForeground
                                                                horizontalAlignment: Text.AlignHCenter
                                                                verticalAlignment: Text.AlignVCenter
                                                            }
                                                        }
                                                    }
                                                }

                                                RowLayout {
                                                    visible: backend.replayGainMode !== "off"
                                                    Layout.fillWidth: true
                                                    spacing: 10

                                                    Label {
                                                        Layout.preferredWidth: 110
                                                        text: qsTr("Preamp")
                                                        font.pixelSize: 13
                                                        color: win.appForeground
                                                    }

                                                    SleekSlider {
                                                        id: preampSlider
                                                        Layout.fillWidth: true
                                                        accentColor: win.appAccent
                                                        trackColor: Qt.alpha(win.appForeground, 0.16)
                                                        from: -12
                                                        to: 12
                                                        stepSize: 0.5
                                                        focusPolicy: Qt.NoFocus
                                                        value: pressed ? value : backend.replayGainPreamp
                                                        onMoved: backend.setReplayGainPreamp(value)
                                                    }

                                                    Label {
                                                        Layout.preferredWidth: 52
                                                        horizontalAlignment: Text.AlignRight
                                                        text: (backend.replayGainPreamp > 0.05 ? "+" : "") + backend.replayGainPreamp.toFixed(1) + " dB"
                                                        font.pixelSize: 12
                                                        color: win.mutedColor
                                                    }
                                                }
                                            }
                                        }

                                        // Equalizer card
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: settingsEq.implicitHeight + 36
                                            radius: 10
                                            color: win.panelColor
                                            border.color: win.borderColor

                                            EqualizerPanel {
                                                id: settingsEq
                                                anchors.fill: parent
                                                anchors.margins: 18
                                                appAccent: win.appAccent
                                                mutedColor: win.mutedColor
                                            }
                                        }

                                        // Experience & notifications card
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: expCard.implicitHeight + 36
                                            radius: 10
                                            color: win.panelColor
                                            border.color: win.borderColor

                                            ColumnLayout {
                                                id: expCard
                                                anchors.fill: parent
                                                anchors.margins: 18
                                                spacing: 12

                                                Label {
                                                    text: qsTr("Experience")
                                                    font.pixelSize: 16
                                                    font.bold: true
                                                    color: win.appForeground
                                                }

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("Desktop notifications")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Announces track changes with cover art when Omelody is in the background.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }
                                                    Switch {
                                                        checked: backend.notificationsEnabled
                                                        focusPolicy: Qt.NoFocus
                                                        onToggled: backend.setNotificationsEnabled(checked)
                                                    }
                                                }

                                                RowLayout {
                                                    Layout.fillWidth: true
                                                    spacing: 10
                                                    ColumnLayout {
                                                        Layout.fillWidth: true
                                                        spacing: 1
                                                        Label {
                                                            text: qsTr("Reduced motion")
                                                            font.pixelSize: 13
                                                            font.bold: true
                                                            color: win.appForeground
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            wrapMode: Text.Wrap
                                                            text: qsTr("Calms visualizer frame rate and shader animation speed.")
                                                            font.pixelSize: 11
                                                            color: win.mutedColor
                                                        }
                                                    }
                                                    Switch {
                                                        checked: backend.reducedMotion
                                                        focusPolicy: Qt.NoFocus
                                                        onToggled: backend.setReducedMotion(checked)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Now Playing Detail Pane (Spotify-style right panel)
                NowPlayingPane {
                    visible: win.nowPlayingOpen && !win.fullscreenVisualizer
                    Layout.preferredWidth: 300
                    Layout.fillHeight: true
                    panelColor: win.panelColor
                    surfaceColor: win.surfaceColor
                    borderColor: win.borderColor
                    appAccent: win.appAccent
                    appForeground: win.appForeground
                    mutedColor: win.mutedColor
                    onCloseRequested: win.nowPlayingOpen = false
                    onOpenLyricsRequested: win.toggleLyrics()
                    onOpenEqRequested: eqPopup.open()
                    onOpenInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                }

                // Lyrics side pane
                LyricsPane {
                    visible: win.lyricsOpen && !win.fullscreenVisualizer
                    Layout.preferredWidth: 296
                    Layout.fillHeight: true
                    panelColor: win.panelColor
                    borderColor: win.borderColor
                    appAccent: win.appAccent
                    appAccentForeground: win.appAccentForeground
                    appForeground: win.appForeground
                    mutedColor: win.mutedColor
                    selectionColor: win.selectionColor
                    onCloseRequested: win.lyricsOpen = false
                }

                // Queue side pane
                Rectangle {
                    id: queuePane
                    objectName: "queuePane"
                    visible: win.queueOpen && !win.fullscreenVisualizer
                    Layout.preferredWidth: 296
                    Layout.fillHeight: true
                    color: win.panelColor

                    Rectangle {
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        width: 1
                        color: win.borderColor
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 18
                        spacing: 12

                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                Layout.fillWidth: true
                                text: qsTr("Up next")
                                font.pixelSize: 15
                                font.bold: true
                                color: win.appForeground
                            }
                            Button {
                                text: qsTr("Clear")
                                flat: true
                                enabled: backend.queueModel.count > 0
                                focusPolicy: Qt.NoFocus
                                Material.roundedScale: theme.radius
                                onClicked: backend.clearQueue()
                            }
                            ToolButton {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                focusPolicy: Qt.NoFocus
                                contentItem: Item {
                                    Icon { anchors.centerIn: parent; name: "close"; size: 15; color: win.mutedColor }
                                }
                                onClicked: win.queueOpen = false
                            }
                        }

                        ListView {
                            id: queueList
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            model: backend.queueModel
                            spacing: 2
                            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                            delegate: Rectangle {
                                id: qRow
                                required property int index
                                required property var queueItemId
                                required property string title
                                required property string artist
                                readonly property bool current: queueItemId === backend.currentQueueItemId

                                width: ListView.view.width
                                height: 48
                                radius: 6
                                color: current ? Qt.alpha(win.appAccent, 0.16)
                                               : (qHover.hovered ? Qt.alpha(win.selectionColor, 0.45) : "transparent")

                                HoverHandler { id: qHover }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 4
                                    spacing: 4

                                    Item {
                                        Layout.fillWidth: true
                                        Layout.fillHeight: true

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: backend.playQueueItem(qRow.queueItemId)
                                        }

                                        ColumnLayout {
                                            anchors.fill: parent
                                            spacing: 1

                                            Label {
                                                Layout.fillWidth: true
                                                text: qRow.title
                                                font.pixelSize: 12
                                                font.bold: qRow.current
                                                color: qRow.current ? win.appAccent : win.appForeground
                                                elide: Text.ElideRight
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                text: qRow.artist !== "" ? qRow.artist : qsTr("Unknown artist")
                                                font.pixelSize: 10
                                                color: win.mutedColor
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    ToolButton {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        enabled: qRow.index > 0
                                        focusPolicy: Qt.NoFocus
                                        contentItem: Item {
                                            Icon { anchors.centerIn: parent; name: "arrow-up"; size: 12; color: qRow.index > 0 ? win.mutedColor : Qt.alpha(win.mutedColor, 0.3) }
                                        }
                                        onClicked: backend.moveQueueItem(qRow.queueItemId, qRow.index - 1)
                                    }
                                    ToolButton {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        enabled: qRow.index + 1 < queueList.count
                                        focusPolicy: Qt.NoFocus
                                        contentItem: Item {
                                            Icon { anchors.centerIn: parent; name: "arrow-down"; size: 12; color: qRow.index + 1 < queueList.count ? win.mutedColor : Qt.alpha(win.mutedColor, 0.3) }
                                        }
                                        onClicked: backend.moveQueueItem(qRow.queueItemId, qRow.index + 1)
                                    }
                                    ToolButton {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        focusPolicy: Qt.NoFocus
                                        contentItem: Item {
                                            Icon { anchors.centerIn: parent; name: "close"; size: 12; color: win.mutedColor }
                                        }
                                        onClicked: backend.removeQueueItem(qRow.queueItemId)
                                    }
                                }
                            }
                        }

                        Label {
                            visible: queueList.count === 0
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: qsTr("Your queue is empty")
                            color: win.mutedColor
                            font.pixelSize: 12
                        }
                    }
                }
            }

            // Bottom player bar
            Rectangle {
                id: playerBar
                visible: !win.fullscreenVisualizer
                Layout.fillWidth: true
                Layout.preferredHeight: 92
                color: win.panelColor

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: 1
                    color: win.borderColor
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 18

                    // Now playing clickable area (toggles Now Playing detail pane)
                    Rectangle {
                        Layout.preferredWidth: Math.min(286, win.width * 0.27)
                        Layout.preferredHeight: 62
                        radius: 8
                        color: npBarHover.hovered ? Qt.alpha(win.selectionColor, 0.4) : "transparent"

                        HoverHandler { id: npBarHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.toggleNowPlaying()
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 6
                            spacing: 12

                            CoverArt {
                                Layout.preferredWidth: 52
                                Layout.preferredHeight: 52
                                artworkUrl: backend.currentArtworkUrl
                                accentColor: backend.currentArtworkAccent
                                fallbackAccent: win.appAccent
                                cornerRadius: 6
                                glyphSize: 20
                                decodeSize: 104
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Label {
                                    objectName: "nowPlayingTitle"
                                    Layout.fillWidth: true
                                    text: backend.hasCurrentTrack ? backend.currentTitle : qsTr("Nothing playing")
                                    font.pixelSize: 13
                                    font.bold: true
                                    color: win.appForeground
                                    elide: Text.ElideRight
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: backend.hasCurrentTrack
                                          ? (backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist"))
                                          : qsTr("Choose a track from your library")
                                    font.pixelSize: 11
                                    color: win.mutedColor
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    // Center transport + SleekSlider seek bar
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 8
                        Layout.bottomMargin: 8
                        spacing: 4

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 10

                            ToolButton {
                                id: shuffleBtn
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Shuffle")
                                contentItem: Item {
                                    Icon {
                                        anchors.centerIn: parent
                                        name: "shuffle"
                                        size: 16
                                        color: backend.shuffle ? win.appAccent : (shuffleBtn.hovered ? win.appForeground : win.mutedColor)
                                    }
                                }
                                onClicked: backend.toggleShuffle()
                            }

                            ToolButton {
                                id: prevBtn
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                enabled: backend.hasCurrentTrack
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Previous")
                                contentItem: Item {
                                    Icon {
                                        anchors.centerIn: parent
                                        name: "prev"
                                        size: 16
                                        color: prevBtn.enabled ? win.appForeground : Qt.alpha(win.mutedColor, 0.35)
                                    }
                                }
                                onClicked: backend.previousTrack()
                            }

                            Button {
                                id: playPauseBtn
                                objectName: "playPauseBtn"
                                implicitWidth: 40
                                implicitHeight: 40
                                Layout.minimumWidth: 40
                                Layout.preferredWidth: 40
                                Layout.maximumWidth: 40
                                Layout.preferredHeight: 40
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
                                    radius: 20
                                    color: playPauseBtn.enabled ? win.appAccent : win.selectionColor
                                }
                                contentItem: Item {
                                    Icon {
                                        anchors.centerIn: parent
                                        anchors.horizontalCenterOffset: backend.playing ? 0 : 1
                                        name: backend.playing ? "pause" : "play"
                                        size: 16
                                        color: playPauseBtn.enabled ? win.appAccentForeground : win.mutedColor
                                    }
                                }
                                onClicked: backend.togglePlayback()
                            }

                            ToolButton {
                                id: nextBtn
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                enabled: backend.hasCurrentTrack
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Next")
                                contentItem: Item {
                                    Icon {
                                        anchors.centerIn: parent
                                        name: "next"
                                        size: 16
                                        color: nextBtn.enabled ? win.appForeground : Qt.alpha(win.mutedColor, 0.35)
                                    }
                                }
                                onClicked: backend.nextTrack()
                            }

                            ToolButton {
                                id: repeatBtn
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Repeat")
                                contentItem: Item {
                                    Icon {
                                        anchors.centerIn: parent
                                        name: backend.repeatMode === "one" ? "repeat-one" : "repeat"
                                        size: 16
                                        color: backend.repeatMode !== "off" ? win.appAccent : (repeatBtn.hovered ? win.appForeground : win.mutedColor)
                                    }
                                }
                                onClicked: backend.cycleRepeat()
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Label {
                                Layout.preferredWidth: 40
                                horizontalAlignment: Text.AlignRight
                                verticalAlignment: Text.AlignVCenter
                                text: win.formatTime(seekSlider.pressed ? seekSlider.value : backend.positionSeconds)
                                font.pixelSize: 11
                                color: win.mutedColor
                            }

                            SleekSlider {
                                id: seekSlider
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                accentColor: win.appAccent
                                trackColor: Qt.alpha(win.appForeground, 0.16)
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
                                Layout.preferredWidth: 40
                                verticalAlignment: Text.AlignVCenter
                                text: win.formatTime(backend.durationSeconds > 0 ? backend.durationSeconds : -1)
                                font.pixelSize: 11
                                color: win.mutedColor
                            }
                        }
                    }

                    // Right tools: Now Playing, Lyrics, Mini, EQ, Volume, Queue
                    RowLayout {
                        Layout.preferredWidth: Math.min(316, win.width * 0.27)
                        spacing: 3

                        ToolButton {
                            id: nowPlayingBarBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Now playing")
                            onClicked: win.toggleNowPlaying()
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "nowplaying"
                                    size: 16
                                    color: win.nowPlayingOpen ? win.appAccent : (nowPlayingBarBtn.hovered ? win.appForeground : win.mutedColor)
                                }
                            }
                        }

                        ToolButton {
                            id: lyricsBarBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Lyrics")
                            onClicked: win.toggleLyrics()
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "lyrics"
                                    size: 16
                                    color: win.lyricsOpen || backend.lyricsModel.hasLyrics ? win.appAccent : (lyricsBarBtn.hovered ? win.appForeground : win.mutedColor)
                                }
                            }
                        }

                        ToolButton {
                            id: miniBarBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Mini-player")
                            onClicked: win.toggleMiniPlayer()
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "mini"
                                    size: 16
                                    color: miniBarBtn.hovered ? win.appAccent : win.mutedColor
                                }
                            }
                        }

                        ToolButton {
                            id: eqBarBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Equalizer")
                            onClicked: eqPopup.opened ? eqPopup.close() : eqPopup.open()
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "eq"
                                    size: 16
                                    color: backend.eqEnabled ? win.appAccent : (eqBarBtn.hovered ? win.appForeground : win.mutedColor)
                                }
                            }
                        }

                        ToolButton {
                            id: muteBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: backend.muted ? qsTr("Unmute") : qsTr("Mute")
                            onClicked: backend.toggleMute()
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: backend.muted || backend.volume <= 0.001 ? "volume-muted" : "volume"
                                    size: 16
                                    color: backend.muted ? win.mutedColor : win.appForeground
                                }
                            }
                        }

                        SleekSlider {
                            id: volumeSlider
                            Layout.preferredWidth: 88
                            Layout.maximumWidth: 96
                            Layout.minimumWidth: 64
                            accentColor: win.appAccent
                            trackColor: Qt.alpha(win.appForeground, 0.16)
                            from: 0
                            to: 1
                            focusPolicy: Qt.NoFocus
                            value: pressed ? value : (backend.muted ? 0 : backend.volume)
                            onMoved: backend.setVolume(value)
                        }

                        Button {
                            id: queueBtn
                            objectName: "queueBtn"
                            highlighted: win.queueOpen
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            onClicked: win.toggleQueue()
                            contentItem: RowLayout {
                                spacing: 5
                                Icon {
                                    name: "queue"
                                    size: 14
                                    color: queueBtn.highlighted ? win.appAccentForeground : win.appForeground
                                }
                                Label {
                                    text: String(backend.queueModel.count)
                                    font.pixelSize: 12
                                    font.bold: queueBtn.highlighted
                                    color: queueBtn.highlighted ? win.appAccentForeground : win.appForeground
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Add-to-playlist popup
    Popup {
        id: playlistPickerPopup
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 18
        background: Rectangle {
            color: win.appBackground
            border.color: win.selectionColor
            radius: Math.max(8, theme.radius)
        }

        ColumnLayout {
            implicitWidth: 280
            spacing: 10
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Add to playlist")
                font.pixelSize: 16
                font.bold: true
                color: win.appForeground
            }

            ListView {
                visible: backend.playlistsModel.count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(220, Math.max(44, count * 40))
                clip: true
                model: backend.playlistsModel
                delegate: Button {
                    id: pickPlBtn
                    required property var playlistId
                    required property string name
                    width: ListView.view.width
                    text: pickPlBtn.name
                    flat: true
                    focusPolicy: Qt.NoFocus
                    Material.roundedScale: theme.radius
                    onClicked: {
                        backend.addToPlaylist(pickPlBtn.playlistId, win.pendingPlaylistTrackId)
                        playlistPickerPopup.close()
                    }
                }
            }

            Label {
                visible: backend.playlistsModel.count === 0
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: qsTr("No playlists yet. Create one first.")
                font.pixelSize: 12
                color: win.mutedColor
            }

            RowLayout {
                Layout.fillWidth: true
                Button {
                    text: qsTr("+ New playlist")
                    focusPolicy: Qt.NoFocus
                    Material.roundedScale: theme.radius
                    onClicked: {
                        playlistPickerPopup.close()
                        newPlaylistDialog.open()
                    }
                }
                Item { Layout.fillWidth: true }
                Button {
                    text: qsTr("Close")
                    flat: true
                    focusPolicy: Qt.NoFocus
                    onClicked: playlistPickerPopup.close()
                }
            }
        }
    }

    // New playlist dialog
    Dialog {
        id: newPlaylistDialog
        objectName: "newPlaylistDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("New playlist")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: win.appBackground
            border.color: win.selectionColor
            radius: Math.max(8, theme.radius)
        }
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            playlistNameField.text = ""
            playlistNameField.forceActiveFocus()
        }
        onAccepted: {
            if (playlistNameField.text.trim() !== "")
                backend.createPlaylist(playlistNameField.text)
        }

        Item {
            implicitWidth: 300
            implicitHeight: playlistNameField.implicitHeight
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            TextField {
                id: playlistNameField
                anchors.fill: parent
                placeholderText: qsTr("Playlist name")
                onAccepted: newPlaylistDialog.accept()
            }
        }
    }

    // Rename playlist dialog
    Dialog {
        id: renamePlaylistDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        title: qsTr("Rename playlist")
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: win.appBackground
            border.color: win.selectionColor
            radius: Math.max(8, theme.radius)
        }
        standardButtons: Dialog.Ok | Dialog.Cancel
        onOpened: {
            renameField.text = win.renamePlaylistInitial
            renameField.forceActiveFocus()
            renameField.selectAll()
        }
        onAccepted: {
            if (renameField.text.trim() !== "")
                backend.renamePlaylist(win.renamePlaylistId, renameField.text)
        }

        Item {
            implicitWidth: 300
            implicitHeight: renameField.implicitHeight
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            TextField {
                id: renameField
                anchors.fill: parent
                placeholderText: qsTr("Playlist name")
                onAccepted: renamePlaylistDialog.accept()
            }
        }
    }

    // Track info & opt-in Tag Editor dialog (shortcut: I)
    TrackInfoDialog {
        id: trackInfoDialog
        appBackground: win.appBackground
        appAccent: win.appAccent
        appAccentForeground: win.appAccentForeground
        mutedColor: win.mutedColor
        selectionColor: win.selectionColor
    }

    // Quick Equalizer popup (shortcut: E)
    Popup {
        id: eqPopup
        objectName: "eqPopup"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 20
        background: Rectangle {
            color: win.appBackground
            border.color: win.selectionColor
            radius: Math.max(8, theme.radius)
        }

        Item {
            implicitWidth: 520
            implicitHeight: popupEqPanel.implicitHeight
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            EqualizerPanel {
                id: popupEqPanel
                anchors.fill: parent
                appAccent: win.appAccent
                mutedColor: win.mutedColor
            }
        }
    }

    // Keyboard shortcuts help popup
    Popup {
        id: helpPopup
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        background: Rectangle {
            color: win.appBackground
            border.color: win.selectionColor
            radius: Math.max(8, theme.radius)
        }

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Keyboard shortcuts")
                font.pixelSize: 16
                font.bold: true
                color: win.appForeground
                Layout.bottomMargin: 6
            }

            Repeater {
                model: [
                    { keys: "Space", action: qsTr("Play or pause") },
                    { keys: "← / →", action: qsTr("Seek backward or forward 5 seconds") },
                    { keys: "Ctrl+← / →", action: qsTr("Previous or next track") },
                    { keys: "Ctrl+M", action: qsTr("Mute or unmute") },
                    { keys: "Ctrl+F", action: qsTr("Search library") },
                    { keys: "1 – 7", action: qsTr("Switch library views") },
                    { keys: "N", action: qsTr("Show or hide the now playing pane") },
                    { keys: "U", action: qsTr("Show or hide the queue") },
                    { keys: "L", action: qsTr("Show or hide synced lyrics") },
                    { keys: "M", action: qsTr("Toggle compact mini-player") },
                    { keys: "E", action: qsTr("Show or hide the equalizer") },
                    { keys: "I", action: qsTr("Inspect or edit current track tags") },
                    { keys: "F", action: qsTr("Toggle fullscreen visualizer") },
                    { keys: "?", action: qsTr("Show or hide the shortcuts") },
                    { keys: "Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 24

                    Label {
                        Layout.preferredWidth: 96
                        text: modelData.keys
                        color: win.appAccent
                        font.bold: true
                    }
                    Label {
                        text: modelData.action
                        color: win.appForeground
                    }
                }
            }
        }
    }

    // Pop-out compact mini-player window. Independent Wayland top-level
    // (transientParent: null) with fixed min == max size hints so Hyprland
    // floats it cleanly without fighting a tiled surface.
    ApplicationWindow {
        id: miniWindow
        objectName: "miniWindow"
        transientParent: null
        title: "Omelody"
        width: 420
        height: 158
        minimumWidth: 420
        minimumHeight: 158
        maximumWidth: 420
        maximumHeight: 158
        visible: false
        color: win.appBackground

        Material.theme: win.appLight ? Material.Light : Material.Dark
        Material.accent: win.appAccent
        Material.background: win.appBackground
        Material.foreground: win.appForeground

        MiniPlayerView {
            anchors.fill: parent
            appBackground: win.appBackground
            appForeground: win.appForeground
            appAccent: win.appAccent
            appAccentForeground: win.appAccentForeground
            mutedColor: win.mutedColor
            selectionColor: win.selectionColor
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true
            onExpandRequested: win.exitMiniPlayer()

            Shortcut { sequence: "Space"; enabled: miniWindow.visible; onActivated: backend.togglePlayback() }
            Shortcut { sequence: "Left"; enabled: miniWindow.visible; onActivated: backend.seekRelative(-5) }
            Shortcut { sequence: "Right"; enabled: miniWindow.visible; onActivated: backend.seekRelative(5) }
            Shortcut { sequence: "Ctrl+Left"; enabled: miniWindow.visible; onActivated: backend.previousTrack() }
            Shortcut { sequence: "Ctrl+Right"; enabled: miniWindow.visible; onActivated: backend.nextTrack() }
            Shortcut { sequence: "Ctrl+M"; enabled: miniWindow.visible; onActivated: backend.toggleMute() }
            Shortcut { sequence: "M"; enabled: miniWindow.visible; onActivated: win.exitMiniPlayer() }
            Shortcut { sequence: "Escape"; enabled: miniWindow.visible; onActivated: win.exitMiniPlayer() }
            Shortcut { sequence: "Q"; enabled: miniWindow.visible; onActivated: Qt.quit() }
        }
    }
}
