import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.SystemTray
import Quickshell.Services.Pipewire

// ---------------------------------------------------------------------------
// Bar.qml - the top Liquid Glass strip, instantiated once per screen.
//
// Left:   "♥ YUNO" rofi launcher pill + workspace pill (1-8) with a glowing
//         pastel-pink indicator that glides between workspaces on springs.
// Center: DynamicIsland (idle / media / notification morphing pill).
// Right:  system tray pill, clock pill (opens the calendar popover) and the
//         status pill (wifi / bluetooth / volume / battery - opens the
//         Control Center, right-click mutes, wheel adjusts volume).
//
// The ControlCenter, CalendarPopup and OsdPopup windows are hosted here as
// child windows pinned to this bar's screen.
// ---------------------------------------------------------------------------

PanelWindow {
    id: root
    property var modelData
    screen: modelData

    anchors {
        top: true
        left: true
        right: true
    }
    margins {
        top: Theme.barTopMargin
        left: Theme.barSideMargin
        right: Theme.barSideMargin
    }
    implicitHeight: Theme.barHeight
    color: "transparent"

    WlrLayershell.namespace: "yuno:bar"

    // ---------------- popovers hosted on this screen -------------------------
    ControlCenter {
        id: cc
        screen: root.screen
    }

    CalendarPopup {
        id: cal
        screen: root.screen
        rightOffset: Theme.barSideMargin + statusPill.width + Theme.spacing + clockPill.width + Theme.spacing
    }

    OsdPopup {
        id: osd
        screen: root.screen
    }

    // ---------------- clock ---------------------------------------------------
    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    // ---------------- state ----------------------------------------------------
    readonly property int activeWs: Hyprland.focusedWorkspace
                                    ? Theme.clamp(Hyprland.focusedWorkspace.id, 1, 8) : 1

    readonly property var sinkAudio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
    readonly property real sinkVolume: sinkAudio ? sinkAudio.volume : 0
    readonly property bool sinkMuted: sinkAudio ? sinkAudio.muted : false

    // ---------------- network / bluetooth poll ---------------------------------
    Process {
        id: netProc
        command: ["sh", "-c",
            "W=$(nmcli radio wifi 2>/dev/null); " +
            "S=$(nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | grep ':802-11-wireless' | head -n1 | cut -d: -f1); " +
            "B=$(bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && echo yes || echo no); " +
            "echo \"$W|$S|$B\""]
        stdout: SplitParser {
            onRead: data => {
                const p = data.split("|");
                Theme.wifiOn = p[0] === "enabled";
                Theme.wifiSsid = p[1] || "";
                Theme.btOn = p[2] === "yes";
            }
        }
    }

    Timer {
        interval: 4000
        running: true
        repeat: true
        onTriggered: netProc.running = true
    }

    Component.onCompleted: netProc.running = true

    // ---------------- bar content ----------------------------------------------
    Item {
        id: barContent
        anchors.fill: parent

        // ===== LEFT CLUSTER =====
        Row {
            id: leftCluster
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacing

            // ♥ YUNO launcher (crimson glass, opens rofi - preserved behavior)
            GlassSurface {
                width: launcherRow.implicitWidth + 28
                height: 34
                glassRadius: Theme.pillRadius
                tint: Theme.crimson
                tintOpacity: 0.62
                rimColor: Theme.crimson
                rimOpacity: 0.85
                hoverTint: true
                hoverTintBoost: 0.14

                Row {
                    id: launcherRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: "\u2665"
                        color: Theme.porcelain
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "YUNO"
                        color: Theme.porcelain
                        font.family: Theme.fontFamily
                        font.pixelSize: 12
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: launcherMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["rofi", "-show", "drun"])
                }

                scale: launcherMa.pressed ? 0.94 : 1.0
                Behavior on scale {
                    SpringAnimation { spring: 4.0; damping: 0.34; mass: 0.6; epsilon: 0.25 }
                }
            }

            // Workspace pill: 8 cells + glowing indicator gliding on springs.
            // Wheel scrolls through workspaces.
            GlassSurface {
                id: wsPill
                width: 242
                height: 34
                glowStrength: 0.12

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    hoverEnabled: true
                    onWheel: wheel => {
                        const dir = wheel.angleDelta.y > 0 ? -1 : 1;
                        const next = Theme.clamp(root.activeWs + dir, 1, 8);
                        Hyprland.dispatch("workspace " + next);
                    }
                }

                Item {
                    id: wsInner
                    anchors.centerIn: parent
                    width: 222
                    height: 26

                    // Sliding glowing indicator
                    Rectangle {
                        id: wsIndicator
                        width: 24
                        height: 24
                        radius: 12
                        y: 1
                        x: 1 + (root.activeWs - 1) * 28
                        color: Theme.pink
                        border.width: 1
                        border.color: Theme.alpha(Theme.crimson, 0.8)

                        Behavior on x {
                            SpringAnimation { spring: 4.0; damping: 0.30; mass: 0.8; epsilon: 0.25 }
                        }

                        // soft halo behind the pill
                        Rectangle {
                            anchors.centerIn: parent
                            width: 32
                            height: 32
                            radius: 16
                            color: Theme.alpha(Theme.pink, 0.20)
                            z: -1
                        }
                    }

                    Row {
                        spacing: 2

                        Repeater {
                            model: 8

                            Item {
                                id: wsCell
                                width: 26
                                height: 26

                                readonly property bool isActive: root.activeWs === index + 1

                                Text {
                                    anchors.centerIn: parent
                                    text: index + 1
                                    color: wsCell.isActive ? Theme.obsidian : Theme.pink
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Hyprland.dispatch("workspace " + (index + 1))
                                }
                            }
                        }
                    }
                }
            }
        }

        // ===== CENTER: DYNAMIC ISLAND =====
        DynamicIsland {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
        }

        // ===== RIGHT CLUSTER =====
        Row {
            id: rightCluster
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Theme.spacing

            // System tray pill
            GlassSurface {
                visible: SystemTray.items.values.length > 0
                width: visible ? trayRow.implicitWidth + 18 : 0
                height: 34

                Row {
                    id: trayRow
                    anchors.centerIn: parent
                    spacing: 10

                    Repeater {
                        model: SystemTray.items

                        Item {
                            id: trayIconWrap
                            width: 16
                            height: 16
                            anchors.verticalCenter: parent.verticalCenter

                            scale: trayHover.hovered ? 1.18 : 1.0
                            Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                            Image {
                                anchors.fill: parent
                                asynchronous: true
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: 32
                                sourceSize.height: 32
                                source: modelData.icon
                                smooth: true
                                mipmap: true
                            }

                            HoverHandler {
                                id: trayHover
                                cursorShape: Qt.PointingHandCursor
                            }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                                function showMenu() {
                                    const p = trayIconWrap.mapToItem(null, trayIconWrap.width / 2, trayIconWrap.height);
                                    modelData.display(root, Math.round(p.x), Math.round(p.y));
                                }

                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton || modelData.onlyMenu)
                                        showMenu();
                                    else if (mouse.button === Qt.MiddleButton)
                                        modelData.secondaryActivate();
                                    else
                                        modelData.activate();
                                }
                            }
                        }
                    }
                }
            }

            // Clock pill -> opens the calendar popover
            GlassSurface {
                id: clockPill
                width: clockRow.implicitWidth + 26
                height: 34
                hoverTint: true

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        text: Theme.shortDate(clock.date)
                        color: Theme.pink
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: Theme.pad2(clock.hours) + ":" + Theme.pad2(clock.minutes)
                        color: Theme.porcelain
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: clockMa
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (cal.visible)
                            cal.close();
                        else {
                            cc.close();
                            cal.open();
                        }
                    }
                }

                scale: clockMa.pressed ? 0.94 : 1.0
                Behavior on scale {
                    SpringAnimation { spring: 4.0; damping: 0.34; mass: 0.6; epsilon: 0.25 }
                }
            }

            // Status pill -> opens the Control Center.
            // Right-click toggles mute and wheel adjusts volume, exactly like
            // the original rice (wpctl commands preserved).
            GlassSurface {
                id: statusPill
                width: statusRow.implicitWidth + 26
                height: 34
                rimColor: Theme.crimson
                rimOpacity: 0.65
                hoverTint: true

                Row {
                    id: statusRow
                    anchors.centerIn: parent
                    spacing: 9

                    Text {
                        text: "\uF1EB"   // nerd font wifi
                        color: Theme.wifiOn ? Theme.pink : Theme.inkMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "\uF294"   // nerd font bluetooth-b
                        color: Theme.btOn ? Theme.pink : Theme.inkMuted
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.sinkMuted ? "\uF026" : "\uF028"   // volume-off / volume-up
                        color: root.sinkMuted ? Theme.crimson : Theme.pink
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: root.sinkMuted ? "mute" : Math.round(root.sinkVolume * 100) + "%"
                        color: Theme.porcelain
                        font.family: Theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        text: "\u2665 " + Theme.batteryText
                        color: Theme.rosy
                        font.family: Theme.fontFamily
                        font.pixelSize: 11
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    id: statusMa
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    hoverEnabled: true

                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"]);
                        } else {
                            if (cc.visible)
                                cc.close();
                            else {
                                cal.close();
                                cc.open();
                            }
                        }
                    }

                    onWheel: wheel => {
                        if (wheel.angleDelta.y > 0)
                            Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "5%+"]);
                        else
                            Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.5", "@DEFAULT_AUDIO_SINK@", "5%-"]);
                    }
                }

                scale: statusMa.pressed ? 0.94 : 1.0
                Behavior on scale {
                    SpringAnimation { spring: 4.0; damping: 0.34; mass: 0.6; epsilon: 0.25 }
                }
            }
        }
    }
}
