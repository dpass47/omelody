import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: root
    objectName: "homeView"
    property color appForeground
    property color mutedColor
    property color panelColor
    property color surfaceColor
    property color appAccent
    property color appAccentForeground
    property bool reducedMotion: false
    property var recent: []
    property var added: []
    // View-only: selecting a period never changes saved Home preferences.
    property string addedPeriod: "all"
    property var discovery: []
    property var dailyMix: []
    property var onThisDay: []
    property var favorites: []
    property var forgotten: []
    property var rotationTracks: []
    property var unplayedAlbums: []
    property var favoriteAlbums: []
    property var suggestedAlbums: []
    signal browseRequested()
    signal albumRequested(string title, string artist)
    signal genreRequested(string tag)
    property bool customizing: false
    readonly property var preferences: backend.homePreferences
    readonly property bool compact: preferences.density === "compact"
    readonly property bool allSectionsHidden: !preferences.sections.some(s => s.visible)
    property var refreshedCurrentTrackId: 0

    function sectionTitle(id) {
        switch (id) {
        case "continue": return qsTr("Continue listening")
        case "recent": return qsTr("Recently played")
        case "added": return qsTr("Recently added")
        case "discover": return qsTr("Rediscover your library")
        case "dailyMix": return qsTr("Daily Mix")
        case "onThisDay": return qsTr("On this day")
        case "favorites": return qsTr("Your favorites")
        case "forgotten": return qsTr("Forgotten favorites")
        case "rotation": return qsTr("Heavy rotation")
        case "unplayedAlbums": return qsTr("Albums with no recorded plays")
        case "favoriteAlbums": return qsTr("Albums containing favorites")
        case "suggestedAlbums": return qsTr("Albums sharing a library artist group with a favorite track")
        case "milestones": return qsTr("Listening milestones")
        case "genres": return qsTr("Explore your genres")
        }
        return ""
    }
    function sectionDescription(id) {
        switch (id) {
        case "favorites": return qsTr("Tracks you marked as favorites.")
        case "forgotten": return qsTr("Favorites not played in over 30 days.")
        case "rotation": return qsTr("Most played in the last 30 days, based on recorded plays.")
        case "discover": return qsTr("A selection of tracks with few or no recorded plays.")
        case "dailyMix": return qsTr("A daily selection from your local library, changing at midnight UTC.")
        case "onThisDay": return qsTr("Recorded plays on this local calendar date in the previous 100 years.")
        case "unplayedAlbums": return qsTr("Every track in these album groups has no recorded plays.")
        case "favoriteAlbums": return qsTr("Album groups with at least one favorite track.")
        case "suggestedAlbums": return qsTr("Uses the exact library artist grouping of an album containing a favorite track. The grouping uses album artist when present, otherwise track artist. Compilation groups may include unrelated performers.")
        case "genres": return qsTr("Exact genre tag groups from your library; combined tags are shown as stored.")
        }
        return ""
    }
    function cardReason(id) {
        switch (id) {
        case "recent": return qsTr("Recently recorded play")
        case "added": return qsTr("Recently added with a known import date")
        case "favorites": return qsTr("Saved as a favorite")
        case "forgotten": return qsTr("Favorite last played over 30 days ago")
        case "rotation": return qsTr("Recorded plays in the last 30 days")
        case "discover": return qsTr("Few or no recorded plays")
        case "dailyMix": return qsTr("Selected for today's deterministic Daily Mix")
        case "onThisDay": return qsTr("Recorded play on this date in a previous year")
        case "unplayedAlbums": return qsTr("No recorded plays in this album group")
        case "favoriteAlbums": return qsTr("Contains a favorite track")
        case "suggestedAlbums": return qsTr("Shares a library artist group with an album containing a favorite track.")
        }
        return ""
    }
    function emptyMessage(id) {
        const key = id === "added" && addedPeriod !== "all" ? "added_" + addedPeriod : id
        if ((backend.homeRecommendations[key] || []).length > 0)
            return qsTr("Matching items are already shown in other Home sections.")
        switch (id) {
        case "recent": return qsTr("No recorded listening history yet.")
        case "added": return addedPeriod === "all"
                    ? qsTr("No recent additions to show.")
                    : qsTr("No additions with a known import date in this period.")
        case "discover": return qsTr("No tracks available to rediscover.")
        case "dailyMix": return qsTr("No tracks available for your Daily Mix.")
        case "onThisDay": return qsTr("No recorded plays on this date in previous years.")
        case "favorites": return qsTr("No favorite tracks yet.")
        case "forgotten": return qsTr("No favorites qualify for this section yet.")
        case "rotation": return qsTr("No tracks qualify based on recorded plays in the last 30 days.")
        case "unplayedAlbums": return qsTr("No album groups without recorded plays found.")
        case "favoriteAlbums": return qsTr("No album groups containing favorites found.")
        case "suggestedAlbums": return qsTr("No eligible albums share a library artist group with an album containing a favorite track.")
        case "genres": return qsTr("No genre tags found in your library.")
        }
        return ""
    }
    function updateSection(index, field, value) {
        const sections = preferences.sections.map(s => ({ id: s.id, visible: s.visible, pinned: s.pinned }))
        sections[index][field] = value
        backend.setHomePreferences({ version: 3, density: preferences.density, sections: sections })
    }
    function moveSection(index, delta) {
        const sections = preferences.sections.map(s => ({ id: s.id, visible: s.visible, pinned: s.pinned }))
        const target = index + delta
        if (target < 0 || target >= sections.length)
            return
        const item = sections.splice(index, 1)[0]
        sections.splice(target, 0, item)
        backend.setHomePreferences({ version: 3, density: preferences.density, sections: sections })
    }
    function displayedSections() {
        const sections = preferences.sections.slice()
        return sections.filter(s => s.pinned).concat(sections.filter(s => !s.pinned))
    }
    function restoreCustomizationFocus(sectionId, control) {
        Qt.callLater(function() {
            for (let i = 0; i < sectionEditor.count; ++i) {
                const row = sectionEditor.itemAt(i)
                if (row && row.modelData.id === sectionId) {
                    row.focusControl(control)
                    return
                }
            }
        })
    }

    function refresh() {
        backend.requestHomeRecommendations()
    }
    function applyRecommendations() {
        const seen = {}
        const seenAlbums = new Set()
        const sections = displayedSections()
        refreshedCurrentTrackId = backend.hasCurrentTrack ? backend.currentTrackId : 0
        if (refreshedCurrentTrackId && sections.some(s => s.id === "continue" && s.visible))
            seen[refreshedCurrentTrackId] = true
        function unique(items, maximum) {
            const result = []
            for (let i = 0; i < items.length && result.length < maximum; ++i) {
                const item = items[i]
                if (!seen[item.id]) {
                    seen[item.id] = true
                    result.push(item)
                }
            }
            return result
        }
        const results = { recent: [], added: [], dailyMix: [], onThisDay: [], favorites: [], forgotten: [], rotation: [], discover: [], unplayedAlbums: [], favoriteAlbums: [], suggestedAlbums: [] }
        // Reserve forgotten favorites before the broader favorites shelf,
        // even when the latter is displayed first.
        let forgottenReserved = false
        for (let i = 0; i < sections.length; ++i) {
            const s = sections[i]
            // The mix is a stable shelf in its own right, not a queue and not
            // depleted by the other sections in small libraries.
            if (s.id === "dailyMix") {
                if (s.visible)
                    results.dailyMix = (backend.homeRecommendations.dailyMix || []).slice(0, 8)
                continue
            }
            if (s.id === "milestones" || s.id === "genres")
                continue
            if (s.id === "unplayedAlbums" || s.id === "favoriteAlbums" || s.id === "suggestedAlbums") {
                if (s.visible) {
                    const albums = backend.homeRecommendations[s.id] || []
                    for (let j = 0; j < albums.length && results[s.id].length < 6; ++j) {
                        const key = JSON.stringify([albums[j].title, albums[j].artist])
                        if (!seenAlbums.has(key)) {
                            seenAlbums.add(key)
                            results[s.id].push(albums[j])
                        }
                    }
                }
                continue
            }
            if (s.visible && s.id === "favorites" && !forgottenReserved
                    && sections.some(section => section.id === "forgotten" && section.visible)) {
                results.forgotten = unique(backend.homeRecommendations.forgotten || [], 6)
                forgottenReserved = true
            }
            if (s.visible && s.id !== "continue" && !(s.id === "forgotten" && forgottenReserved)) {
                const key = s.id === "added" && addedPeriod !== "all" ? "added_" + addedPeriod : s.id
                results[s.id] = unique(backend.homeRecommendations[key] || [], s.id === "discover" ? 8 : 6)
                if (s.id === "forgotten")
                    forgottenReserved = true
            }
        }
        recent = results.recent
        added = results.added
        favorites = results.favorites
        forgotten = results.forgotten
        rotationTracks = results.rotation
        discovery = results.discover
        dailyMix = results.dailyMix
        onThisDay = results.onThisDay
        unplayedAlbums = results.unplayedAlbums
        favoriteAlbums = results.favoriteAlbums
        suggestedAlbums = results.suggestedAlbums
    }
    Component.onCompleted: refresh()
    onAddedPeriodChanged: applyRecommendations()
    Timer { id: refreshTimer; interval: 100; repeat: false; onTriggered: root.refresh() }
    Connections {
        target: backend
        function onLibraryChanged() { refreshTimer.restart() }
        function onHomeHistoryChanged() { refreshTimer.restart() }
        function onHomePreferencesChanged() { refreshTimer.restart() }
        function onHomeRecommendationsChanged() { root.applyRecommendations() }
        function onPlaybackChanged() {
            if ((backend.hasCurrentTrack ? backend.currentTrackId : 0) !== root.refreshedCurrentTrackId)
                refreshTimer.restart()
        }
    }

    Flickable {
        id: scroller
        anchors.fill: parent
        clip: true
        contentWidth: width
        contentHeight: content.implicitHeight + 64
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar { }
        SmoothWheelScroll { flickable: scroller; reducedMotion: root.reducedMotion }

        ColumnLayout {
            id: content
            x: 28
            y: 28
            width: Math.max(0, scroller.width - 56)
            spacing: 22
            Label { text: qsTr("YOUR MUSIC"); color: root.mutedColor; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1.2 }
            GridLayout {
                Layout.fillWidth: true
                columns: width < 420 ? 2 : 3
                Label { text: qsTr("Home"); color: root.appForeground; font.pixelSize: 30; font.bold: true; Layout.fillWidth: true }
                Button { objectName: "homeRefreshButton"; text: qsTr("Refresh"); onClicked: root.refresh() }
                Button { objectName: "homeCustomizeButton"; text: root.customizing ? qsTr("Done") : qsTr("Customize"); onClicked: root.customizing = !root.customizing }
            }
            ColumnLayout {
                visible: root.customizing
                Layout.fillWidth: true
                Keys.onShortcutOverride: function(event) {
                    if (event.key === Qt.Key_Space)
                        event.accepted = true
                }
                Label { text: qsTr("Pinned sections appear first. Reorder sections within each group."); color: root.mutedColor; wrapMode: Text.Wrap; Layout.fillWidth: true }
                Repeater {
                    id: sectionEditor
                    model: root.preferences.sections
                    delegate: RowLayout {
                        required property var modelData
                        required property int index
                        function focusControl(control) {
                            let target = control === "visible" ? visibilityCheck
                                       : control === "pinned" ? pinCheck
                                       : control === "up" ? upButton : downButton
                            if (!target.enabled)
                                target = control === "up" ? downButton : upButton
                            target.forceActiveFocus()
                        }
                        Layout.fillWidth: true
                        CheckBox {
                            id: visibilityCheck
                            objectName: "homeSectionVisible_" + modelData.id
                            text: root.sectionTitle(modelData.id)
                            checked: modelData.visible
                            Layout.fillWidth: true
                            onClicked: { if (activeFocus) root.restoreCustomizationFocus(modelData.id, "visible"); root.updateSection(index, "visible", checked) }
                        }
                        CheckBox {
                            id: pinCheck
                            objectName: "homeSectionPin_" + modelData.id
                            text: qsTr("Pin")
                            checked: modelData.pinned
                            onClicked: { if (activeFocus) root.restoreCustomizationFocus(modelData.id, "pinned"); root.updateSection(index, "pinned", checked) }
                        }
                        Button { id: upButton; objectName: "homeSectionUp_" + modelData.id; text: qsTr("Up"); enabled: index > 0; Accessible.name: qsTr("Move %1 up").arg(root.sectionTitle(modelData.id)); onClicked: { if (activeFocus) root.restoreCustomizationFocus(modelData.id, "up"); root.moveSection(index, -1) } }
                        Button { id: downButton; objectName: "homeSectionDown_" + modelData.id; text: qsTr("Down"); enabled: index < root.preferences.sections.length - 1; Accessible.name: qsTr("Move %1 down").arg(root.sectionTitle(modelData.id)); onClicked: { if (activeFocus) root.restoreCustomizationFocus(modelData.id, "down"); root.moveSection(index, 1) } }
                    }
                }
                RowLayout {
                    Label { text: qsTr("Density"); color: root.appForeground }
                    ComboBox {
                        objectName: "homeDensity"
                        model: [qsTr("Comfortable"), qsTr("Compact")]
                        currentIndex: root.compact ? 1 : 0
                        onActivated: backend.setHomePreferences({ version: 3, density: currentIndex === 1 ? "compact" : "comfortable", sections: root.preferences.sections })
                    }
                    Button { objectName: "homeResetButton"; text: qsTr("Reset Home"); onClicked: backend.resetHomePreferences() }
                }
            }
            ColumnLayout {
                visible: root.allSectionsHidden
                Layout.fillWidth: true
                Label { objectName: "homeAllHidden"; text: qsTr("All Home sections are hidden."); color: root.mutedColor; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                Button { objectName: "homeShowCustomization"; text: qsTr("Customize"); onClicked: root.customizing = true }
            }
            Label {
                objectName: "homeSnapshotStatus"
                visible: !root.allSectionsHidden && backend.homeRecommendationsState !== "ready"
                text: backend.homeRecommendationsState === "error" ? qsTr("Home recommendations could not be loaded.") : qsTr("Loading Home recommendations…")
                color: root.mutedColor
                wrapMode: Text.WordWrap
                Layout.fillWidth: true
            }
            Repeater {
                model: root.displayedSections()
                delegate: ColumnLayout {
                    required property var modelData
                    readonly property string shelfId: modelData.id
                    readonly property bool albumShelf: modelData.id === "unplayedAlbums" || modelData.id === "favoriteAlbums" || modelData.id === "suggestedAlbums"
                    readonly property var items: modelData.id === "genres" ? (backend.homeRecommendations.genres || []) : modelData.id === "recent" ? root.recent : modelData.id === "added" ? root.added : modelData.id === "onThisDay" ? root.onThisDay : modelData.id === "dailyMix" ? root.dailyMix : modelData.id === "favorites" ? root.favorites : modelData.id === "forgotten" ? root.forgotten : modelData.id === "rotation" ? root.rotationTracks : modelData.id === "discover" ? root.discovery : modelData.id === "unplayedAlbums" ? root.unplayedAlbums : modelData.id === "favoriteAlbums" ? root.favoriteAlbums : modelData.id === "suggestedAlbums" ? root.suggestedAlbums : []
                    visible: modelData.visible
                    Layout.fillWidth: true
                    spacing: 10
                    Rectangle {
                        visible: modelData.id === "continue" && backend.hasCurrentTrack
                        Layout.fillWidth: true
                        implicitHeight: root.compact ? 80 : 110
                        radius: 12
                        color: root.panelColor
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: root.compact ? 8 : 15
                            spacing: 14
                            CoverArt { Layout.preferredWidth: root.compact ? 56 : 78; Layout.preferredHeight: Layout.preferredWidth; artworkUrl: backend.currentArtworkUrl; accentColor: backend.currentArtworkAccent }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Label { text: qsTr("CONTINUE LISTENING"); color: root.mutedColor; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1 }
                                Label { text: backend.currentTitle; color: root.appForeground; font.pixelSize: 16; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
                                Label { text: backend.currentArtist; color: root.mutedColor; elide: Text.ElideRight; Layout.fillWidth: true }
                            }
                            Button { objectName: "homeResumeButton"; text: backend.playing ? qsTr("Pause") : qsTr("Resume"); onClicked: backend.playing ? backend.pausePlayback() : backend.resumePlayback() }
                        }
                    }
                    GridLayout {
                        visible: modelData.id !== "continue" || !backend.hasCurrentTrack
                        Layout.fillWidth: true
                        columns: width < 450 ? 1 : 2
                        Label { text: root.sectionTitle(modelData.id); color: root.appForeground; font.pixelSize: 19; font.bold: true; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                        ComboBox {
                            objectName: modelData.id === "added" ? "homeAddedPeriod" : ""
                            visible: modelData.id === "added"
                            model: [qsTr("All recent additions"), qsTr("Today"), qsTr("This week"), qsTr("This month")]
                            currentIndex: ["all", "today", "week", "month"].indexOf(root.addedPeriod)
                            Accessible.name: qsTr("Recently added period")
                            onActivated: root.addedPeriod = ["all", "today", "week", "month"][currentIndex]
                        }
                    }
                    Label {
                        objectName: "homeEmpty_" + modelData.id
                        visible: modelData.id !== "milestones" && (modelData.id === "continue" ? !backend.hasCurrentTrack : backend.homeRecommendationsState === "ready" && items.length === 0)
                        text: modelData.id === "continue" ? qsTr("Nothing to resume yet.") : root.emptyMessage(modelData.id)
                        color: root.mutedColor
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                    }
                    Label { visible: modelData.id !== "continue" && backend.homeRecommendationsState === "ready" && items.length > 0 && root.sectionDescription(modelData.id) !== ""; text: root.sectionDescription(modelData.id); color: root.mutedColor; font.pixelSize: 11; wrapMode: Text.WordWrap; Layout.fillWidth: true }
                    ColumnLayout {
                        id: milestonePanel
                        objectName: modelData.id === "milestones" ? "homeMilestones" : ""
                        visible: modelData.id === "milestones" && backend.homeRecommendationsState === "ready"
                        Layout.fillWidth: true
                        readonly property var stats: backend.homeRecommendations.milestones || ({ starts: 0, milliseconds: 0 })
                        function target(value, levels) {
                            for (let i = 0; i < levels.length; ++i)
                                if (value < levels[i]) return levels[i]
                            return levels[levels.length - 1]
                        }
                        Label {
                            text: qsTr("Private, retained local history. Plays are starts, not completed listens; time is measured since tracking began. Removing tracks can reduce totals.")
                            color: root.mutedColor
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }
                        Label {
                            id: startsLabel
                            objectName: modelData.id === "milestones" ? "homeMilestoneStarts" : ""
                            text: parent.stats.starts >= 1000
                                  ? qsTr("Play starts: %1 — final milestone reached").arg(Number(parent.stats.starts).toLocaleString(Qt.locale(), 'f', 0))
                                  : qsTr("Play starts: %1 / %2").arg(Number(parent.stats.starts).toLocaleString(Qt.locale(), 'f', 0)).arg(parent.target(parent.stats.starts, [1, 10, 50, 100, 500, 1000]).toLocaleString(Qt.locale(), 'f', 0))
                            color: root.appForeground
                            Layout.fillWidth: true
                        }
                        ProgressBar { objectName: modelData.id === "milestones" ? "homeMilestoneStartsProgress" : ""; Layout.fillWidth: true; Accessible.name: startsLabel.text; from: 0; to: milestonePanel.target(milestonePanel.stats.starts, [1, 10, 50, 100, 500, 1000]); value: Math.min(to, milestonePanel.stats.starts) }
                        Label {
                            id: timeLabel
                            objectName: modelData.id === "milestones" ? "homeMilestoneTime" : ""
                            text: parent.stats.milliseconds >= 360000000
                                  ? qsTr("Measured minutes: %1 — final milestone reached").arg(Math.floor(parent.stats.milliseconds / 60000).toLocaleString(Qt.locale(), 'f', 0))
                                  : qsTr("Measured minutes: %1 / %2").arg(Math.floor(parent.stats.milliseconds / 60000).toLocaleString(Qt.locale(), 'f', 0)).arg((parent.target(parent.stats.milliseconds, [60000, 600000, 3600000, 36000000, 360000000]) / 60000).toLocaleString(Qt.locale(), 'f', 0))
                            color: root.appForeground
                            Layout.fillWidth: true
                        }
                        ProgressBar { objectName: modelData.id === "milestones" ? "homeMilestoneTimeProgress" : ""; Layout.fillWidth: true; Accessible.name: timeLabel.text; from: 0; to: milestonePanel.target(milestonePanel.stats.milliseconds, [60000, 600000, 3600000, 36000000, 360000000]) / 60000; value: Math.min(to, milestonePanel.stats.milliseconds / 60000) }
                    }
                    GridLayout {
                        visible: modelData.id !== "continue" && modelData.id !== "milestones" && modelData.id !== "genres" && backend.homeRecommendationsState === "ready"
                        Layout.fillWidth: true
                        columns: Math.max(1, Math.floor(width / 220))
                        columnSpacing: 10
                        rowSpacing: 10
                        Repeater {
                            model: shelfId === "genres" ? [] : items
                            delegate: Rectangle {
                                id: card
                                required property var modelData
                                readonly property bool albumCard: albumShelf
                                readonly property string reason: root.cardReason(shelfId)
                                function activate() {
                                    if (albumCard) root.albumRequested(modelData.title, modelData.artist)
                                    else backend.playTrack(modelData.id)
                                }
                                objectName: albumCard ? "homeAlbumCard" : "homeTrackCard"
                                Layout.fillWidth: true
                                implicitHeight: root.compact ? 68 : 80
                                radius: 8
                                color: cardHover.hovered ? root.surfaceColor : root.panelColor
                                HoverHandler { id: cardHover }
                                Accessible.role: Accessible.Button
                                Accessible.onPressAction: activate()
                                Accessible.name: modelData.title + " — " + modelData.artist + ". " + reason
                                ToolTip {
                                    visible: cardHover.hovered || card.activeFocus
                                    delay: 420
                                    text: card.reason
                                }
                                activeFocusOnTab: true
                                border.width: activeFocus ? 2 : 0
                                border.color: root.appAccent
                                Keys.onReturnPressed: activate()
                                Keys.onSpacePressed: activate()
                                Keys.onShortcutOverride: function(event) {
                                    if (event.key === Qt.Key_Space)
                                        event.accepted = true
                                }
                                TapHandler { onTapped: activate() }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 10
                                    CoverArt { Layout.preferredWidth: root.compact ? 36 : 50; Layout.preferredHeight: Layout.preferredWidth; artworkUrl: modelData.artwork; accentColor: modelData.accent }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Label { text: modelData.title; color: root.appForeground; font.bold: true; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Label { text: modelData.artist; color: root.mutedColor; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Label { objectName: "homeCardReason"; text: card.reason; color: root.mutedColor; font.pixelSize: 10; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                }
                            }
                        }
                    }
                    Flow {
                        visible: modelData.id === "genres" && backend.homeRecommendationsState === "ready"
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: shelfId === "genres" ? items : []
                            delegate: Button {
                                required property var modelData
                                objectName: "homeGenreCard"
                                text: modelData.tag
                                Accessible.name: qsTr("Browse genre tag: %1").arg(modelData.tag)
                                onClicked: root.genreRequested(modelData.tag)
                            }
                        }
                    }
                }
            }
            Button { objectName: "homeBrowseButton"; text: qsTr("Browse all songs"); onClicked: root.browseRequested() }
        }
    }
}
