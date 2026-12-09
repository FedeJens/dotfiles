import QtQuick
import Quickshell.Services.Mpris

// ---------------------------------------------------------------------------
// DynamicIsland.qml - Apple-style morphing center pill.
//
// States (with spring-animated width/height morphing between all of them):
//   idle    - compact pill with the focused Hyprland window's app icon + title
//   media   - expands automatically while MPRIS media plays: album art,
//             track title/artist, animated equalizer bars and inline playback
//             controls that fade in on hover
//   banner  - temporarily morphs into a Liquid Glass notification banner,
//             then springs back to whatever came before
//
// Notifications arrive through the Theme.notify() signal (fired by the
// NotificationServer in shell.qml) and are queued here.
// ---------------------------------------------------------------------------

Item {
    id: root

    // ---------------- state ------------------------------------------------
    readonly property string displayState: bannerVisible ? "banner"
                                           : (player ? "media" : "idle")

    // ---------------- MPRIS tracking ----------------------------------------
    property MprisPlayer player: null

    function refreshPlayer() {
        const players = Mpris.players.values;
        for (let i = 0; i < players.length; i++) {
            const p = players[i];
            if (p && p.playbackState === MprisPlaybackState.Playing) {
                root.player = p;
                return;
            }
        }
        root.player = null;
    }

    Component.onCompleted: refreshPlayer()

    Connections {
        target: Mpris.players
        function onObjectInsertedPost(obj, idx) { root.refreshPlayer() }
        function onObjectRemovedPost(obj, idx) { root.refreshPlayer() }
    }

    Connections {
        target: root.player
        function onPlaybackStateChanged() { root.refreshPlayer() }
    }

    // ---------------- notification queue ------------------------------------
    property bool bannerVisible: false
    property var currentNoti: null
    property var queue: []

    function pushNotification(appName, summary, body, icon, urgency) {
        const noti = {
            "appName": appName || "Notification",
            "summary": summary || "",
            "body": body || "",
            "icon": icon || "",
            "urgency": urgency || 0
        };
        if (root.queue.length >= 5)
            root.queue.shift();
        root.queue.push(noti);
        root.processQueue();
    }

    function processQueue() {
        if (root.bannerVisible || root.queue.length === 0)
            return;
        root.currentNoti = root.queue.shift();
        root.bannerVisible = true;
        bannerTimer.interval = root.currentNoti.urgency === 2 ? 6500 : 4200;
        bannerTimer.restart();
    }

    function dismissBanner() {
        bannerTimer.stop();
        root.bannerVisible = false;
        nextTimer.restart();
    }

    Connections {
        target: Theme
        function onNotify(appName, summary, body, icon, urgency) {
            root.pushNotification(appName, summary, body, icon, urgency);
        }
    }

    Timer {
        id: bannerTimer
        onTriggered: {
            root.bannerVisible = false;
            nextTimer.restart();
        }
    }

    Timer {
        id: nextTimer
        interval: 380
        onTriggered: root.processQueue()
    }

    // ---------------- sizing (springs) ---------------------------------------
    readonly property bool critical: bannerVisible && currentNoti && currentNoti.urgency === 2

    TextMetrics {
        id: idleMetrics
        font.family: Theme.fontFamily
        font.pixelSize: 11
        text: root.displayState === "idle" ? (Theme.activeWindowTitle || "\u2665 yuno desktop") : ""
    }

    readonly property int idleWidth: Math.round(Theme.clamp(idleMetrics.width + 52, 150, 290))
    readonly property int targetWidth: displayState === "banner" ? 350
                                       : displayState === "media" ? 340
                                       : idleWidth
    readonly property int targetHeight: displayState === "banner" ? 48
                                        : displayState === "media" ? 44
                                        : 34

    width: targetWidth
    Behavior on width {
        SpringAnimation { spring: 3.5; damping: 0.30; mass: 0.75; epsilon: 0.25 }
    }

    height: targetHeight
    Behavior on height {
        SpringAnimation { spring: 3.5; damping: 0.30; mass: 0.75; epsilon: 0.25 }
    }

    scale: islandClick.pressed ? 0.94 : 1.0
    Behavior on scale {
        SpringAnimation { spring: 4.0; damping: 0.34; mass: 0.6; epsilon: 0.25 }
    }

    // Click layer BELOW the glass: handles island-level clicks (banner
    // dismiss, play/pause) while leaving media-control buttons on top free
    // to receive their own events.
    MouseArea {
        id: islandClick
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor

        onClicked: {
            if (root.displayState === "banner") {
                root.dismissBanner();
            } else if (root.displayState === "media") {
                // Same play/pause behavior as the old media pill (playerctl
                // play-pause), now routed through MPRIS directly.
                if (root.player && (root.player.canPlay || root.player.canPause))
                    root.player.togglePlaying();
            }
        }
    }

    // ---------------- glass body ---------------------------------------------
    GlassSurface {
        id: glass
        anchors.fill: parent
        glassRadius: root.height / 2
        tint: root.critical ? Theme.crimson : Theme.obsidian
        tintOpacity: root.critical ? 0.60 : Theme.glassOpacityIsland
        rimColor: root.critical || (root.displayState === "banner" && root.currentNoti && root.currentNoti.urgency === 2)
                  ? Theme.crimson : Theme.pink
        rimOpacity: root.displayState === "banner" ? 0.85 : 0.55
        hoverTint: true
        hoverTintBoost: 0.08

        // Critical notifications get a pulsing crimson rim.
        Rectangle {
            anchors.fill: parent
            radius: parent.glassRadius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(Theme.crimson.r, Theme.crimson.g, Theme.crimson.b, 0.9)
            opacity: root.critical ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 200 } }

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(Theme.crimson.r, Theme.crimson.g, Theme.crimson.b, 0.9)

                SequentialAnimation on opacity {
                    running: root.critical
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.85; duration: 420; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 0.15; duration: 420; easing.type: Easing.InOutQuad }
                }
            }
        }

        // ================= IDLE CONTENT =================
        Item {
            id: idleBox
            anchors.fill: parent
            anchors.margins: 4
            opacity: root.displayState === "idle" ? 1.0 : 0.0
            visible: opacity > 0.01
            enabled: root.displayState === "idle"
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

            Row {
                anchors.centerIn: parent
                spacing: 8

                Item {
                    width: 20
                    height: 20
                    anchors.verticalCenter: parent.verticalCenter

                    readonly property bool iconOk: appIcon.status === Image.Ready

                    Image {
                        id: appIcon
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 40
                        sourceSize.height: 40
                        source: Theme.activeWindowClass ? ("image://icon/" + Theme.activeWindowClass) : ""
                        smooth: true
                    }

                    Text {
                        visible: !parent.iconOk
                        anchors.centerIn: parent
                        text: "\u2665"
                        color: Theme.pink
                        font.family: Theme.fontFamily
                        font.pixelSize: 13
                    }
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(idleMetrics.width, 218)
                    text: Theme.activeWindowTitle || "\u2665 yuno desktop"
                    color: Theme.activeWindowTitle ? Theme.porcelain : Theme.inkMuted
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    elide: Text.ElideRight
                    maximumLineCount: 1
                }
            }
        }

        // ================= MEDIA CONTENT =================
        Item {
            id: mediaBox
            anchors.fill: parent
            anchors.margins: 4
            opacity: root.displayState === "media" ? 1.0 : 0.0
            visible: opacity > 0.01
            enabled: root.displayState === "media"
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                // Album art thumbnail
                Rectangle {
                    width: 36
                    height: 36
                    radius: 9
                    color: Theme.surface
                    clip: true
                    border.width: 1
                    border.color: Theme.alpha(Theme.pink, 0.35)

                    Image {
                        anchors.fill: parent
                        anchors.margins: 1
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        source: root.player && root.player.trackArtUrl ? root.player.trackArtUrl : ""
                        smooth: true
                    }

                    Text {
                        visible: !root.player || !root.player.trackArtUrl
                        anchors.centerIn: parent
                        text: "\uF001"   // nerd font music note
                        color: Theme.pink
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                    }
                }

                Column {
                    width: root.width - 8 - 36 - 10 - 44 - 56
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: root.player ? (root.player.trackTitle || "Untitled") : ""
                        color: Theme.pink
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        width: parent.width
                        text: root.player
                              ? (root.player.trackArtist || root.player.identity || "Unknown artist")
                              : ""
                        color: Theme.blush
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }

            // Animated audio equalizer bars (fixed baseline, explicit layout)
            Item {
                id: eqRow
                width: 21
                height: 26
                anchors.right: parent.right
                anchors.rightMargin: 66
                anchors.verticalCenter: parent.verticalCenter

                readonly property bool playing: root.player
                                                && root.player.playbackState === MprisPlaybackState.Playing

                property var levels: [0.4, 0.75, 0.5, 0.9]

                Repeater {
                    model: 4

                    Rectangle {
                        width: 3
                        radius: 1.5
                        color: Theme.alpha(Theme.pink, 0.85)
                        x: index * 6
                        height: 4 + eqRow.levels[index] * 22
                        y: parent.height - height
                        Behavior on height { NumberAnimation { duration: 130; easing.type: Easing.OutQuad } }
                    }
                }
            }

            Timer {
                interval: 150
                repeat: true
                running: root.displayState === "media" && eqRow.playing
                onTriggered: {
                    const next = [];
                    for (let i = 0; i < 4; i++)
                        next.push(0.15 + Math.random() * 0.85);
                    eqRow.levels = next;
                }
            }

            Connections {
                target: root.player
                function onPlaybackStateChanged() {
                    if (!eqRow.playing)
                        eqRow.levels = [0.1, 0.1, 0.1, 0.1];
                }
            }

            // Inline playback controls (fade in on hover)
            Rectangle {
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: 54
                height: 26
                radius: 13
                color: Theme.alpha(Theme.obsidian, 0.55)
                border.width: 1
                border.color: Theme.alpha(Theme.pink, 0.4)
                opacity: glass.hovered ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                Row {
                    anchors.centerIn: parent
                    spacing: 6

                    Repeater {
                        model: 3

                        Item {
                            width: 14
                            height: 18

                            readonly property bool btnEnabled: index === 0
                                ? (root.player && root.player.canGoPrevious)
                                : (index === 1
                                   ? (root.player && (root.player.canPlay || root.player.canPause))
                                   : (root.player && root.player.canGoNext))

                            Text {
                                anchors.centerIn: parent
                                text: index === 0 ? "\u23EE" : (index === 1 ? "\u23EF" : "\u23ED")
                                color: parent.btnEnabled ? Theme.porcelain : Theme.alpha(Theme.porcelain, 0.35)
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                            }

                            MouseArea {
                                id: btnMa
                                anchors.fill: parent
                                enabled: parent.btnEnabled
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (!root.player)
                                        return;
                                    if (index === 0)
                                        root.player.previous();
                                    else if (index === 1)
                                        root.player.togglePlaying();
                                    else
                                        root.player.next();
                                }
                            }

                            scale: btnMa.pressed ? 0.9 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110 } }
                        }
                    }
                }
            }
        }

        // ================= NOTIFICATION BANNER =================
        Item {
            id: bannerBox
            anchors.fill: parent
            anchors.margins: 4
            opacity: root.displayState === "banner" ? 1.0 : 0.0
            visible: opacity > 0.01
            enabled: root.displayState === "banner"
            Behavior on opacity { NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10

                Item {
                    width: 24
                    height: 24
                    anchors.verticalCenter: parent.verticalCenter

                    readonly property bool iconOk: notiIcon.status === Image.Ready

                    Image {
                        id: notiIcon
                        anchors.fill: parent
                        asynchronous: true
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: 48
                        sourceSize.height: 48
                        source: {
                            const icon = root.currentNoti ? root.currentNoti.icon : "";
                            if (!icon)
                                return "";
                            if (icon.indexOf("/") === 0 || icon.indexOf("file:") === 0)
                                return icon;
                            return "image://icon/" + icon;
                        }
                        smooth: true
                    }

                    Text {
                        visible: !parent.iconOk
                        anchors.centerIn: parent
                        text: "\u2665"
                        color: root.critical ? Theme.porcelain : Theme.pink
                        font.family: Theme.fontFamily
                        font.pixelSize: 14
                    }
                }

                Column {
                    width: root.width - 10 - 24 - 10 - 30
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2

                    Text {
                        width: parent.width
                        text: root.currentNoti ? root.currentNoti.summary : ""
                        color: Theme.porcelain
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }

                    Text {
                        width: parent.width
                        text: {
                            if (!root.currentNoti)
                                return "";
                            const app = root.currentNoti.appName ? root.currentNoti.appName + " \u00B7 " : "";
                            return app + root.currentNoti.body;
                        }
                        color: root.critical ? Theme.blush : Theme.inkMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        maximumLineCount: 1
                    }
                }
            }

            Text {
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: "\u00D7"
                color: Theme.alpha(Theme.porcelain, 0.6)
                font.family: Theme.fontFamily
                font.pixelSize: 13
            }
        }
    }

    // (island-level click handling lives below the glass, see above)
}
