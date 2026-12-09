import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire

// ---------------------------------------------------------------------------
// OsdPopup.qml - floating Liquid Glass OSD pill.
//
// Pops up at the bottom-center of the screen whenever the volume or the
// backlight changes - including changes made through the XF86 keybinds in
// hyprland.conf (wpctl / brightnessctl), because it watches the PipeWire
// default sink directly and polls the backlight state.
//
// It slides up on a spring, holds for ~1.6 s, then fades and slides away.
// ---------------------------------------------------------------------------

PanelWindow {
    id: root
    screen: parentScreen

    // Assigned by Bar.qml
    property var parentScreen

    anchors {
        bottom: true
    }
    margins {
        bottom: 28
    }
    implicitWidth: 320
    implicitHeight: 78
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: false

    WlrLayershell.namespace: "yuno:osd"
    WlrLayershell.layer: WlrLayer.Overlay

    // ---------------- state -----------------------------------------------------
    property bool shown: false
    property string kind: "volume"        // "volume" | "brightness"
    property bool booted: false           // startup grace period
    property bool hadBrightness: false
    property real backlightMax: 0

    readonly property var sinkAudio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
    readonly property real sinkVolume: sinkAudio ? sinkAudio.volume : 0
    readonly property bool sinkMuted: sinkAudio ? sinkAudio.muted : false

    function showOsd(newKind) {
        root.kind = newKind;
        root.shown = true;
        root.visible = true;
        hideTimer.restart();
    }

    function showVolume() {
        if (!root.booted)
            return;
        root.showOsd("volume");
    }

    function showBrightness() {
        if (Theme.brightness < 0)
            return;
        if (!root.hadBrightness) {
            root.hadBrightness = true;   // first read: sync silently, no popup
            return;
        }
        root.showOsd("brightness");
    }

    Timer {
        interval: 1800
        running: true
        onTriggered: root.booted = true
    }

    Timer {
        id: hideTimer
        interval: 1600
        onTriggered: {
            root.shown = false;
            closeTimer.restart();
        }
    }

    Timer {
        id: closeTimer
        interval: 260
        onTriggered: root.visible = false
    }

    // ---------------- volume changes (works for wpctl keybinds too) -------------
    Connections {
        target: root.sinkAudio
        function onVolumeChanged() { root.showVolume() }
        function onMutedChanged() { root.showVolume() }
    }

    // ---------------- brightness changes -----------------------------------------
    Connections {
        target: Theme
        function onBrightnessChanged() { root.showBrightness() }
    }

    // Poll the backlight so keybind-driven brightnessctl changes also pop the OSD
    Process {
        id: brightGet
        command: ["brightnessctl", "get"]
        stdout: SplitParser {
            onRead: data => {
                const v = Number(data.trim());
                if (v > 0 && root.backlightMax > 0)
                    Theme.brightness = Theme.clamp(v / root.backlightMax, 0, 1);
            }
        }
    }

    Process {
        id: brightMaxProc
        command: ["brightnessctl", "m"]
        stdout: SplitParser {
            onRead: data => {
                const m = Number(data.trim());
                if (m > 0)
                    root.backlightMax = m;
            }
        }
    }

    Component.onCompleted: brightMaxProc.running = true

    Timer {
        interval: 750
        running: true
        repeat: true
        onTriggered: brightGet.running = true
    }

    // ---------------- pill --------------------------------------------------------
    Item {
        anchors.fill: parent

        // soft crimson shadow
        Rectangle {
            x: 22
            y: 34
            width: 292
            height: 44
            radius: 22
            color: Theme.alpha(Theme.crimson, 0.18)
        }

        GlassSurface {
            id: pill
            x: 14
            width: 292
            height: 44
            y: root.shown ? 16 : 30
            glassRadius: Theme.osdRadius
            tintOpacity: Theme.glassOpacityOsd
            rimColor: Theme.pink
            rimOpacity: 0.55
            opacity: root.shown ? 1.0 : 0.0

            Behavior on y {
                SpringAnimation { spring: 3.4; damping: 0.30; mass: 0.7; epsilon: 0.25 }
            }
            Behavior on opacity {
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            Row {
                anchors.fill: parent
                anchors.margins: 12
                spacing: 10

                Text {
                    text: root.kind === "volume"
                          ? (root.sinkMuted ? "\uF026" : "\uF028")
                          : "\uF185"
                    color: root.kind === "volume"
                           ? (root.sinkMuted ? Theme.crimson : Theme.pink)
                           : Theme.blush
                    font.family: Theme.fontFamily
                    font.pixelSize: 13
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: root.kind === "volume" ? "Volume" : "Brightness"
                    color: Theme.porcelain
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }

                Item {
                    width: 108
                    height: 8
                    anchors.verticalCenter: parent.verticalCenter

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: Qt.rgba(1, 1, 1, 0.12)
                    }

                    Rectangle {
                        height: 8
                        radius: 4
                        width: {
                            if (root.kind === "volume")
                                return (root.sinkMuted ? 0 : Theme.clamp(root.sinkVolume, 0, 1)) * parent.width;
                            return Math.max(Theme.brightness, 0) * parent.width;
                        }
                        color: root.kind === "volume" && root.sinkMuted ? Theme.crimson : Theme.pink
                        Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    }
                }

                Text {
                    text: root.kind === "volume"
                          ? (root.sinkMuted ? "Muted" : Math.round(root.sinkVolume * 100) + "%")
                          : Math.round(Math.max(Theme.brightness, 0) * 100) + "%"
                    color: Theme.porcelain
                    font.family: Theme.fontFamily
                    font.pixelSize: 10
                    font.bold: true
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }
}
