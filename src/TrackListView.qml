import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

Item {
    id: root

    property var model: null
    property string emptyText: qsTr("No tracks to show")
    property bool showAlbumColumn: true
    property bool playlistMode: false
    property bool sortEnabled: false
    property string sortBy: "title"
    property bool sortAscending: true
    property real currentTrackId: 0
    property bool isPlaying: false

    property bool appLight: theme.light
    property color appAccent: theme.accent
    property color appForeground: theme.foreground
    property color mutedColor: theme.colors.muted
    property color selectionColor: theme.colors.selection

    signal playRequested(real trackId)
    signal favoriteToggled(real trackId)
    signal playlistPickerRequested(real trackId)
    signal enqueueRequested(real trackId)
    signal infoRequested(real trackId)
    signal sortRequested(string column)
    signal moveRequested(real trackId, int toIndex)
    signal removeRequested(real trackId)

    function sortMarker(column) {
        if (!sortEnabled || sortBy !== column)
            return ""
        return sortAscending ? " ↑" : " ↓"
    }

    function formatDuration(seconds) {
        if (seconds === undefined || seconds === null || seconds < 0)
            return "—:—"
        const total = Math.floor(seconds)
        const mins = Math.floor(total / 60)
        const secs = total % 60
        return mins + ":" + (secs < 10 ? "0" + secs : "" + secs)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Table header
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 12
            Layout.rightMargin: 12
            Layout.preferredHeight: 32
            spacing: 12
            visible: list.count > 0

            Label {
                Layout.preferredWidth: 32
                horizontalAlignment: Text.AlignHCenter
                text: "#"
                font.pixelSize: 11
                font.bold: true
                color: root.mutedColor
            }
            Item { Layout.preferredWidth: 38 }
            Label {
                Layout.fillWidth: true
                text: qsTr("Title") + root.sortMarker("title")
                font.pixelSize: 11
                font.bold: true
                color: root.sortEnabled && root.sortBy === "title" ? root.appAccent : root.mutedColor
                MouseArea {
                    anchors.fill: parent
                    enabled: root.sortEnabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.sortRequested("title")
                }
            }
            Label {
                visible: root.showAlbumColumn && root.width >= 620
                Layout.preferredWidth: Math.min(220, root.width * 0.25)
                text: qsTr("Album") + root.sortMarker("album")
                font.pixelSize: 11
                font.bold: true
                color: root.sortEnabled && root.sortBy === "album" ? root.appAccent : root.mutedColor
                elide: Text.ElideRight
                MouseArea {
                    anchors.fill: parent
                    enabled: root.sortEnabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.sortRequested("album")
                }
            }
            Label {
                Layout.preferredWidth: 58
                horizontalAlignment: Text.AlignRight
                text: qsTr("Time") + root.sortMarker("duration")
                font.pixelSize: 11
                font.bold: true
                color: root.sortEnabled && root.sortBy === "duration" ? root.appAccent : root.mutedColor
                MouseArea {
                    anchors.fill: parent
                    enabled: root.sortEnabled
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.sortRequested("duration")
                }
            }
            Item { Layout.preferredWidth: root.playlistMode ? 104 : 138 }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            visible: list.count > 0
            color: Qt.alpha(root.selectionColor, 0.7)
        }

        ListView {
            id: list
            objectName: "trackList"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: root.model
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            SmoothWheelScroll {
                flickable: list
                stepSize: 120
                duration: 250
                reducedMotion: backend.reducedMotion
            }

            delegate: Rectangle {
                id: rowItem
                required property int index
                required property var trackId
                required property string title
                required property string artist
                required property string album
                required property int trackNumber
                required property int durationSeconds
                required property string artworkUrl
                required property string artworkAccent
                required property bool favorite

                readonly property bool isCurrent: trackId === root.currentTrackId

                width: ListView.view.width
                height: 56
                radius: 6
                color: {
                    if (isCurrent)
                        return Qt.alpha(root.appAccent, root.appLight ? 0.14 : 0.17)
                    if (rowHover.hovered)
                        return Qt.alpha(root.selectionColor, 0.45)
                    return "transparent"
                }

                HoverHandler { id: rowHover }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.alpha(root.selectionColor, 0.28)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    // Clickable main track area
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.playRequested(rowItem.trackId)
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 12

                            Item {
                                Layout.preferredWidth: 32
                                Layout.preferredHeight: 24

                                Icon {
                                    anchors.centerIn: parent
                                    visible: (rowItem.isCurrent && root.isPlaying) || rowHover.hovered
                                    name: rowItem.isCurrent && root.isPlaying ? "waveform" : "play"
                                    size: 13
                                    color: rowItem.isCurrent ? root.appAccent : root.appForeground
                                }

                                Label {
                                    anchors.centerIn: parent
                                    visible: !((rowItem.isCurrent && root.isPlaying) || rowHover.hovered)
                                    text: String(rowItem.index + 1)
                                    font.pixelSize: 12
                                    font.bold: rowItem.isCurrent
                                    color: rowItem.isCurrent ? root.appAccent : root.mutedColor
                                }
                            }

                            CoverArt {
                                Layout.preferredWidth: 38
                                Layout.preferredHeight: 38
                                artworkUrl: rowItem.artworkUrl
                                accentColor: rowItem.artworkAccent
                                fallbackAccent: root.appAccent
                                cornerRadius: 5
                                glyphSize: 15
                                decodeSize: 76
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Label {
                                    Layout.fillWidth: true
                                    text: rowItem.title
                                    font.pixelSize: 13
                                    font.bold: rowItem.isCurrent
                                    color: rowItem.isCurrent ? root.appAccent : root.appForeground
                                    elide: Text.ElideRight
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: rowItem.artist !== "" ? rowItem.artist : qsTr("Unknown artist")
                                    font.pixelSize: 11
                                    color: root.mutedColor
                                    elide: Text.ElideRight
                                }
                            }

                            Label {
                                visible: root.showAlbumColumn && root.width >= 620
                                Layout.preferredWidth: Math.min(220, root.width * 0.25)
                                text: rowItem.album !== "" ? rowItem.album : "—"
                                font.pixelSize: 12
                                color: root.mutedColor
                                elide: Text.ElideRight
                            }

                            Label {
                                Layout.preferredWidth: 58
                                horizontalAlignment: Text.AlignRight
                                text: root.formatDuration(rowItem.durationSeconds)
                                font.pixelSize: 12
                                color: root.mutedColor
                            }
                        }
                    }

                    // Row actions
                    RowLayout {
                        visible: !root.playlistMode
                        Layout.preferredWidth: 138
                        spacing: 0

                        ToolButton {
                            id: infoBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Track info & tags")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "info"
                                    size: 15
                                    color: infoBtn.hovered ? root.appAccent : root.mutedColor
                                }
                            }
                            onClicked: root.infoRequested(rowItem.trackId)
                        }

                        ToolButton {
                            id: favBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: rowItem.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: rowItem.favorite ? "heart-filled" : "heart"
                                    size: 15
                                    color: rowItem.favorite ? root.appAccent : (favBtn.hovered ? root.appForeground : root.mutedColor)
                                }
                            }
                            onClicked: root.favoriteToggled(rowItem.trackId)
                        }

                        ToolButton {
                            id: plBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Add to playlist")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "playlist"
                                    size: 15
                                    color: plBtn.hovered ? root.appAccent : root.mutedColor
                                }
                            }
                            onClicked: root.playlistPickerRequested(rowItem.trackId)
                        }

                        ToolButton {
                            id: qBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Add to queue")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "plus"
                                    size: 15
                                    color: qBtn.hovered ? root.appAccent : root.mutedColor
                                }
                            }
                            onClicked: root.enqueueRequested(rowItem.trackId)
                        }
                    }

                    RowLayout {
                        visible: root.playlistMode
                        Layout.preferredWidth: 104
                        spacing: 2

                        ToolButton {
                            id: upBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            enabled: rowItem.index > 0
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Move up")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "arrow-up"
                                    size: 14
                                    color: upBtn.enabled ? root.mutedColor : Qt.alpha(root.mutedColor, 0.35)
                                }
                            }
                            onClicked: root.moveRequested(rowItem.trackId, rowItem.index - 1)
                        }

                        ToolButton {
                            id: downBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            enabled: rowItem.index + 1 < list.count
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Move down")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "arrow-down"
                                    size: 14
                                    color: downBtn.enabled ? root.mutedColor : Qt.alpha(root.mutedColor, 0.35)
                                }
                            }
                            onClicked: root.moveRequested(rowItem.trackId, rowItem.index + 1)
                        }

                        ToolButton {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Remove from playlist")
                            contentItem: Item {
                                Icon {
                                    anchors.centerIn: parent
                                    name: "close"
                                    size: 14
                                    color: root.mutedColor
                                }
                            }
                            onClicked: root.removeRequested(rowItem.trackId)
                        }
                    }
                }
            }
        }
    }

    Label {
        anchors.centerIn: parent
        visible: list.count === 0
        text: root.emptyText
        color: root.mutedColor
        font.pixelSize: 14
    }
}
