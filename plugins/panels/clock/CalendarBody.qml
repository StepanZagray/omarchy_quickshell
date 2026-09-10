import QtQuick
import qs.Commons
import qs.Ui

// Presentation source: omarchy_quickshell@0584eb5, CalendarPopup.qml.
// Adapted only at the Quattro panel/state boundary. The selected date and
// navigation controls intentionally live above the separate calendar grid.
Item {
    id: body

    required property var root
    required property var shell
    property int preferredDay: 0
    property bool keyboardNavigation: false
    readonly property bool todaySelected: body.shell && body.shell.calendarState.calendarMonthOffset === 0 && body.shell.calendarState.selectedDay === (new Date()).getDate()
    readonly property var weekdayLabels: {
        const labels = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];
        const start = body.shell ? body.shell.calendarState.weekStart : 1;
        const result = [];
        for (let i = 0; i < 7; i++) result.push(labels[(start + i) % 7])
        return result;
    }

    signal close()

    function selectRelative(delta) {
        if (!body.shell)
            return ;

        const state = body.shell.calendarState;
        const cells = state.calendarCells;
        let firstDay = 0;
        let lastDay = 0;
        for (let i = 0; i < cells.length; i++) {
            if (cells[i].day === 0)
                continue;

            if (firstDay === 0)
                firstDay = cells[i].day;

            lastDay = cells[i].day;
        }
        if (lastDay === 0)
            return ;

        const selected = state.selectedDay > 0 ? state.selectedDay : (state.calendarMonthOffset === 0 ? (new Date()).getDate() : firstDay);
        state.selectedDay = Math.max(firstDay, Math.min(lastDay, selected + delta));
        body.preferredDay = state.selectedDay;
    }

    function changeMonth(delta) {
        if (!body.shell)
            return ;

        const state = body.shell.calendarState;
        const wantedDay = body.preferredDay > 0 ? body.preferredDay : Math.max(1, state.selectedDay);
        state.calendarMonthOffset += delta;
        state.calendarTick++;
        let lastDay = 1;
        const cells = state.calendarCells;
        for (let i = 0; i < cells.length; i++) if (cells[i].day > lastDay) {
            lastDay = cells[i].day;
        }
        body.preferredDay = wantedDay;
        state.selectedDay = Math.min(wantedDay, lastDay);
    }

    function selectToday() {
        if (!body.shell)
            return ;

        const state = body.shell.calendarState;
        const today = (new Date()).getDate();
        state.calendarMonthOffset = 0;
        state.calendarTick++;
        state.selectedDay = today;
        body.preferredDay = today;
    }

    function kbdHandle(event) {
        if (!body.shell)
            return false;

        const key = event.key;
        if (key === Qt.Key_Left || key === Qt.Key_H) {
            body.keyboardNavigation = true;
            body.selectRelative(-1);
            return true;
        }
        if (key === Qt.Key_Right || key === Qt.Key_L) {
            body.keyboardNavigation = true;
            body.selectRelative(1);
            return true;
        }
        if (key === Qt.Key_Up || key === Qt.Key_K) {
            body.keyboardNavigation = true;
            body.selectRelative(-7);
            return true;
        }
        if (key === Qt.Key_Down || key === Qt.Key_J || key === Qt.Key_Tab) {
            body.keyboardNavigation = true;
            body.selectRelative(7);
            return true;
        }
        if (key === Qt.Key_PageUp) {
            body.keyboardNavigation = true;
            body.changeMonth(-1);
            return true;
        }
        if (key === Qt.Key_PageDown) {
            body.keyboardNavigation = true;
            body.changeMonth(1);
            return true;
        }
        if (key === Qt.Key_Home) {
            body.keyboardNavigation = true;
            body.selectToday();
            return true;
        }
        return false;
    }

    width: parent ? parent.width : 0
    implicitHeight: calendarColumn.implicitHeight

    Column {
        id: calendarColumn

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 2

        Item {
            id: selectedDateCard

            width: parent.width
            height: Style.space(54)

            Column {
                anchors.left: parent.left
                anchors.leftMargin: Style.spacing.xxl
                anchors.right: monthControls.left
                anchors.rightMargin: Style.spacing.sm
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacing.xxs

                Text {
                    width: parent.width
                    text: body.shell ? body.shell.calendarState.calendarMonthName + "  " + body.shell.calendarState.calendarYear : ""
                    color: body.root.ink
                    elide: Text.ElideRight
                    font.family: body.root.mono
                    font.pixelSize: Style.font.title
                    font.letterSpacing: Style.spaceReal(0.4)
                    font.weight: Font.DemiBold
                }

                Text {
                    width: parent.width
                    text: body.shell && body.shell.calendarState.selectedDay > 0 ? body.shell.calendarState.selectedDayDetail : "SELECT A DAY"
                    color: body.root.inkDeep
                    opacity: 0.56
                    elide: Text.ElideRight
                    font.family: body.root.mono
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: Style.spaceReal(0.7)
                    font.weight: Font.Medium
                }

            }

            Row {
                id: monthControls

                anchors.right: parent.right
                anchors.rightMargin: Style.spacing.lg
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.spacing.sm

                Button {
                    width: Style.space(32)
                    height: Style.space(32)
                    shell: body.root.visualShell
                    iconText: "‹"
                    foreground: body.root.ink
                    accent: body.root.seal
                    separator: body.root.sep
                    horizontalPadding: Style.spacing.lg
                    onClicked: {
                        body.keyboardNavigation = false;
                        body.changeMonth(-1);
                    }
                }

                Button {
                    width: Style.space(32)
                    height: Style.space(32)
                    shell: body.root.visualShell
                    iconText: "•"
                    selected: body.todaySelected
                    foreground: body.root.ink
                    accent: body.root.seal
                    separator: body.root.sep
                    horizontalPadding: Style.spacing.lg
                    onClicked: {
                        body.keyboardNavigation = false;
                        body.selectToday();
                    }
                }

                Button {
                    width: Style.space(32)
                    height: Style.space(32)
                    shell: body.root.visualShell
                    iconText: "›"
                    foreground: body.root.ink
                    accent: body.root.seal
                    separator: body.root.sep
                    horizontalPadding: Style.spacing.lg
                    onClicked: {
                        body.keyboardNavigation = false;
                        body.changeMonth(1);
                    }
                }

            }

        }

        Item {
            id: calendarGridCard

            width: parent.width
            height: calendarPlate.implicitHeight

            Column {
                id: calendarPlate

                anchors.fill: parent
                topPadding: 4
                bottomPadding: 6
                leftPadding: 4
                rightPadding: 4
                spacing: 4

                Row {
                    width: parent.width - parent.leftPadding - parent.rightPadding
                    topPadding: 8
                    bottomPadding: 2

                    Repeater {
                        model: body.weekdayLabels

                        delegate: Item {
                            required property string modelData
                            required property int index
                            readonly property int weekday: ((body.shell ? body.shell.calendarState.weekStart : 1) + index) % 7
                            readonly property bool weekend: weekday === 0 || weekday === 6

                            width: parent.width / 7
                            height: 10

                            Text {
                                anchors.centerIn: parent
                                text: modelData
                                color: parent.weekend ? body.root.seal : body.root.inkDeep
                                opacity: parent.weekend ? 0.9 : 0.68
                                font.family: body.root.mono
                                font.pixelSize: 11
                                font.letterSpacing: 1.6
                                font.weight: Font.Medium
                            }

                        }

                    }

                }

                Item {
                    width: parent.width - parent.leftPadding - parent.rightPadding
                    height: 1.5

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        height: 1.5
                        color: body.root.sep
                    }

                }

                Grid {
                    width: parent.width - parent.leftPadding - parent.rightPadding
                    columns: 7
                    rowSpacing: 0
                    columnSpacing: 0

                    Repeater {
                        model: body.shell ? body.shell.calendarState.calendarCells : []

                        delegate: Item {
                            id: dayCell

                            required property var modelData
                            required property int index
                            readonly property bool isWeekend: modelData.weekday === 0 || modelData.weekday === 6
                            readonly property bool isCurrentMonth: modelData.day !== 0
                            readonly property bool isSelected: isCurrentMonth && body.shell && body.shell.calendarState.selectedDay === modelData.day

                            width: (parent.width - parent.leftPadding - parent.rightPadding) / 7
                            height: 32

                            CalendarButton {
                                id: dayButton

                                anchors.centerIn: parent
                                width: 32
                                height: 32
                                visible: dayCell.isCurrentMonth
                                enabled: dayCell.isCurrentMonth
                                shell: body.root.visualShell
                                text: String(dayCell.modelData.day)
                                selected: dayCell.isSelected
                                hasCursor: dayCell.isSelected && body.keyboardNavigation
                                foreground: dayCell.isWeekend ? body.root.seal : body.root.ink
                                accent: body.root.seal
                                separator: body.root.sep
                                fontFamily: body.root.mono
                                fontSize: 13
                                letterSpacing: 0
                                horizontalPadding: 0
                                verticalPadding: 0
                                onHovered: function(isHovered) {
                                    if (isHovered)
                                        body.keyboardNavigation = false;

                                }
                                onClicked: {
                                    body.keyboardNavigation = false;
                                    body.shell.calendarState.selectedDay = dayCell.modelData.day;
                                    body.preferredDay = dayCell.modelData.day;
                                }
                            }

                        }

                    }

                }

            }

        }
    }

}
