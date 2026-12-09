import QtQuick
import Quickshell
import Quickshell.Wayland

// ---------------------------------------------------------------------------
// CalendarPopup.qml - frosted glass monthly calendar & agenda popover.
//
// Opens from the clock pill (right side, right under the bar). Features:
//   - Month navigation with springy arrows
//   - Monday-first weekday header
//   - Yuno pink highlight on today's date, pink ring on the selected date
//   - Agenda line showing the full selected date + relative label
// ---------------------------------------------------------------------------

PanelWindow {
    id: root
    screen: parentScreen

    // Assigned by Bar.qml; positions the card roughly under the clock pill.
    property var parentScreen
    property real rightOffset: 240

    anchors {
        top: true
        right: true
    }
    margins {
        top: Theme.popupTopMargin
        right: root.rightOffset
    }
    implicitWidth: 352
    implicitHeight: 32 + card.height
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: false

    WlrLayershell.namespace: "yuno:calendar"
    WlrLayershell.layer: WlrLayer.Overlay

    // ---------------- open / close choreography -------------------------------
    function open() {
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

    // ---------------- calendar state --------------------------------------------
    property var viewDate: new Date()
    property var selectedDate: new Date()

    function cellDate(i) {
        const first = new Date(viewDate.getFullYear(), viewDate.getMonth(), 1);
        const offset = (first.getDay() + 6) % 7;   // Monday-first grid
        return new Date(viewDate.getFullYear(), viewDate.getMonth(), 1 - offset + i);
    }

    function isSameDay(a, b) {
        return a && b
                && a.getFullYear() === b.getFullYear()
                && a.getMonth() === b.getMonth()
                && a.getDate() === b.getDate();
    }

    function relativeLabel(d) {
        const today = new Date();
        const t0 = new Date(today.getFullYear(), today.getMonth(), today.getDate());
        const d0 = new Date(d.getFullYear(), d.getMonth(), d.getDate());
        const diff = Math.round((d0 - t0) / 86400000);
        if (diff === 0)
            return "Today";
        if (diff === 1)
            return "Tomorrow";
        if (diff === -1)
            return "Yesterday";
        return Theme.dayNames[(d.getDay() + 6) % 7];
    }

    function prevMonth() {
        viewDate = new Date(viewDate.getFullYear(), viewDate.getMonth() - 1, 1);
    }

    function nextMonth() {
        viewDate = new Date(viewDate.getFullYear(), viewDate.getMonth() + 1, 1);
    }

    function goToday() {
        viewDate = new Date();
        selectedDate = new Date();
    }

    // ================= window content ===========================================

    Item {
        anchors.fill: parent

        MouseArea {
            anchors.fill: parent
            onClicked: root.close()
        }

        Rectangle {
            x: 20
            y: 26
            width: 320
            height: card.height
            radius: 28
            color: Theme.alpha(Theme.crimson, 0.14)
        }
        Rectangle {
            x: 24
            y: 22
            width: 320
            height: card.height
            radius: 26
            color: Theme.alpha(Theme.crimson, 0.16)
        }

        Item {
            id: card
            x: 16
            y: 16
            width: 320
            height: calColumn.implicitHeight + 32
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

                MouseArea {
                    anchors.fill: parent
                }

                Column {
                    id: calColumn
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 8

                    // ---- header: nav + month title + today ----
                    Item {
                        width: parent.width
                        height: 26

                        Rectangle {
                            id: navPrev
                            width: 26
                            height: 26
                            radius: 8
                            anchors.left: parent.left
                            color: navPrevHover.hovered ? Theme.alpha(Theme.crimson, 0.5)
                                                        : Theme.alpha(Theme.surface, 0.6)
                            border.width: 1
                            border.color: Theme.alpha(Theme.pink, 0.35)

                            Text {
                                anchors.centerIn: parent
                                text: "\u2039"
                                color: Theme.porcelain
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                            }

                            MouseArea {
                                id: navPrevMa
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.prevMonth()
                            }

                            HoverHandler {
                                id: navPrevHover
                            }

                            scale: navPrevMa.pressed ? 0.9 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110 } }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: Theme.monthNamesFull[root.viewDate.getMonth()] + " " + root.viewDate.getFullYear()
                            color: Theme.porcelain
                            font.family: Theme.fontFamily
                            font.pixelSize: 12
                            font.bold: true
                        }

                        Rectangle {
                            id: navNext
                            width: 26
                            height: 26
                            radius: 8
                            anchors.right: parent.right
                            color: navNextHover.hovered ? Theme.alpha(Theme.crimson, 0.5)
                                                        : Theme.alpha(Theme.surface, 0.6)
                            border.width: 1
                            border.color: Theme.alpha(Theme.pink, 0.35)

                            Text {
                                anchors.centerIn: parent
                                text: "\u203A"
                                color: Theme.porcelain
                                font.family: Theme.fontFamily
                                font.pixelSize: 14
                                font.bold: true
                            }

                            MouseArea {
                                id: navNextMa
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.nextMonth()
                            }

                            HoverHandler {
                                id: navNextHover
                            }

                            scale: navNextMa.pressed ? 0.9 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110 } }
                        }

                        Rectangle {
                            width: 62
                            height: 26
                            radius: 8
                            anchors.right: parent.right
                            anchors.rightMargin: 34
                            color: todayHover.hovered ? Theme.alpha(Theme.crimson, 0.5)
                                                      : Theme.alpha(Theme.surface, 0.6)
                            border.width: 1
                            border.color: Theme.alpha(Theme.pink, 0.35)

                            Text {
                                anchors.centerIn: parent
                                text: "Today"
                                color: Theme.pink
                                font.family: Theme.fontFamily
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                id: todayMa
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.goToday()
                            }

                            HoverHandler {
                                id: todayHover
                            }

                            scale: todayMa.pressed ? 0.9 : 1.0
                            Behavior on scale { NumberAnimation { duration: 110 } }
                        }
                    }

                    // ---- weekday header (Monday first) ----
                    Row {
                        width: parent.width
                        spacing: 0

                        Repeater {
                            model: Theme.dayNames

                            Text {
                                width: 41
                                text: modelData
                                color: Theme.pink
                                opacity: 0.75
                                font.family: Theme.fontFamily
                                font.pixelSize: 9
                                font.bold: true
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }

                    // ---- month grid ----
                    Grid {
                        width: parent.width
                        columns: 7
                        cellWidth: 41
                        cellHeight: 30

                        Repeater {
                            model: 42

                            Item {
                                width: 41
                                height: 30

                                readonly property var d: root.cellDate(index)
                                readonly property bool inMonth: d.getMonth() === root.viewDate.getMonth()
                                readonly property bool isToday: root.isSameDay(d, new Date())
                                readonly property bool isSel: root.isSameDay(d, root.selectedDate)

                                Rectangle {
                                    visible: parent.isToday || parent.isSel
                                    anchors.centerIn: parent
                                    width: 28
                                    height: 26
                                    radius: 13
                                    color: parent.isToday ? Theme.pink : "transparent"
                                    border.width: 1
                                    border.color: parent.isToday ? Theme.alpha(Theme.crimson, 0.8)
                                                                 : Theme.alpha(Theme.pink, 0.9)
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: parent.d.getDate()
                                    color: parent.isToday ? Theme.obsidian
                                           : (parent.isSel ? Theme.pink
                                              : (parent.inMonth ? Theme.porcelain
                                                 : Theme.alpha(Theme.inkMuted, 0.45)))
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 10
                                    font.bold: parent.isToday || parent.isSel
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.selectedDate = parent.d
                                }
                            }
                        }
                    }

                    // ---- agenda line ----
                    Rectangle {
                        width: parent.width
                        height: 54
                        radius: 14
                        color: Theme.alpha(Theme.surfaceDeep, 0.5)
                        border.width: 1
                        border.color: Theme.alpha(Theme.stroke, 0.6)

                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: 12
                            spacing: 10

                            Text {
                                text: "\u2665"
                                color: Theme.crimson
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Column {
                                spacing: 2
                                anchors.verticalCenter: parent.verticalCenter

                                Text {
                                    text: Theme.dayNamesFull[(root.selectedDate.getDay() + 6) % 7]
                                          + ", " + root.selectedDate.getDate() + " "
                                          + Theme.monthNamesFull[root.selectedDate.getMonth()]
                                          + " " + root.selectedDate.getFullYear()
                                    color: Theme.porcelain
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                }

                                Text {
                                    text: root.relativeLabel(root.selectedDate)
                                          + " \u00B7 click a day to select it"
                                    color: Theme.inkMuted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 9
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
