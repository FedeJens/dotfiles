import QtQuick

// ---------------------------------------------------------------------------
// GlassSurface.qml - the Liquid Glass material itself.
//
// Layer stack (bottom to top):
//   1. Frosted dark base tint  - obsidian at ~65-75% opacity (Hyprland blur
//      melts the wallpaper behind it via the yuno:* layerrules).
//   2. Cursor-following radial hover glow - a Canvas radial gradient painted
//      at the current mouse position (subtle pastel-pink bloom).
//   3. Inner top-edge specular highlight - rgba(255,224,236,0.22) fading down.
//   4. Content (default property).
//   5. Inner sheen stroke (white @ 6%) for glass depth.
//   6. Crisp 1px outer rim (#E68FAC / #B82535 depending on context).
//
// Hover tracking is done with a MouseArea that accepts no buttons, so it
// never steals clicks from the content, while sibling HoverHandlers still
// provide hover styling for buttons placed inside the content layer.
// ---------------------------------------------------------------------------

Rectangle {
    id: root

    default property alias contentData: contentLayer.data

    property real glassRadius: Theme.pillRadius
    property color tint: Theme.obsidian
    property real tintOpacity: Theme.glassOpacity
    property color rimColor: Theme.pink
    property real rimOpacity: 0.55
    property bool specularEnabled: true
    property bool glowEnabled: true
    property real glowStrength: 0.13
    property bool hoverTint: false        // brighten the frosted base on hover
    property real hoverTintBoost: 0.10

    readonly property bool hovered: glowTracker.containsMouse
    readonly property real mouseX: glowTracker.mouseX
    readonly property real mouseY: glowTracker.mouseY

    radius: glassRadius
    color: Qt.rgba(tint.r, tint.g, tint.b,
                   hoverTint ? Math.min(tintOpacity + hoverTintBoost, 0.95) : tintOpacity)
    Behavior on color {
        ColorAnimation { duration: 160 }
    }

    // --- Layer 2: cursor-following radial glow ------------------------------
    Canvas {
        id: glow
        visible: root.glowEnabled
        anchors.fill: parent
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            if (!root.glowEnabled || !root.hovered)
                return;
            const r = Math.min(root.width, root.height) * 1.1;
            const cx = Theme.clamp(root.mouseX, 0, root.width);
            const cy = Theme.clamp(root.mouseY, 0, root.height);
            // Pastel pink #E68FAC = rgb(230, 143, 172)
            const grad = ctx.createRadialGradient(cx, cy, 0, cx, cy, r);
            grad.addColorStop(0.0, "rgba(230, 143, 172, " + root.glowStrength.toFixed(3) + ")");
            grad.addColorStop(0.55, "rgba(230, 143, 172, " + (root.glowStrength * 0.35).toFixed(3) + ")");
            grad.addColorStop(1.0, "rgba(230, 143, 172, 0)");
            ctx.fillStyle = grad;
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2);
            ctx.fill();
        }
    }

    // --- Layer 3: top-edge specular highlight --------------------------------
    Rectangle {
        visible: root.specularEnabled
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: parent.height * 0.5
        radius: Math.max(0, root.glassRadius - 1)
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.specular }
            GradientStop { position: 0.55; color: Theme.specularSoft }
            GradientStop { position: 1.0; color: Theme.specularOff }
        }
    }

    // --- Layer 4: content -----------------------------------------------------
    Item {
        id: contentLayer
        anchors.fill: parent
        anchors.margins: 1
    }

    // --- Layer 5: inner sheen stroke ------------------------------------------
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Math.max(0, root.glassRadius - 1)
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.06)
    }

    // --- Layer 6: crisp 1px outer rim ------------------------------------------
    Rectangle {
        anchors.fill: parent
        radius: root.glassRadius
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(root.rimColor.r, root.rimColor.g, root.rimColor.b, root.rimOpacity)
    }

    // Hover tracker: NoButton, sits above everything, never consumes clicks.
    MouseArea {
        id: glowTracker
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        hoverEnabled: true
        onPositionChanged: glow.requestPaint()
        onContainsChanged: glow.requestPaint()
    }
}
