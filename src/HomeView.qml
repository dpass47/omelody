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
    property var discovery: []
    signal browseRequested()

    function refresh() {
        const seen = {}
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
        recent = unique(backend.homeTracks("recent"), 6)
        added = unique(backend.homeTracks("added"), 6)
        discovery = unique(backend.homeTracks("discover"), 8)
    }
    Component.onCompleted: refresh()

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
            RowLayout {
                Layout.fillWidth: true
                Label { text: qsTr("Home"); color: root.appForeground; font.pixelSize: 30; font.bold: true; Layout.fillWidth: true }
                Button { objectName: "homeRefreshButton"; text: qsTr("Refresh"); onClicked: root.refresh() }
            }
            Rectangle {
                visible: backend.hasCurrentTrack
                Layout.fillWidth: true
                implicitHeight: 110
                radius: 12
                color: root.panelColor
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 15
                    spacing: 14
                    CoverArt { Layout.preferredWidth: 78; Layout.preferredHeight: 78; artworkUrl: backend.currentArtworkUrl; accentColor: backend.currentArtworkAccent }
                    ColumnLayout {
                        Layout.fillWidth: true
                        Label { text: qsTr("CONTINUE LISTENING"); color: root.mutedColor; font.pixelSize: 10; font.bold: true; font.letterSpacing: 1 }
                        Label { text: backend.currentTitle; color: root.appForeground; font.pixelSize: 16; font.bold: true; elide: Text.ElideRight; Layout.fillWidth: true }
                        Label { text: backend.currentArtist; color: root.mutedColor; elide: Text.ElideRight; Layout.fillWidth: true }
                    }
                    Button {
                        objectName: "homeResumeButton"
                        text: backend.playing ? qsTr("Playing") : qsTr("Resume")
                        enabled: !backend.playing
                        onClicked: backend.resumePlayback()
                    }
                }
            }
            Repeater {
                model: [
                    { title: qsTr("Recently played"), items: root.recent },
                    { title: qsTr("Recently added"), items: root.added },
                    { title: qsTr("Rediscover your library"), items: root.discovery }
                ]
                delegate: ColumnLayout {
                    required property var modelData
                    visible: modelData.items.length > 0
                    Layout.fillWidth: true
                    spacing: 10
                    Label { text: modelData.title; color: root.appForeground; font.pixelSize: 19; font.bold: true }
                    GridLayout {
                        Layout.fillWidth: true
                        columns: Math.max(1, Math.floor(width / 220))
                        columnSpacing: 10
                        rowSpacing: 10
                        Repeater {
                            model: modelData.items
                            delegate: Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 66
                                radius: 8
                                color: cardHover.hovered ? root.surfaceColor : root.panelColor
                                HoverHandler { id: cardHover }
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.title + " — " + modelData.artist
                                activeFocusOnTab: true
                                border.width: activeFocus ? 2 : 0
                                border.color: root.appAccent
                                Keys.onReturnPressed: backend.playTrack(modelData.id)
                                Keys.onSpacePressed: backend.playTrack(modelData.id)
                                TapHandler { onTapped: backend.playTrack(modelData.id) }
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.margins: 8
                                    spacing: 10
                                    CoverArt { Layout.preferredWidth: 50; Layout.preferredHeight: 50; artworkUrl: modelData.artwork; accentColor: modelData.accent }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 3
                                        Label { text: modelData.title; color: root.appForeground; font.bold: true; font.pixelSize: 12; elide: Text.ElideRight; Layout.fillWidth: true }
                                        Label { text: modelData.artist; color: root.mutedColor; font.pixelSize: 11; elide: Text.ElideRight; Layout.fillWidth: true }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Button { text: qsTr("Browse all songs"); onClicked: root.browseRequested() }
        }
    }
}
