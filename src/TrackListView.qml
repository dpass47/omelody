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
                color: theme.colors.muted
            }
            Item { Layout.preferredWidth: 36 }
            Label {
                Layout.fillWidth: true
                text: qsTr("Title") + root.sortMarker("title")
                font.pixelSize: 11
                font.bold: true
                color: root.sortEnabled && root.sortBy === "title" ? theme.accent : theme.colors.muted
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
                color: root.sortEnabled && root.sortBy === "album" ? theme.accent : theme.colors.muted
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
                color: root.sortEnabled && root.sortBy === "duration" ? theme.accent : theme.colors.muted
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
            color: Qt.alpha(theme.colors.selection, 0.7)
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
                height: 54
                radius: Math.min(4, theme.radius)
                color: {
                    if (isCurrent)
                        return Qt.alpha(theme.accent, theme.light ? 0.14 : 0.18)
                    if (rowHover.hovered)
                        return Qt.alpha(theme.colors.selection, 0.45)
                    return "transparent"
                }

                HoverHandler { id: rowHover }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Qt.alpha(theme.colors.selection, 0.35)
                }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12

                    // Clickable main track area (single click selects, double-click or play button plays)
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true

                        MouseArea {
                            anchors.fill: parent
                            onClicked: root.playRequested(rowItem.trackId)
                        }

                        RowLayout {
                            anchors.fill: parent
                            spacing: 12

                            Label {
                                Layout.preferredWidth: 32
                                horizontalAlignment: Text.AlignHCenter
                                text: rowItem.isCurrent && root.isPlaying ? "▶" : String(rowItem.index + 1)
                                font.pixelSize: 12
                                font.bold: rowItem.isCurrent
                                color: rowItem.isCurrent ? theme.accent : theme.colors.muted
                            }

                            CoverArt {
                                Layout.preferredWidth: 36
                                Layout.preferredHeight: 36
                                artworkUrl: rowItem.artworkUrl
                                accentColor: rowItem.artworkAccent
                                glyphSize: 14
                                decodeSize: 72
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 2

                                Label {
                                    Layout.fillWidth: true
                                    text: rowItem.title
                                    font.pixelSize: 13
                                    font.bold: rowItem.isCurrent
                                    color: rowItem.isCurrent ? theme.accent : theme.foreground
                                    elide: Text.ElideRight
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: rowItem.artist !== "" ? rowItem.artist : qsTr("Unknown artist")
                                    font.pixelSize: 11
                                    color: theme.colors.muted
                                    elide: Text.ElideRight
                                }
                            }

                            Label {
                                visible: root.showAlbumColumn && root.width >= 620
                                Layout.preferredWidth: Math.min(220, root.width * 0.25)
                                text: rowItem.album !== "" ? rowItem.album : "—"
                                font.pixelSize: 12
                                color: theme.colors.muted
                                elide: Text.ElideRight
                            }

                            Label {
                                Layout.preferredWidth: 58
                                horizontalAlignment: Text.AlignRight
                                text: root.formatDuration(rowItem.durationSeconds)
                                font.pixelSize: 12
                                color: theme.colors.muted
                            }
                        }
                    }

                    // Row actions (always stay on a single line, fixed total width)
                    RowLayout {
                        visible: !root.playlistMode
                        Layout.preferredWidth: 138
                        spacing: 0

                        ToolButton {
                            id: infoBtn
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 34
                            text: "ⓘ"
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Track info & tags")
                            contentItem: Label {
                                text: infoBtn.text
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.pixelSize: 13
                                color: infoBtn.hovered ? theme.accent : theme.colors.muted
                            }
                            onClicked: root.infoRequested(rowItem.trackId)
                        }

                        ToolButton {
                            id: favBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            text: rowItem.favorite ? "♥" : "♡"
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: rowItem.favorite ? qsTr("Remove from favorites") : qsTr("Add to favorites")
                            contentItem: Label {
                                text: favBtn.text
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.pixelSize: 15
                                color: rowItem.favorite ? theme.accent : theme.colors.muted
                            }
                            onClicked: root.favoriteToggled(rowItem.trackId)
                        }

                        ToolButton {
                            id: plBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            text: "☷"
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Add to playlist")
                            contentItem: Label {
                                text: plBtn.text
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.pixelSize: 14
                                color: plBtn.hovered ? theme.accent : theme.colors.muted
                            }
                            onClicked: root.playlistPickerRequested(rowItem.trackId)
                        }

                        ToolButton {
                            id: qBtn
                            Layout.preferredWidth: 34
                            Layout.preferredHeight: 34
                            text: "+"
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Add to queue")
                            contentItem: Label {
                                text: qBtn.text
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                font.pixelSize: 16
                                color: qBtn.hovered ? theme.accent : theme.colors.muted
                            }
                            onClicked: root.enqueueRequested(rowItem.trackId)
                        }
                    }

                    RowLayout {
                        visible: root.playlistMode
                        Layout.preferredWidth: 104
                        spacing: 2

                        ToolButton {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            text: "↑"
                            enabled: rowItem.index > 0
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Move up")
                            onClicked: root.moveRequested(rowItem.trackId, rowItem.index - 1)
                        }

                        ToolButton {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            text: "↓"
                            enabled: rowItem.index + 1 < list.count
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Move down")
                            onClicked: root.moveRequested(rowItem.trackId, rowItem.index + 1)
                        }

                        ToolButton {
                            Layout.preferredWidth: 32
                            Layout.preferredHeight: 32
                            text: "×"
                            focusPolicy: Qt.NoFocus
                            Material.roundedScale: theme.radius
                            ToolTip.visible: hovered
                            ToolTip.text: qsTr("Remove from playlist")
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
        color: theme.colors.muted
        font.pixelSize: 14
    }
}
