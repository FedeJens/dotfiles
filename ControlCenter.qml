import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire

// ---------------------------------------------------------------------------
// ControlCenter.qml - frosted glass popover in macOS/iOS Control Center style.
//
// Opens from the right status pill. Contains:
//   - Wi-Fi and Bluetooth glass tiles with spring toggles (nmcli / bluetoothctl)
//   - Volume pill slider (drag + wheel; speaker icon toggles mute, PipeWire)
//   - Brightness pill slider (drag + wheel; brightnessctl)
//   - "Do Not Disturb" toggle - flips the shell notification server AND
//     syncs `dunstctl set-paused` for dunst parity
//   - Live CPU / RAM / GPU circular gauges (Canvas rings)
//   - Power actions: Lock (hyprlock), Sleep, Reboot, Power Off
// ---------------------------------------------------------------------------

PanelWindow {
    id: root
    screen: parentScreen

    // Assigned by Bar.qml (the screen the bar lives on)
    property var parentScreen

    anchors {
        top: true
        right: true
    }
    margins {
        top: Theme.popupTopMargin
        right: 12
    }
    implicitWidth: 388
    implicitHeight: 32 + card.height
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: false

    WlrLayershell.namespace: "yuno:cc"
    WlrLayershell.layer: WlrLayer.Overlay

    // ---------------- open / close choreography -------------------------------
    function open() {
        ccNetCheck.running = true;
        visible = true;
        card.opacity = 1.0;
        card.scale = 1.0;
    }

    function close() {
        card.opacity = 0.0;
        card.scale = 0.94;
        hideTimer.restart();
    }

    Timer {
        id: hideTimer
        interval: 240
        onTriggered: root.visible = false
    }

    onVisibleChanged: {
        if (!visible) {
            card.opacity = 0.0;
            card.scale = 0.94;
        }
    }

    // ---------------- state ----------------------------------------------------
    readonly property var sinkAudio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
    readonly property bool sinkMuted: sinkAudio ? sinkAudio.muted : false

    property real cpuPct: 0
    property real ramPct: 0
    property real gpuPct: 0
    property real prevCpuTotal: 0
    property real prevCpuIdle: 0
    property int brightPct: 50

    function setBrightness(v) {
        const nv = Theme.clamp(v, 0.01, 1);
        Theme.brightness = nv;
        root.brightPct = Math.max(1, Math.round(nv * 100));
        brightSet.running = true;
    }

    function parseStats(line) {
        const parts = line.split("|");
        if (parts.length < 3)
            return;

        const mem = parts[0].trim().split(" ");
        if (mem.length >= 2 && Number(mem[0]) > 0)
            root.ramPct = Theme.clamp((Number(mem[0]) - Number(mem[1])) / Number(mem[0]), 0, 1);

        const cpu = parts[1].trim().split(" ").map(Number);
        if (cpu.length >= 7) {
            let total = 0;
            for (let i = 0; i < 7; i++)
                total += cpu[i];
            const idle = cpu[3] + cpu[4];
            if (root.prevCpuTotal > 0 && total > root.prevCpuTotal) {
                const dTotal = total - root.prevCpuTotal;
                const dIdle = idle - root.prevCpuIdle;
                root.cpuPct = Theme.clamp(1 - dIdle / dTotal, 0, 1);
            }
            root.prevCpuTotal = total;
            root.prevCpuIdle = idle;
        }

        root.gpuPct = Theme.clamp(Number(parts[2]) / 100 || 0, 0, 1);
    }

    // ---------------- processes -------------------------------------------------
    Process {
        id: statsProc
        command: ["sh", "-c",
            "MT=$(awk '/^MemTotal:/{print $2}' /proc/meminfo); " +
            "MA=$(awk '/^MemAvailable:/{print $2}' /proc/meminfo); " +
            "CS=$(awk '/^cpu /{printf \"%.0f %.0f %.0f %.0f %.0f %.0f %.0f\", $2,$3,$4,$5,$6,$7,$8}' /proc/stat); " +
            "GV=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -n1); " +
            "[ -z \"$GV\" ] && GV=$(head -n1 /sys/class/drm/card*/device/gpu_busy_percent 2>/dev/null); " +
            "[ -z \"$GV\" ] && GV=0; " +
            "echo \"$MT $MA|$CS|$GV\""]
        stdout: SplitParser {
            onRead: data => root.parseStats(data)
        }
    }

    Timer {
        interval: 1000
        running: root.visible
        repeat: true
        onTriggered: statsProc.running = true
    }

    // Fresh network state whenever the popover opens
    Process {
        id: ccNetCheck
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
        id: netDelay
        interval: 1200
        onTriggered: ccNetCheck.running = true
    }

    Process {
        id: brightSet
        command: ["brightnessctl", "-q", "set", root.brightPct + "%"]
    }

    // ================= inline components ========================================

    component GlassToggle: Rectangle {
        id: tg
        property bool checked: false
        signal toggledByUser()

        width: 40
        height: 22
        radius: 11
        color: checked ? Theme.alpha(Theme.pink, 0.30) : Theme.alpha(Theme.obsidian, 0.55)
        border.width: 1
        border.color: checked ? Theme.alpha(Theme.pink, 0.85) : Theme.alpha(Theme.stroke, 0.9)
        Behavior on color { ColorAnimation { duration: 160 } }

        Rectangle {
            width: 16
            height: 16
            radius: 8
            x: tg.checked ? 22 : 3
            anchors.verticalCenter: parent.verticalCenter
            color: tg.checked ? Theme.pink : Theme.inkMuted

            Behavior on x {
                SpringAnimation { spring: 3.2; damping: 0.32; mass: 0.7; epsilon: 0.25 }
            }
        }

        MouseArea {
            id: tma
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: tg.toggledByUser()
        }

        scale: tma.pressed ? 0.94 : 1.0
        Behavior on scale { NumberAnimation { duration: 110 } }
    }

    component GlassSlider: Item {
        id: sl
        property real value: 0
        property real step: 0.05
        property string glyph: "\uF028"
        property string valueLabel: ""
        property color glyphColor: Theme.pink
        signal dragMoved(real v)
        signal wheelMoved(real delta)
        signal glyphClicked()

        width: 320
        height: 36

        readonly property real norm: Theme.clamp(value, 0, 1)

        Rectangle {
            anchors.fill: parent
            radius: 18
            color: Theme.alpha(Theme.obsidian, 0.50)
            border.width: 1
            border.color: Theme.alpha(Theme.stroke, 0.7)
        }

        Rectangle {
            x: 40
            y: 4
            width: sl.norm * (sl.width - 44)
            height: sl.height - 8
            radius: 14
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Theme.crimson }
                GradientStop { position: 1.0; color: Theme.pink }
            }
            Behavior on width { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
        }

        Rectangle {
            width: 20
            height: 20
            radius: 10
            y: (sl.height - 20) / 2
            x: 40 + sl.norm * (sl.width - 44) - 10
            color: Theme.porcelain
            border.width: 2
            border.color: Theme.pink
            Behavior on x { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
        }

        Text {
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            text: sl.glyph
            color: sl.glyphColor
            font.family: Theme.fontFamily
            font.pixelSize: 13
        }

        MouseArea {
            x: 6
            width: 32
            height: parent.height
            cursorShape: Qt.PointingHandCursor
            onClicked: sl.glyphClicked()
        }

        MouseArea {
            id: dragMa
            x: 40
            width: parent.width - 48
            height: parent.height
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onPressed: mouse => sl.seek(mouse.x)
            onPositionChanged: mouse => {
                if (pressed)
                    sl.seek(mouse.x);
            }
            onWheel: wheel => sl.wheelMoved(wheel.angleDelta.y > 0 ? sl.step : -sl.step)
        }

        function seek(x) {
            const norm = Theme.clamp(x / Math.max(dragMa.width - 4, 1), 0, 1);
            sl.dragMoved(norm);
        }

        Text {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: sl.valueLabel
            color: Theme.porcelain
            font.family: Theme.fontFamily
            font.pixelSize: 10
            font.bold: true
        }
    }

    component GaugeRing: Item {
        id: ring
        property real value: 0
        property string label: ""

        onValueChanged: cv.requestPaint()

        width: 64
        height: 78

        Canvas {
            id: cv
            width: 60
            height: 60
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            antialiasing: true
            Component.onCompleted: cv.requestPaint()

            onPaint: {
                const ctx = getContext("2d");
                ctx.reset();
                const cx = width / 2;
                const cy = height / 2;
                const r = width / 2 - 5;
                ctx.lineWidth = 6;
                ctx.lineCap = "round";
                ctx.strokeStyle = "rgba(255, 255, 255, 0.10)";
                ctx.beginPath();
                ctx.arc(cx, cy, r, 0, Math.PI * 2);
                ctx.stroke();
                if (ring.value > 0.002) {
                    ctx.strokeStyle = ring.value > 0.85 ? "#B82535" : "#E68FAC";
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, -Math.PI / 2, -Math.PI / 2 + ring.value * Math.PI * 2);
                    ctx.stroke();
                }
            }
        }

        Text {
            anchors.centerIn: cv
            text: Math.round(ring.value * 100) + "%"
            color: Theme.porcelain
            font.family: Theme.fontFamily
            font.pixelSize: 11
            font.bold: true
        }

        Text {
            anchors.top: cv.bottom
            anchors.topMargin: 2
            anchors.horizontalCenter: cv.horizontalCenter
            text: ring.label
            color: Theme.inkMuted
            font.family: Theme.fontFamily
            font.pixelSize: 9
        }
    }

    component PowerButton: Rectangle {
        id: pbtn
        property string glyph: ""
        property string label: ""
        signal activated()

        width: 75
        height: 58
        radius: 14
        color: pHover.hovered ? Theme.alpha(Theme.crimson, 0.45)
                              : Theme.alpha(Theme.surface, 0.55)
        Behavior on color { ColorAnimation { duration: 160 } }
        border.width: 1
        border.color: pHover.hovered ? Theme.alpha(Theme.crimson, 0.9)
                                     : Theme.alpha(Theme.pink, 0.35)

        Column {
            anchors.centerIn: parent
            spacing: 3

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: pbtn.glyph
                color: Theme.porcelain
                font.family: Theme.fontFamily
                font.pixelSize: 14
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: pbtn.label
                color: Theme.blush
                font.family: Theme.fontFamily
                font.pixelSize: 9
            }
        }

        MouseArea {
            id: pma
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: pbtn.activated()
        }

        HoverHandler {
            id: pHover
        }

        scale: pma.pressed ? 0.94 : 1.0
        Behavior on scale { NumberAnimation { duration: 110 } }
    }

    // ================= window content ===========================================

    Item {
        anchors.fill: parent

        // Click catcher: closes the popover when clicking outside the card.
        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        // Crimson glass shadows (echoes the yuno-rice.conf drop shadow)
        Rectangle {
            x: 20
            y: 26
            width: 356
            height: card.height
            radius: 28
            color: Theme.alpha(Theme.crimson, 0.14)
        }
        Rectangle {
            x: 24
            y: 22
            width: 356
            height: card.height
            radius: 26
            color: Theme.alpha(Theme.crimson, 0.16)
        }

        Item {
            id: card
            x: 16
            y: 16
            width: 356
            height: ccColumn.implicitHeight + 32
            opacity: 0.0
            scale: 0.94
            transformOrigin: Item.RightTop

            Behavior on opacity {
                NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
            }
            Behavior on scale {
                SpringAnimation { spring: 3.2; damping: 0.28; mass: 0.8; epsilon: 0.25 }
            }

            GlassSurface {
                anchors.fill: parent
                glassRadius: Theme.popupRadius
                tintOpacity: Theme.glassOpacityPopup
                rimColor: Theme.pink
                rimOpacity: 0.5
                glowStrength: 0.10

                // Swallow clicks on empty glass so the catcher outside
                // does not close the popover.
                MouseArea {
                    anchors.fill: parent
                }

                Column {
                    id: ccColumn
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    // ---- header ----
                    Row {
                        width: parent.width
                        spacing: 6

                        Text {
                            text: "\u2665"
                            color: Theme.crimson
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "Control Center"
                            color: Theme.porcelain
                            font.family: Theme.fontFamily
                            font.pixelSize: 13
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    // ---- wifi + bluetooth tiles ----
                    Row {
                        width: parent.width
                        spacing: 8

                        Rectangle {
                            width: (parent.width - 8) / 2
                            height: 58
                            radius: 14
                            color: Theme.alpha(Theme.surfaceDeep, 0.55)
                            border.width: 1
                            border.color: Theme.alpha(Theme.stroke, 0.6)

                            Column {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 3

                                Row {
                                    spacing: 6

                                    Text {
                                        text: "\uF1EB"
                                        color: Theme.wifiOn ? Theme.pink : Theme.inkMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: "Wi-Fi"
                                        color: Theme.porcelain
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                Text {
                                    width: (parent.parent.width - 20) - 48
                                    text: Theme.wifiOn ? (Theme.wifiSsid || "Enabled") : "Disabled"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                    elide: Text.ElideRight
                                    maximumLineCount: 1
                                }
                            }

                            GlassToggle {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                checked: Theme.wifiOn
                                onToggledByUser: {
                                    Quickshell.execDetached(["nmcli", "radio", "wifi",
                                        Theme.wifiOn ? "off" : "on"]);
                                    netDelay.restart();
                                }
                            }
                        }

                        Rectangle {
                            width: (parent.width - 8) / 2
                            height: 58
                            radius: 14
                            color: Theme.alpha(Theme.surfaceDeep, 0.55)
                            border.width: 1
                            border.color: Theme.alpha(Theme.stroke, 0.6)

                            Column {
                                anchors.left: parent.left
                                anchors.top: parent.top
                                anchors.margins: 10
                                spacing: 3

                                Row {
                                    spacing: 6

                                    Text {
                                        text: "\uF294"
                                        color: Theme.btOn ? Theme.pink : Theme.inkMuted
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    Text {
                                        text: "Bluetooth"
                                        color: Theme.porcelain
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 10
                                        font.bold: true
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }

                                Text {
                                    text: Theme.btOn ? "Powered" : "Off"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }

                            GlassToggle {
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 10
                                checked: Theme.btOn
                                onToggledByUser: {
                                    Quickshell.execDetached(["bluetoothctl", "power",
                                        Theme.btOn ? "off" : "on"]);
                                    netDelay.restart();
                                }
                            }
                        }
                    }

                    // ---- volume ----
                    GlassSlider {
                        width: parent.width
                        value: root.sinkAudio ? Theme.clamp(root.sinkAudio.volume, 0, 1) : 0
                        glyph: root.sinkMuted ? "\uF026" : "\uF028"
                        glyphColor: root.sinkMuted ? Theme.crimson : Theme.pink
                        valueLabel: root.sinkMuted ? "Muted"
                                   : Math.round((root.sinkAudio ? root.sinkAudio.volume : 0) * 100) + "%"
                        onDragMoved: v => {
                            if (root.sinkAudio)
                                root.sinkAudio.volume = v;
                        }
                        onWheelMoved: delta => {
                            if (root.sinkAudio)
                                root.sinkAudio.volume = Theme.clamp(root.sinkAudio.volume + delta, 0, 1.5);
                        }
                        onGlyphClicked: {
                            if (root.sinkAudio)
                                root.sinkAudio.muted = !root.sinkAudio.muted;
                        }
                    }

                    // ---- brightness ----
                    GlassSlider {
                        width: parent.width
                        value: Math.max(Theme.brightness, 0)
                        glyph: "\uF185"
                        glyphColor: Theme.blush
                        valueLabel: Math.round(Math.max(Theme.brightness, 0) * 100) + "%"
                        step: 0.02
                        onDragMoved: v => root.setBrightness(v)
                        onWheelMoved: delta => root.setBrightness(Math.max(Theme.brightness, 0.01) + delta)
                    }

                    // ---- do not disturb ----
                    Rectangle {
                        width: parent.width
                        height: 46
                        radius: 14
                        color: Theme.alpha(Theme.surfaceDeep, 0.55)
                        border.width: 1
                        border.color: Theme.alpha(Theme.stroke, 0.6)

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: 12
                            spacing: 10

                            Text {
                                text: "\uF1F6"   // bell-slash
                                color: Theme.doNotDisturb ? Theme.crimson : Theme.pink
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Column {
                                spacing: 2
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    text: "Do Not Disturb"
                                    color: Theme.porcelain
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: true
                                }

                                Text {
                                    text: Theme.doNotDisturb ? "Island banners paused" : "Island banners active"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }
                        }

                        GlassToggle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.rightMargin: 12
                            checked: Theme.doNotDisturb
                            onToggledByUser: {
                                Theme.doNotDisturb = !Theme.doNotDisturb;
                                // Keep dunst in sync as well (harmless when dunst is off)
                                Quickshell.execDetached(["dunstctl", "set-paused",
                                    Theme.doNotDisturb ? "true" : "false"]);
                            }
                        }
                    }

                    // ---- gauges ----
                    Item {
                        width: parent.width
                        height: 78

                        Row {
                            anchors.centerIn: parent
                            spacing: 14

                            GaugeRing {
                                value: root.cpuPct
                                label: "CPU"
                            }

                            GaugeRing {
                                value: root.ramPct
                                label: "RAM"
                            }

                            GaugeRing {
                                value: root.gpuPct
                                label: "GPU"
                            }
                        }
                    }

                    // ---- divider ----
                    Rectangle {
                        width: parent.width
                        height: 1
                        color: Theme.alpha(Theme.stroke, 0.6)
                    }

                    // ---- power actions ----
                    Row {
                        width: parent.width
                        spacing: 8

                        PowerButton {
                            glyph: "\uF023"   // lock
                            label: "Lock"
                            onActivated: {
                                root.close();
                                Quickshell.execDetached(["hyprlock"]);
                            }
                        }

                        PowerButton {
                            glyph: "\u23FE"   // sleep
                            label: "Sleep"
                            onActivated: {
                                root.close();
                                Quickshell.execDetached(["systemctl", "suspend"]);
                            }
                        }

                        PowerButton {
                            glyph: "\uF021"   // refresh
                            label: "Reboot"
                            onActivated: {
                                root.close();
                                Quickshell.execDetached(["systemctl", "reboot"]);
                            }
                        }

                        PowerButton {
                            glyph: "\u23FB"   // power
                            label: "Off"
                            onActivated: {
                                root.close();
                                Quickshell.execDetached(["systemctl", "poweroff"]);
                            }
                        }
                    }
                }
            }
        }
    }
}
