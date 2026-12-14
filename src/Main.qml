import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts
import Omelody 1.0

ApplicationWindow {
    id: win
    width: 1180
    height: 760
    minimumWidth: 760
    minimumHeight: 540
    visible: true
    title: "Omelody"
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property color panelColor: theme.light ? Qt.darker(theme.background, 1.04) : Qt.lighter(theme.background, 1.12)
    readonly property color surfaceColor: theme.light ? Qt.darker(theme.background, 1.07) : Qt.lighter(theme.background, 1.22)
    readonly property color borderColor: Qt.alpha(theme.colors.selection, 0.75)

    // 0: All songs, 1: Albums, 2: Artists, 3: Favorites, 4: Playlists, 5: Visualizer, 6: Settings
    property int currentView: 0
    property bool queueOpen: false
    property bool lyricsOpen: false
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
        if (queueOpen)
            lyricsOpen = false
    }

    function toggleLyrics() {
        lyricsOpen = !lyricsOpen
        if (lyricsOpen)
            queueOpen = false
    }

    // Single-key shortcuts are disabled while typing in search or dialogs.
    readonly property bool typing: searchField.activeFocus || newPlaylistDialog.opened || renamePlaylistDialog.opened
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
    Shortcut { sequence: "M"; enabled: !win.typing; onActivated: win.toggleMiniPlayer() }
    Shortcut { sequence: "E"; enabled: !win.typing; onActivated: eqPopup.opened ? eqPopup.close() : eqPopup.open() }
    Shortcut { sequence: "I"; enabled: !win.typing && backend.hasCurrentTrack; onActivated: trackInfoDialog.openForTrack(backend.currentTrackId) }
    Shortcut { sequence: "F"; enabled: !win.typing && !win.miniPlayer && win.currentView === 5; onActivated: win.fullscreenVisualizer = !win.fullscreenVisualizer }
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

            // Top workspace: Sidebar + Content + Queue Drawer
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                // Sidebar
                Rectangle {
                    id: sidebar
                    visible: !win.fullscreenVisualizer
                    Layout.preferredWidth: 236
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
                        spacing: 6

                        // Brand header
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 18
                            spacing: 8

                            Label {
                                text: "◒"
                                font.pixelSize: 24
                                color: theme.accent
                            }
                            Label {
                                text: "omelody"
                                font.pixelSize: 20
                                font.bold: true
                                color: theme.foreground
                            }
                            Item { Layout.fillWidth: true }
                        }

                        Label {
                            text: qsTr("LIBRARY")
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.2
                            color: theme.colors.muted
                            Layout.leftMargin: 8
                            Layout.bottomMargin: 2
                        }

                        Repeater {
                            model: [
                                { idx: 0, icon: "♫", label: qsTr("All songs") },
                                { idx: 1, icon: "▣", label: qsTr("Albums") },
                                { idx: 2, icon: "◌", label: qsTr("Artists") },
                                { idx: 3, icon: "♥", label: qsTr("Favorites") },
                                { idx: 4, icon: "☷", label: qsTr("Playlists") },
                                { idx: 5, icon: "⌁", label: qsTr("Visualizer") },
                                { idx: 6, icon: "⚙", label: qsTr("Settings") }
                            ]
                            delegate: Rectangle {
                                id: navItem
                                required property var modelData
                                readonly property bool active: win.currentView === modelData.idx

                                Layout.fillWidth: true
                                Layout.preferredHeight: 36
                                radius: Math.min(4, theme.radius)
                                color: active ? theme.colors.selection
                                              : (navHover.hovered ? Qt.alpha(theme.colors.selection, 0.45) : "transparent")

                                HoverHandler { id: navHover }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: win.selectView(navItem.modelData.idx)
                                }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 10

                                    Label {
                                        Layout.preferredWidth: 16
                                        horizontalAlignment: Text.AlignHCenter
                                        text: navItem.modelData.icon
                                        font.pixelSize: 14
                                        color: navItem.active ? theme.accent : theme.colors.muted
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: navItem.modelData.label
                                        font.pixelSize: 13
                                        font.bold: navItem.active
                                        color: navItem.active ? theme.foreground : Qt.alpha(theme.foreground, 0.84)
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
                            color: theme.colors.muted
                            Layout.leftMargin: 8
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
                                height: 32
                                spacing: 4

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    Layout.leftMargin: 8
                                    spacing: 0

                                    Label {
                                        Layout.fillWidth: true
                                        text: srcRow.name
                                        font.pixelSize: 12
                                        color: theme.foreground
                                        elide: Text.ElideRight
                                    }
                                    Label {
                                        Layout.fillWidth: true
                                        text: qsTr("%Ln tracks", "", srcRow.trackCount)
                                        font.pixelSize: 10
                                        color: theme.colors.muted
                                        elide: Text.ElideRight
                                    }
                                }

                                ToolButton {
                                    Layout.preferredWidth: 26
                                    Layout.preferredHeight: 26
                                    text: "↻"
                                    focusPolicy: Qt.NoFocus
                                    Material.roundedScale: theme.radius
                                    ToolTip.visible: hovered
                                    ToolTip.text: qsTr("Rescan folder")
                                    onClicked: backend.rescanSource(srcRow.sourceId)
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        Button {
                            id: addFolderSidebarBtn
                            Layout.fillWidth: true
                            text: backend.scanning ? qsTr("Scanning…") : qsTr("+ Add music folder")
                            enabled: !backend.scanning
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            onClicked: backend.chooseFolder()
                        }
                    }
                }

                // Center Content Area
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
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
                                color: theme.colors.muted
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
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        // Search bar
                        RowLayout {
                            Layout.preferredWidth: Math.min(320, win.width * 0.32)
                            spacing: 4

                            TextField {
                                id: searchField
                                objectName: "searchField"
                                Layout.fillWidth: true
                                placeholderText: qsTr("Search songs, albums, artists")
                                text: backend.searchQuery
                                Material.roundedScale: theme.radius
                                onTextEdited: backend.setSearchQuery(text)
                            }

                            ToolButton {
                                visible: backend.searchActive
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 32
                                text: "×"
                                focusPolicy: Qt.NoFocus
                                Material.roundedScale: theme.radius
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Clear search")
                                onClicked: {
                                    backend.clearSearch()
                                    searchField.focus = false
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
                        radius: Math.min(4, theme.radius)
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
                                color: theme.foreground
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            ToolButton {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                text: "×"
                                focusPolicy: Qt.NoFocus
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
                        radius: Math.min(4, theme.radius)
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
                                color: theme.foreground
                                font.pixelSize: 12
                                elide: Text.ElideRight
                            }
                            ToolButton {
                                Layout.preferredWidth: 28
                                Layout.preferredHeight: 28
                                text: "×"
                                focusPolicy: Qt.NoFocus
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
                                    border.color: Qt.alpha(theme.accent, 0.55)
                                    border.width: 2

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 24
                                        height: 24
                                        radius: 12
                                        color: theme.accent
                                    }
                                }

                                Label {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: qsTr("Your music belongs here.")
                                    font.pixelSize: 24
                                    font.bold: true
                                }

                                Label {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    wrapMode: Text.Wrap
                                    text: qsTr("Choose a local music folder and Omelody will privately index it. Nothing is uploaded or modified.")
                                    color: theme.colors.muted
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
                                        color: theme.accentForeground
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

                                    // Matching albums strip
                                    ColumnLayout {
                                        visible: backend.searchAlbumsModel.count > 0
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Label {
                                            text: qsTr("Albums")
                                            font.pixelSize: 12
                                            font.bold: true
                                            color: theme.colors.muted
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

                                                width: 210
                                                height: 58
                                                radius: Math.min(4, theme.radius)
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
                                                            elide: Text.ElideRight
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: srAlbum.artist
                                                            font.pixelSize: 11
                                                            color: theme.colors.muted
                                                            elide: Text.ElideRight
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // Matching artists strip
                                    ColumnLayout {
                                        visible: backend.searchArtistsModel.count > 0
                                        Layout.preferredWidth: Math.min(280, parent.width * 0.35)
                                        spacing: 6

                                        Label {
                                            text: qsTr("Artists")
                                            font.pixelSize: 12
                                            font.bold: true
                                            color: theme.colors.muted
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
                                    color: theme.colors.muted
                                }

                                TrackListView {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    model: backend.searchTracksModel
                                    currentTrackId: backend.currentTrackId
                                    isPlaying: backend.playing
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
                                                Material.roundedScale: theme.radius
                                                onClicked: backend.setSmartFilter(modelData.id)
                                                contentItem: Label {
                                                    text: filterChip.text
                                                    font.pixelSize: 12
                                                    color: filterChip.highlighted ? theme.accentForeground : theme.foreground
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                }
                                            }
                                        }
                                    }

                                    Label {
                                        text: qsTr("%Ln tracks", "", backend.tracksModel.count)
                                        font.pixelSize: 12
                                        color: theme.colors.muted
                                    }

                                    ComboBox {
                                        id: sortCombo
                                        visible: backend.smartFilter === "all"
                                        Layout.preferredWidth: 146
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
                                        visible: backend.smartFilter === "all"
                                        Layout.preferredWidth: 32
                                        Layout.preferredHeight: 32
                                        text: backend.trackSortAscending ? "↑" : "↓"
                                        focusPolicy: Qt.NoFocus
                                        ToolTip.visible: hovered
                                        ToolTip.text: qsTr("Toggle sort direction")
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

                        // Page 3: Albums grid + Album detail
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
                                        cellWidth: 196
                                        cellHeight: 244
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
                                                anchors.margins: 6
                                                radius: Math.min(6, theme.radius)
                                                color: cardHover.hovered ? win.surfaceColor : "transparent"

                                                HoverHandler { id: cardHover }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: backend.openAlbum(albumCard.title, albumCard.artist)
                                                }

                                                ColumnLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 8
                                                    spacing: 6

                                                    CoverArt {
                                                        Layout.fillWidth: true
                                                        Layout.preferredHeight: 164
                                                        artworkUrl: albumCard.artworkUrl
                                                        accentColor: albumCard.artworkAccent
                                                        glyphSize: 38
                                                        decodeSize: 320
                                                    }

                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: albumCard.title
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: albumCard.artist
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Album detail
                                Item {
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 20
                                        spacing: 14

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 16

                                            CoverArt {
                                                Layout.preferredWidth: 108
                                                Layout.preferredHeight: 108
                                                artworkUrl: backend.selectedAlbumArtworkUrl
                                                accentColor: backend.selectedAlbumAccent
                                                glyphSize: 34
                                                decodeSize: 256
                                            }

                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Button {
                                                    text: qsTr("← All albums")
                                                    flat: true
                                                    focusPolicy: Qt.NoFocus
                                                    Material.roundedScale: theme.radius
                                                    onClicked: backend.closeAlbum()
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    text: backend.selectedAlbumTitle
                                                    font.pixelSize: 22
                                                    font.bold: true
                                                    elide: Text.ElideRight
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    text: backend.selectedAlbumArtist
                                                    font.pixelSize: 13
                                                    color: theme.colors.muted
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            Button {
                                                text: qsTr("Set cover")
                                                focusPolicy: Qt.NoFocus
                                                Material.roundedScale: theme.radius
                                                onClicked: backend.chooseAlbumCover(backend.selectedAlbumTitle, backend.selectedAlbumArtist)
                                            }

                                            Button {
                                                id: playAlbumBtn
                                                text: qsTr("Play album")
                                                highlighted: true
                                                focusPolicy: Qt.NoFocus
                                                Material.roundedScale: theme.radius
                                                onClicked: backend.playAlbum(backend.selectedAlbumTitle, backend.selectedAlbumArtist)
                                                contentItem: Label {
                                                    text: playAlbumBtn.text
                                                    font: playAlbumBtn.font
                                                    color: theme.accentForeground
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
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

                        // Page 4: Artists grid + Artist detail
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
                                        cellWidth: 190
                                        cellHeight: 152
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
                                                anchors.margins: 6
                                                radius: Math.min(6, theme.radius)
                                                color: artistHover.hovered ? win.surfaceColor : win.panelColor
                                                border.color: win.borderColor

                                                HoverHandler { id: artistHover }

                                                MouseArea {
                                                    anchors.fill: parent
                                                    cursorShape: Qt.PointingHandCursor
                                                    onClicked: backend.openArtist(artistCard.name)
                                                }

                                                ColumnLayout {
                                                    anchors.fill: parent
                                                    anchors.margins: 12
                                                    spacing: 6

                                                    Rectangle {
                                                        Layout.preferredWidth: 54
                                                        Layout.preferredHeight: 54
                                                        radius: 27
                                                        color: Qt.alpha(theme.accent, 0.16)
                                                        border.color: Qt.alpha(theme.accent, 0.45)

                                                        Label {
                                                            anchors.centerIn: parent
                                                            text: artistCard.name.length > 0 ? artistCard.name.charAt(0).toUpperCase() : "♪"
                                                            font.pixelSize: 20
                                                            font.bold: true
                                                            color: theme.accent
                                                        }
                                                    }

                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: artistCard.name
                                                        font.pixelSize: 13
                                                        font.bold: true
                                                        elide: Text.ElideRight
                                                    }

                                                    Label {
                                                        Layout.fillWidth: true
                                                        text: qsTr("%Ln tracks", "", artistCard.trackCount)
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
                                                        elide: Text.ElideRight
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Artist detail
                                Item {
                                    ColumnLayout {
                                        anchors.fill: parent
                                        anchors.margins: 20
                                        spacing: 12

                                        RowLayout {
                                            Layout.fillWidth: true
                                            spacing: 12

                                            Button {
                                                text: qsTr("← All artists")
                                                flat: true
                                                focusPolicy: Qt.NoFocus
                                                Material.roundedScale: theme.radius
                                                onClicked: backend.closeArtist()
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                text: backend.selectedArtistName
                                                font.pixelSize: 22
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            Button {
                                                id: playArtistBtn
                                                text: qsTr("Play artist")
                                                highlighted: true
                                                focusPolicy: Qt.NoFocus
                                                Material.roundedScale: theme.radius
                                                onClicked: backend.playArtist(backend.selectedArtistName)
                                                contentItem: Label {
                                                    text: playArtistBtn.text
                                                    font: playArtistBtn.font
                                                    color: theme.accentForeground
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                }
                                            }
                                        }

                                        TrackListView {
                                            Layout.fillWidth: true
                                            Layout.fillHeight: true
                                            model: backend.detailTracksModel
                                            currentTrackId: backend.currentTrackId
                                            isPlaying: backend.playing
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
                                emptyText: qsTr("Mark songs with ♥ to collect your favorites here")
                                onPlayRequested: trackId => backend.playFavoriteTrack(trackId)
                                onFavoriteToggled: trackId => backend.toggleFavorite(trackId)
                                onPlaylistPickerRequested: trackId => win.openPlaylistPicker(trackId)
                                onEnqueueRequested: trackId => backend.enqueueTrack(trackId, false)
                                onInfoRequested: trackId => trackInfoDialog.openForTrack(trackId)
                                onSortRequested: col => backend.toggleTrackSort(col)
                            }
                        }

                        // Page 6: Playlists (with 2x2 cover collages, rename, M3U import/export)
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
                                                color: theme.accentForeground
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
                                            height: 52
                                            radius: Math.min(4, theme.radius)
                                            color: selected ? theme.colors.selection
                                                            : (plHover.hovered ? Qt.alpha(theme.colors.selection, 0.45) : "transparent")

                                            HoverHandler { id: plHover }

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 8
                                                anchors.rightMargin: 4
                                                spacing: 8

                                                PlaylistCollage {
                                                    Layout.preferredWidth: 36
                                                    Layout.preferredHeight: 36
                                                    covers: plItem.coverList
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
                                                            elide: Text.ElideRight
                                                        }
                                                        Label {
                                                            Layout.fillWidth: true
                                                            text: qsTr("%Ln tracks", "", plItem.trackCount)
                                                            font.pixelSize: 10
                                                            color: theme.colors.muted
                                                        }
                                                    }
                                                }

                                                ToolButton {
                                                    Layout.preferredWidth: 26
                                                    Layout.preferredHeight: 26
                                                    text: "✎"
                                                    focusPolicy: Qt.NoFocus
                                                    ToolTip.visible: hovered
                                                    ToolTip.text: qsTr("Rename playlist")
                                                    onClicked: {
                                                        win.renamePlaylistId = plItem.playlistId
                                                        win.renamePlaylistInitial = plItem.name
                                                        renamePlaylistDialog.open()
                                                    }
                                                }

                                                ToolButton {
                                                    Layout.preferredWidth: 26
                                                    Layout.preferredHeight: 26
                                                    text: "×"
                                                    focusPolicy: Qt.NoFocus
                                                    ToolTip.visible: hovered
                                                    ToolTip.text: qsTr("Delete playlist")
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
                                    spacing: 12

                                    RowLayout {
                                        Layout.fillWidth: true
                                        visible: backend.selectedPlaylistId > 0
                                        spacing: 14

                                        PlaylistCollage {
                                            Layout.preferredWidth: 64
                                            Layout.preferredHeight: 64
                                            covers: backend.selectedPlaylistCovers
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 2
                                            Label {
                                                Layout.fillWidth: true
                                                text: backend.selectedPlaylistName
                                                font.pixelSize: 20
                                                font.bold: true
                                                elide: Text.ElideRight
                                            }
                                            Label {
                                                text: qsTr("%Ln tracks", "", backend.playlistTracksModel.count)
                                                font.pixelSize: 12
                                                color: theme.colors.muted
                                            }
                                        }

                                        Button {
                                            text: qsTr("Export M3U8")
                                            enabled: backend.playlistTracksModel.count > 0
                                            focusPolicy: Qt.NoFocus
                                            Material.roundedScale: theme.radius
                                            onClicked: backend.chooseExportPlaylist(backend.selectedPlaylistId)
                                        }

                                        Button {
                                            id: playPlaylistBtn
                                            text: qsTr("Play playlist")
                                            enabled: backend.playlistTracksModel.count > 0
                                            highlighted: true
                                            focusPolicy: Qt.NoFocus
                                            Material.roundedScale: theme.radius
                                            onClicked: backend.playPlaylist(backend.selectedPlaylistId)
                                            contentItem: Label {
                                                text: playPlaylistBtn.text
                                                font: playPlaylistBtn.font
                                                color: theme.accentForeground
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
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
                                        emptyText: qsTr("Use the ☷ button on any song to add it to this playlist")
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
                                        color: theme.colors.muted
                                    }
                                }
                            }
                        }

                        // Page 7: Live Native PCM/FFT Visualizer
                        Item {
                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: win.fullscreenVisualizer ? 0 : 20
                                spacing: win.fullscreenVisualizer ? 0 : 12

                                RowLayout {
                                    visible: !win.fullscreenVisualizer
                                    Layout.fillWidth: true
                                    spacing: 10

                                    Label {
                                        Layout.fillWidth: true
                                        text: visualizer.receivingAudio
                                              ? qsTr("Live decoded audio · 64-band log FFT · real PCM oscilloscope")
                                              : qsTr("Play a track to drive the live audio analyzer")
                                        font.pixelSize: 12
                                        color: theme.colors.muted
                                        elide: Text.ElideRight
                                    }

                                    Repeater {
                                        model: [
                                            { id: 0, label: qsTr("Hybrid") },
                                            { id: 1, label: qsTr("Spectrum") },
                                            { id: 2, label: qsTr("Scope") },
                                            { id: 3, label: qsTr("Bloom") },
                                            { id: 4, label: qsTr("Nebula") },
                                            { id: 5, label: qsTr("Tunnel") }
                                        ]
                                        delegate: Button {
                                            id: modeBtn
                                            required property var modelData
                                            text: modelData.label
                                            highlighted: backend.visualizerMode === modelData.id
                                            focusPolicy: Qt.NoFocus
                                            Material.roundedScale: theme.radius
                                            onClicked: backend.setVisualizerMode(modelData.id)
                                            contentItem: Label {
                                                text: modeBtn.text
                                                font: modeBtn.font
                                                color: modeBtn.highlighted ? theme.accentForeground : theme.foreground
                                                horizontalAlignment: Text.AlignHCenter
                                                verticalAlignment: Text.AlignVCenter
                                            }
                                        }
                                    }

                                    Button {
                                        text: qsTr("Fullscreen")
                                        focusPolicy: Qt.NoFocus
                                        Material.roundedScale: theme.radius
                                        onClicked: win.fullscreenVisualizer = true
                                    }
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    radius: win.fullscreenVisualizer ? 0 : Math.min(8, theme.radius)
                                    clip: true
                                    color: theme.background
                                    border.color: win.fullscreenVisualizer ? "transparent" : Qt.alpha(theme.accent, 0.35)
                                    border.width: win.fullscreenVisualizer ? 0 : 1

                                    VisualizerView {
                                        id: visualizer
                                        objectName: "visualizer"
                                        anchors.fill: parent
                                        engine: backend.audioEngine
                                        accent: backend.currentArtworkAccent !== "" ? backend.currentArtworkAccent : theme.accent
                                        background: theme.background
                                        mode: backend.visualizerMode
                                        reducedMotion: backend.reducedMotion
                                        active: win.currentView === 5 && win.visible && !win.miniPlayer
                                        visible: backend.visualizerMode < 4
                                    }

                                    // GPU RHI fragment shader modes (Nebula & Tunnel)
                                    Loader {
                                        anchors.fill: parent
                                        active: backend.visualizerMode >= 4 && win.currentView === 5 && win.visible && !win.miniPlayer
                                        sourceComponent: ShaderEffect {
                                            property real uTime: visualizer.shaderTime
                                            property real uBass: visualizer.bassLevel
                                            property real uMid: visualizer.midLevel
                                            property real uTreble: visualizer.trebleLevel
                                            property real uRms: visualizer.rmsLevel
                                            property real uAspect: height > 0 ? width / height : 1.0
                                            property color uAccent: visualizer.accent
                                            property color uBg: theme.background
                                            fragmentShader: backend.visualizerMode === 4
                                                            ? "qrc:/shaders/nebula.frag.qsb"
                                                            : "qrc:/shaders/tunnel.frag.qsb"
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
                                        radius: Math.min(8, theme.radius)
                                        color: Qt.alpha(theme.background, 0.78)
                                        border.color: Qt.alpha(theme.accent, 0.35)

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
                                                    elide: Text.ElideRight
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    text: backend.hasCurrentTrack
                                                          ? (backend.currentArtist !== "" ? backend.currentArtist : qsTr("Unknown artist"))
                                                          : ""
                                                    font.pixelSize: 12
                                                    color: theme.colors.muted
                                                    elide: Text.ElideRight
                                                }
                                            }

                                            ToolButton {
                                                text: "◀"
                                                enabled: backend.hasCurrentTrack
                                                focusPolicy: Qt.NoFocus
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
                                                    color: theme.accent
                                                }
                                                contentItem: Label {
                                                    text: backend.playing ? "Ⅱ" : "▶"
                                                    color: theme.accentForeground
                                                    font.bold: true
                                                    horizontalAlignment: Text.AlignHCenter
                                                    verticalAlignment: Text.AlignVCenter
                                                }
                                                onClicked: backend.togglePlayback()
                                            }

                                            ToolButton {
                                                text: "▶"
                                                enabled: backend.hasCurrentTrack
                                                focusPolicy: Qt.NoFocus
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

                                    // Library folders card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: foldersCard.implicitHeight + 32
                                        radius: Math.min(6, theme.radius)
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        ColumnLayout {
                                            id: foldersCard
                                            anchors.fill: parent
                                            anchors.margins: 16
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
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("Folders are indexed read-only and watched automatically. Source files are never modified.")
                                                        font.pixelSize: 12
                                                        color: theme.colors.muted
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
                                                        color: theme.accentForeground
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
                                                            elide: Text.ElideMiddle
                                                        }
                                                        Label {
                                                            text: qsTr("%Ln tracks", "", settingSrcRow.trackCount)
                                                            font.pixelSize: 11
                                                            color: theme.colors.muted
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

                                    // Audio playback & output card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: audioCard.implicitHeight + 32
                                        radius: Math.min(6, theme.radius)
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        ColumnLayout {
                                            id: audioCard
                                            anchors.fill: parent
                                            anchors.margins: 16
                                            spacing: 14

                                            Label {
                                                text: qsTr("Audio & playback")
                                                font.pixelSize: 16
                                                font.bold: true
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
                                                    }
                                                    Label {
                                                        text: qsTr("Switches audio output live via PipeWire or PulseAudio.")
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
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
                                                    Layout.preferredWidth: 34
                                                    Layout.preferredHeight: 34
                                                    text: "↻"
                                                    focusPolicy: Qt.NoFocus
                                                    ToolTip.visible: hovered
                                                    ToolTip.text: qsTr("Refresh output devices")
                                                    onClicked: backend.refreshOutputDevices()
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 1
                                                color: Qt.alpha(theme.colors.selection, 0.5)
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
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("Pre-queues the next track for seamless album transitions. Turning on crossfade disables gapless mode.")
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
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
                                                }

                                                Slider {
                                                    id: crossfadeSlider
                                                    Layout.fillWidth: true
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
                                                    color: backend.crossfadeSeconds > 0.1 ? theme.accent : theme.colors.muted
                                                }
                                            }

                                            Rectangle {
                                                Layout.fillWidth: true
                                                Layout.preferredHeight: 1
                                                color: Qt.alpha(theme.colors.selection, 0.5)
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
                                                    }
                                                    Label {
                                                        text: qsTr("Normalizes loudness using embedded ReplayGain tags with peak limiting.")
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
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
                                                            color: rgBtn.highlighted ? theme.accentForeground : theme.foreground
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
                                                }

                                                Slider {
                                                    id: preampSlider
                                                    Layout.fillWidth: true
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
                                                    color: theme.colors.muted
                                                }
                                            }
                                        }
                                    }

                                    // Equalizer card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: settingsEq.implicitHeight + 32
                                        radius: Math.min(6, theme.radius)
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        EqualizerPanel {
                                            id: settingsEq
                                            anchors.fill: parent
                                            anchors.margins: 16
                                        }
                                    }

                                    // Online artwork fallback card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: artCard.implicitHeight + 32
                                        radius: Math.min(6, theme.radius)
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        ColumnLayout {
                                            id: artCard
                                            anchors.fill: parent
                                            anchors.margins: 16
                                            spacing: 10

                                            Label {
                                                text: qsTr("Missing album art")
                                                font.pixelSize: 16
                                                font.bold: true
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                wrapMode: Text.Wrap
                                                text: qsTr("Embedded and local sidecar artwork stay offline. This manual action queries MusicBrainz Cover Art Archive first, then falls back to Apple's iTunes Search API, caching matches locally.")
                                                font.pixelSize: 12
                                                color: theme.colors.muted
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
                                                        color: theme.accentForeground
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
                                    }

                                    // Experience & notifications card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: expCard.implicitHeight + 32
                                        radius: Math.min(6, theme.radius)
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        ColumnLayout {
                                            id: expCard
                                            anchors.fill: parent
                                            anchors.margins: 16
                                            spacing: 12

                                            Label {
                                                text: qsTr("Experience")
                                                font.pixelSize: 16
                                                font.bold: true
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
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("Announces track changes with cover art when Omelody is in the background.")
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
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
                                                    }
                                                    Label {
                                                        Layout.fillWidth: true
                                                        wrapMode: Text.Wrap
                                                        text: qsTr("Calms visualizer frame rate and shader animation speed.")
                                                        font.pixelSize: 11
                                                        color: theme.colors.muted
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

                                    // Live Omarchy theme card
                                    Rectangle {
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: themeCard.implicitHeight + 32
                                        radius: Math.min(6, theme.radius)
                                        color: win.panelColor
                                        border.color: win.borderColor

                                        RowLayout {
                                            id: themeCard
                                            anchors.fill: parent
                                            anchors.margins: 16
                                            spacing: 16

                                            Rectangle {
                                                Layout.preferredWidth: 48
                                                Layout.preferredHeight: 48
                                                radius: 24
                                                color: theme.accent
                                                border.color: win.borderColor
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 2
                                                Label {
                                                    text: qsTr("Omarchy theme")
                                                    font.pixelSize: 16
                                                    font.bold: true
                                                }
                                                Label {
                                                    Layout.fillWidth: true
                                                    wrapMode: Text.Wrap
                                                    text: qsTr("Following the active desktop palette and Hyprland corner rounding live.")
                                                    font.pixelSize: 12
                                                    color: theme.colors.muted
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // Lyrics side pane
                LyricsPane {
                    visible: win.lyricsOpen && !win.fullscreenVisualizer
                    Layout.preferredWidth: 288
                    Layout.fillHeight: true
                    borderColor: win.borderColor
                    onCloseRequested: win.lyricsOpen = false
                }

                // Queue side pane
                Rectangle {
                    id: queuePane
                    objectName: "queuePane"
                    visible: win.queueOpen && !win.fullscreenVisualizer
                    Layout.preferredWidth: 288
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
                        anchors.margins: 16
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            Label {
                                Layout.fillWidth: true
                                text: qsTr("Up next")
                                font.pixelSize: 16
                                font.bold: true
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
                                text: "×"
                                focusPolicy: Qt.NoFocus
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
                                radius: Math.min(4, theme.radius)
                                color: current ? Qt.alpha(theme.accent, 0.16)
                                               : (qHover.hovered ? Qt.alpha(theme.colors.selection, 0.45) : "transparent")

                                HoverHandler { id: qHover }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 4
                                    spacing: 6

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
                                                color: qRow.current ? theme.accent : theme.foreground
                                                elide: Text.ElideRight
                                            }
                                            Label {
                                                Layout.fillWidth: true
                                                text: qRow.artist !== "" ? qRow.artist : qsTr("Unknown artist")
                                                font.pixelSize: 10
                                                color: theme.colors.muted
                                                elide: Text.ElideRight
                                            }
                                        }
                                    }

                                    ToolButton {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        text: "↑"
                                        enabled: qRow.index > 0
                                        focusPolicy: Qt.NoFocus
                                        onClicked: backend.moveQueueItem(qRow.queueItemId, qRow.index - 1)
                                    }
                                    ToolButton {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        text: "↓"
                                        enabled: qRow.index + 1 < queueList.count
                                        focusPolicy: Qt.NoFocus
                                        onClicked: backend.moveQueueItem(qRow.queueItemId, qRow.index + 1)
                                    }
                                    ToolButton {
                                        Layout.preferredWidth: 24
                                        Layout.preferredHeight: 24
                                        text: "×"
                                        focusPolicy: Qt.NoFocus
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
                            color: theme.colors.muted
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

                    // Now playing
                    RowLayout {
                        Layout.preferredWidth: Math.min(280, win.width * 0.28)
                        spacing: 12

                        CoverArt {
                            Layout.preferredWidth: 48
                            Layout.preferredHeight: 48
                            artworkUrl: backend.currentArtworkUrl
                            accentColor: backend.currentArtworkAccent
                            glyphSize: 20
                            decodeSize: 96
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
                                elide: Text.ElideRight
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
                        }
                    }

                    // Center transport + non-fighting seek bar
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        spacing: 0

                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8

                            ToolButton {
                                id: shuffleBtn
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                text: "⇄"
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Shuffle")
                                contentItem: Label {
                                    text: shuffleBtn.text
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: backend.shuffle ? theme.accent : theme.colors.muted
                                    font.pixelSize: 14
                                }
                                onClicked: backend.toggleShuffle()
                            }

                            ToolButton {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                text: "◀"
                                enabled: backend.hasCurrentTrack
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Previous")
                                onClicked: backend.previousTrack()
                            }

                            Button {
                                id: playPauseBtn
                                objectName: "playPauseBtn"
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                topInset: 0
                                bottomInset: 0
                                leftInset: 0
                                rightInset: 0
                                padding: 0
                                highlighted: true
                                enabled: backend.hasCurrentTrack || backend.totalTrackCount > 0
                                focusPolicy: Qt.NoFocus
                                background: Rectangle {
                                    radius: 19
                                    color: playPauseBtn.enabled ? theme.accent : theme.colors.selection
                                }
                                contentItem: Label {
                                    text: backend.playing ? "Ⅱ" : "▶"
                                    color: playPauseBtn.enabled ? theme.accentForeground : theme.colors.muted
                                    font.pixelSize: 14
                                    font.bold: true
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                }
                                onClicked: backend.togglePlayback()
                            }

                            ToolButton {
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                text: "▶"
                                enabled: backend.hasCurrentTrack
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Next")
                                onClicked: backend.nextTrack()
                            }

                            ToolButton {
                                id: repeatBtn
                                Layout.preferredWidth: 34
                                Layout.preferredHeight: 34
                                text: backend.repeatMode === "one" ? "↻1" : "↻"
                                focusPolicy: Qt.NoFocus
                                ToolTip.visible: hovered
                                ToolTip.text: qsTr("Repeat")
                                contentItem: Label {
                                    text: repeatBtn.text
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    color: backend.repeatMode !== "off" ? theme.accent : theme.colors.muted
                                    font.pixelSize: 13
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
                                color: theme.colors.muted
                            }

                            Slider {
                                id: seekSlider
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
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
                                Layout.preferredWidth: 40
                                verticalAlignment: Text.AlignVCenter
                                text: win.formatTime(backend.durationSeconds > 0 ? backend.durationSeconds : -1)
                                font.pixelSize: 11
                                color: theme.colors.muted
                            }
                        }
                    }

                    // Right Lyrics + Mini + EQ + Volume + Queue
                    RowLayout {
                        Layout.preferredWidth: Math.min(340, win.width * 0.30)
                        spacing: 4

                        ToolButton {
                            id: lyricsBarBtn
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 34
                            text: "LRC"
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Lyrics")
                            onClicked: win.toggleLyrics()
                            contentItem: Label {
                                text: lyricsBarBtn.text
                                font.pixelSize: 10
                                font.bold: true
                                color: win.lyricsOpen || backend.lyricsModel.hasLyrics ? theme.accent : theme.colors.muted
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        ToolButton {
                            id: miniBarBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 34
                            text: "⤡"
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Mini-player")
                            onClicked: win.toggleMiniPlayer()
                            contentItem: Label {
                                text: miniBarBtn.text
                                font.pixelSize: 14
                                color: miniBarBtn.hovered ? theme.accent : theme.colors.muted
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        ToolButton {
                            id: eqBarBtn
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 34
                            text: "EQ"
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Equalizer")
                            onClicked: eqPopup.opened ? eqPopup.close() : eqPopup.open()
                            contentItem: Label {
                                text: eqBarBtn.text
                                font.pixelSize: 11
                                font.bold: true
                                color: backend.eqEnabled ? theme.accent : theme.colors.muted
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                            }
                        }

                        ToolButton {
                            id: muteBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            focusPolicy: Qt.NoFocus
                            ToolTip.visible: hovered
                            ToolTip.text: backend.muted ? qsTr("Unmute") : qsTr("Mute")
                            onClicked: backend.toggleMute()
                            contentItem: Canvas {
                                id: speakerCanvas
                                property bool isMuted: backend.muted
                                property color strokeColor: backend.muted ? theme.colors.muted : theme.foreground
                                onIsMutedChanged: requestPaint()
                                onStrokeColorChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d")
                                    ctx.clearRect(0, 0, width, height)
                                    ctx.strokeStyle = strokeColor
                                    ctx.fillStyle = strokeColor
                                    ctx.lineWidth = 1.6
                                    ctx.lineCap = "round"
                                    ctx.lineJoin = "round"
                                    const cx = width * 0.5
                                    const cy = height * 0.5
                                    ctx.beginPath()
                                    ctx.moveTo(cx - 7, cy - 2.5)
                                    ctx.lineTo(cx - 4, cy - 2.5)
                                    ctx.lineTo(cx - 0.5, cy - 6)
                                    ctx.lineTo(cx - 0.5, cy + 6)
                                    ctx.lineTo(cx - 4, cy + 2.5)
                                    ctx.lineTo(cx - 7, cy + 2.5)
                                    ctx.closePath()
                                    ctx.fill()
                                    if (isMuted) {
                                        ctx.beginPath()
                                        ctx.moveTo(cx + 2.5, cy - 3)
                                        ctx.lineTo(cx + 7.5, cy + 3)
                                        ctx.moveTo(cx + 7.5, cy - 3)
                                        ctx.lineTo(cx + 2.5, cy + 3)
                                        ctx.stroke()
                                    } else {
                                        ctx.beginPath()
                                        ctx.arc(cx + 1, cy, 3.2, -0.75, 0.75)
                                        ctx.stroke()
                                        ctx.beginPath()
                                        ctx.arc(cx + 1, cy, 6.2, -0.75, 0.75)
                                        ctx.stroke()
                                    }
                                }
                            }
                        }

                        Slider {
                            id: volumeSlider
                            Layout.fillWidth: true
                            from: 0
                            to: 1
                            focusPolicy: Qt.NoFocus
                            value: pressed ? value : (backend.muted ? 0 : backend.volume)
                            onMoved: backend.setVolume(value)
                        }

                        Button {
                            id: queueBtn
                            objectName: "queueBtn"
                            text: "☷ " + backend.queueModel.count
                            highlighted: win.queueOpen
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            onClicked: win.toggleQueue()
                            contentItem: Label {
                                text: queueBtn.text
                                font.pixelSize: 12
                                color: queueBtn.highlighted ? theme.accentForeground : theme.foreground
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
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
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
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
                color: theme.colors.muted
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
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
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
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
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
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
        }

        Item {
            implicitWidth: 520
            implicitHeight: popupEqPanel.implicitHeight
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            EqualizerPanel {
                id: popupEqPanel
                anchors.fill: parent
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
            color: theme.background
            border.color: theme.colors.selection
            radius: theme.radius
        }

        ColumnLayout {
            spacing: 8
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Keyboard shortcuts")
                font.pixelSize: 16
                font.bold: true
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
                        color: theme.accent
                        font.bold: true
                    }
                    Label { text: modelData.action }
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
        color: theme.background

        Material.theme: theme.light ? Material.Light : Material.Dark
        Material.accent: theme.accent
        Material.background: theme.background
        Material.foreground: theme.foreground

        MiniPlayerView {
            anchors.fill: parent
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
