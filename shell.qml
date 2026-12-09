import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Notifications

// ---------------------------------------------------------------------------
// shell.qml - entry point of the Yuno Gasai Liquid Glass shell.
//
// Owns the system-wide services and spawns one full Liquid Glass bar
// (Bar.qml: workspaces + DynamicIsland + tray + popovers + OSD) per screen.
//
// Replaces dunst toasts with native Yuno glass notifications: the built-in
// NotificationServer receives org.freedesktop.Notifications and forwards
// every notification to the DynamicIsland through the Theme.notify() bus.
// "Do Not Disturb" (Control Center toggle) makes the server expire incoming
// notifications silently and also syncs `dunstctl set-paused`.
// ---------------------------------------------------------------------------

ShellRoot {
    id: root

    // ---------------- native notification server -------------------------------
    NotificationServer {
        id: notificationServer
        keepOnReload: false
        bodySupported: true

        onNotification: notification => {
            if (Theme.doNotDisturb) {
                notification.expire();
                return;
            }

            const u = notification.urgency;
            const level = u === NotificationUrgency.Critical ? 2
                        : (u === NotificationUrgency.Low ? 0 : 1);

            Theme.notify(notification.appName || "Notification",
                         notification.summary || "",
                         notification.body || "",
                         notification.appIcon || "",
                         level);

            // We display it ourselves in the island, so expire it server-side.
            notification.expire();
        }
    }

    // ---------------- active window tracking (Hyprland event socket) ------------
    Connections {
        target: Hyprland

        function onRawEvent(event) {
            // "activewindow>>CLASS,TITLE" - fires on focus and title changes;
            // empty data (",") means no focused window.
            if (event.name === "activewindow") {
                const idx = event.data.indexOf(",");
                Theme.activeWindowClass = idx < 0 ? event.data : event.data.slice(0, idx);
                Theme.activeWindowTitle = idx < 0 ? "" : event.data.slice(idx + 1);
            }
        }
    }

    // Initial active window, before the first event arrives
    Process {
        id: activeWindowInit
        command: ["sh", "-c", "hyprctl -j activewindow 2>/dev/null || echo '{}'"]
        stdout: SplitParser {
            onRead: data => {
                try {
                    const win = JSON.parse(data);
                    if (win && win.class) {
                        Theme.activeWindowClass = win.class;
                        Theme.activeWindowTitle = win.title || "";
                    }
                } catch (e) {
                    // hyprctl printed nothing parseable - leave defaults
                }
            }
        }
    }

    // ---------------- battery (same sysfs approach as the original shell) -------
    Process {
        id: batteryProc
        command: ["sh", "-c",
            "BAT=$(cat /sys/class/power_supply/BAT*/capacity 2>/dev/null | head -n1); " +
            "if [ -z \"$BAT\" ]; then BAT=\"AC\"; else BAT=\"${BAT}%\"; fi; " +
            "echo \"$BAT\""]
        stdout: SplitParser {
            onRead: data => {
                Theme.batteryText = data.trim() || "AC";
            }
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: batteryProc.running = true
    }

    Component.onCompleted: {
        activeWindowInit.running = true;
        batteryProc.running = true;
    }

    // ---------------- one Liquid Glass bar per screen ----------------------------
    Variants {
        model: Quickshell.screens

        Bar {
            property var modelData
            screen: modelData
        }
    }
}
