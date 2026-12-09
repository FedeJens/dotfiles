pragma Singleton

import QtQuick

// ---------------------------------------------------------------------------
// Theme.qml - Yuno Gasai design tokens + global state bus
//
// Every color, metric and animation value used by the Liquid Glass shell
// lives here. It also acts as the cross-window event bus (notifications,
// active window tracking, battery, network state, brightness) so the modular
// windows never need to reference each other directly.
// ---------------------------------------------------------------------------

QtObject {
    id: root

    // ------------------------- Core Yuno palette (preserved) ----------------
    readonly property color obsidian: "#120D14"     // deep base
    readonly property color pink: "#E68FAC"         // pastel pink accent
    readonly property color crimson: "#B82535"      // crimson accent

    // Secondary surfaces & accents carried over from the original rice
    readonly property color surface: "#241728"
    readonly property color surfaceDeep: "#1E1522"
    readonly property color surfaceHover: "#2B1D30"
    readonly property color stroke: "#4A2C3D"
    readonly property color crimsonHover: "#D63346"
    readonly property color blush: "#FFB3C6"
    readonly property color rosy: "#FF6B8B"
    readonly property color porcelain: "#FFF0F5"
    readonly property color inkMuted: "#9E7E8F"     // dimmed text on glass

    // ------------------------- Liquid Glass tokens --------------------------
    // Inner top-edge specular highlight: rgba(255, 224, 236, 0.22)
    readonly property color specular: Qt.rgba(1.0, 224 / 255, 236 / 255, 0.22)
    readonly property color specularSoft: Qt.rgba(1.0, 224 / 255, 236 / 255, 0.07)
    readonly property color specularOff: Qt.rgba(1.0, 224 / 255, 236 / 255, 0.0)

    readonly property real glassOpacity: 0.72       // frosted bar pills (65-75%)
    readonly property real glassOpacityPopup: 0.76  // popovers are a touch denser
    readonly property real glassOpacityOsd: 0.70
    readonly property real glassOpacityIsland: 0.74

    // ------------------------- Typography -----------------------------------
    readonly property string fontFamily: "JetBrainsMono Nerd Font"

    // ------------------------- Metrics --------------------------------------
    readonly property int barHeight: 52
    readonly property int barTopMargin: 6
    readonly property int barSideMargin: 10
    readonly property int pillRadius: 17
    readonly property int popupRadius: 22
    readonly property int osdRadius: 21
    readonly property int spacing: 8
    // Bar occupies (barTopMargin + barHeight); popovers hang below it.
    readonly property int popupTopMargin: barTopMargin + barHeight + 10

    // ------------------------- Global state (bus) ---------------------------
    property bool doNotDisturb: false

    property string activeWindowTitle: ""
    property string activeWindowClass: ""

    property string batteryText: "AC"

    // Network / bluetooth mirror (written by the poller, read everywhere)
    property bool wifiOn: false
    property string wifiSsid: ""
    property bool btOn: false

    // Brightness in 0..1 (-1 until the first successful read)
    property real brightness: -1

    // Fired by the notification server, consumed by every DynamicIsland
    signal notify(string appName, string summary, string body, string icon, int urgency)

    // ------------------------- Helpers --------------------------------------
    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a);
    }

    function clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function pad2(n) {
        return (n < 10 ? "0" : "") + n;
    }

    // English calendar names - kept in C locale to exactly match the
    // original `date +'%a %d %b'` output style of the rice.
    readonly property var dayNames: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    readonly property var dayNamesFull: ["Monday", "Tuesday", "Wednesday", "Thursday",
                                         "Friday", "Saturday", "Sunday"]
    readonly property var monthNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun",
                                       "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    readonly property var monthNamesFull: ["January", "February", "March", "April",
                                           "May", "June", "July", "August",
                                           "September", "October", "November", "December"]

    // "Mon 10 Dec" style short date (matches the old shell output)
    function shortDate(d) {
        if (!d)
            return "";
        return dayNames[(d.getDay() + 6) % 7] + " " + d.getDate() + " " + monthNames[d.getMonth()];
    }
}
