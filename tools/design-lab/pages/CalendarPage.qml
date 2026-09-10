// Calendar panel regression page rendered with the production CalendarBody.
import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

Item {
    id: page

    readonly property string pageTitle: "calendar panel"
    property string capturePreset: ""

    implicitWidth: 1040
    implicitHeight: 720

    Column {
        anchors.fill: parent
        anchors.margins: Style.space(28)
        spacing: Style.space(22)

        Column {
            width: parent.width
            spacing: Style.spacing.xs

            Text {
                text: "CALENDAR"
                color: Color.foreground
                opacity: 0.82
                font.family: Style.font.family
                font.pixelSize: Style.font.title
                font.bold: true
                font.letterSpacing: Style.spaceReal(2)
            }

            Text {
                text: "MONTH GRID  ·  KEYBOARD NAVIGATION  ·  MONTH CONTROLS"
                color: Color.foreground
                opacity: 0.4
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: Style.spaceReal(1.2)
            }

        }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter

            Column {
                spacing: Style.spacing.lg

                Text {
                    text: "MONTH GRID PREVIEW"
                    color: Color.foreground
                    opacity: 0.5
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: Style.spaceReal(1.2)
                }

                CalendarPreview {
                    caption: "default"
                }

            }

        }

    }

    component CalendarPreview: BorderSurface {
        id: preview

        required property string caption

        width: Style.space(336)
        height: calendarLoader.item ? calendarLoader.item.implicitHeight + Style.space(32) : Style.space(420)
        radius: Style.frameCornerRadius
        color: Color.panels.background
        borderSpec: Border.flat(Color.panels.border, Style.spacing.hairline)

        QtObject {
            id: previewState

            property int calendarMonthOffset: 0
            property int calendarTick: 0
            property int selectedDay: 30
            property int weekStart: 1
            readonly property string calendarMonthName: "AUGUST"
            readonly property string calendarYear: "2026"
            readonly property string selectedDayDetail: "30 AUG 2026"
            readonly property var calendarCells: {
                var cells = [];
                var firstWeekday = 6;
                var startDay = (firstWeekday - weekStart + 7) % 7;
                for (var index = 0; index < 42; index++) {
                    var day = index - startDay + 1;
                    cells.push({
                        "day": day >= 1 && day <= 31 ? day : 0,
                        "today": day === 30,
                        "weekday": (weekStart + index) % 7
                    });
                }
                return cells;
            }
        }

        QtObject {
            id: mockRoot

            readonly property color paper: Color.panels.background
            readonly property color ink: Color.panels.text
            readonly property color inkDeep: Color.inkDeep
            readonly property color seal: Color.accent2
            readonly property color sep: Util.alpha(Color.panels.text, 0.18)
            readonly property string mono: Style.font.family
            readonly property var visualShell: null
        }

        QtObject {
            id: mockShell

            readonly property var calendarState: previewState
        }

        Loader {
            id: calendarLoader

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Style.space(16)
            Component.onCompleted: setSource(Util.fileUrl(Quickshell.shellDir + "/../../plugins/panels/clock/CalendarBody.qml"), {
                "root": mockRoot,
                "shell": mockShell,
                "keyboardNavigation": false
            })

        }

    }

}
