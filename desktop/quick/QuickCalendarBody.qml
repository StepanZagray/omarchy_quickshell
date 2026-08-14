import QtQuick
import "../fx"
import "../popups"

// Calendar detail — month grid + day detail. Keyboard: arrow keys move
// the selected day across the grid (±1 within a row, ±7 between rows),
// Page Up/Down jumps a month, Enter does nothing (selection is the
// gesture itself).
Item {
    id: body
    required property var root
    required property var shell
    width: parent ? parent.width : 0

    signal close()

    implicitHeight: col.implicitHeight + 8
    property int preferredDay: 0

    function selectRelative(delta) {
        if (!body.shell) return;
        const state = body.shell.calendarState;
        const cells = state.calendarCells;
        let firstDay = 0;
        let lastDay = 0;
        for (let i = 0; i < cells.length; i++) {
            if (cells[i].day === 0) continue;
            if (firstDay === 0) firstDay = cells[i].day;
            lastDay = cells[i].day;
        }
        if (lastDay === 0) return;
        const selected = state.selectedDay > 0
            ? state.selectedDay
            : (state.calendarMonthOffset === 0 ? (new Date()).getDate() : firstDay);
        state.selectedDay = Math.max(firstDay, Math.min(lastDay, selected + delta));
        body.preferredDay = state.selectedDay;
    }

    function changeMonth(delta) {
        if (!body.shell) return;
        const state = body.shell.calendarState;
        const wantedDay = body.preferredDay > 0 ? body.preferredDay : Math.max(1, state.selectedDay);
        state.calendarMonthOffset += delta;
        state.calendarTick++;
        let lastDay = 1;
        const cells = state.calendarCells;
        for (let i = 0; i < cells.length; i++)
            if (cells[i].day > lastDay) lastDay = cells[i].day;
        body.preferredDay = wantedDay;
        state.selectedDay = Math.min(wantedDay, lastDay);
    }

    function selectToday() {
        if (!body.shell) return;
        const state = body.shell.calendarState;
        const today = (new Date()).getDate();
        state.calendarMonthOffset = 0;
        state.calendarTick++;
        state.selectedDay = today;
        body.preferredDay = today;
    }

    // selectedDay (1..31) lives on nav; kbdHandle moves it.
    function kbdHandle(event) {
        if (!body.shell) return false;
        const r = body.shell;
        const k = event.key;
        if (k === Qt.Key_Left || k === Qt.Key_H) {
            body.selectRelative(-1);
            return true;
        }
        if (k === Qt.Key_Right || k === Qt.Key_L) {
            body.selectRelative(1);
            return true;
        }
        if (k === Qt.Key_Up || k === Qt.Key_K) {
            body.selectRelative(-7);
            return true;
        }
        if (k === Qt.Key_Down || k === Qt.Key_J || k === Qt.Key_Tab) {
            body.selectRelative(7);
            return true;
        }
        if (k === Qt.Key_PageUp) {
            body.changeMonth(-1);
            return true;
        }
        if (k === Qt.Key_PageDown) {
            body.changeMonth(1);
            return true;
        }
        if (k === Qt.Key_Home) {
            body.selectToday();
            return true;
        }
        return false;
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 6
        spacing: 10

        Item {
            width: parent.width
            height: 24
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: (body.shell ? body.shell.calendarState.calendarMonthName : "")
                      + "  ·  " + (body.shell ? body.shell.calendarState.calendarYear : "")
                color: body.root.ink
                font.family: body.root.mono
                font.pixelSize: 12
                font.letterSpacing: 2
                font.weight: Font.Medium
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 14
                CalendarChevron {
                    root: body.root
                    text: "‹"
                    onTriggered: {
                        if (!body.shell) return;
                        body.changeMonth(-1);
                    }
                }
                CalendarChevron {
                    root: body.root
                    text: "•"
                    restColor: body.root.inkDeep
                    font.pixelSize: 19
                    onTriggered: {
                        if (!body.shell) return;
                        body.selectToday();
                    }
                }
                CalendarChevron {
                    root: body.root
                    text: "›"
                    onTriggered: {
                        if (!body.shell) return;
                        body.changeMonth(1);
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: body.root.sep }

        Row {
            width: parent.width
            Repeater {
                model: ["MO","TU","WE","TH","FR","SA","SU"]
                delegate: Item {
                    required property string modelData
                    required property int index
                    width: parent.width / 7
                    height: 20
                    Text {
                        anchors.centerIn: parent
                        text: modelData
                        color: index >= 5 ? body.root.seal : body.root.inkDeep
                        opacity: index >= 5 ? 0.85 : 0.7
                        font.family: body.root.mono
                        font.pixelSize: 11
                        font.letterSpacing: 2
                    }
                }
            }
        }

        Grid {
            columns: 7
            rowSpacing: 2
            columnSpacing: 0
            width: parent.width
            Repeater {
                model: body.shell ? body.shell.calendarState.calendarCells : []
                delegate: Item {
                    id: dayCell
                    required property var modelData
                    required property int index
                    width: parent.width / 7
                    height: 30

                    readonly property int  dayOfWeek: index % 7
                    readonly property bool isWeekend: dayOfWeek >= 5
                    readonly property bool isCurrentMonth: modelData.day !== 0
                    readonly property bool isToday: modelData.today
                    readonly property bool isSelected: isCurrentMonth
                                                       && body.shell
                                                       && body.shell.calendarState.selectedDay === modelData.day

                    readonly property color textColor: {
                        if (isToday) return body.root.seal.hsvValue < 0.5 ? body.root.ink : body.root.paper;
                        if (!isCurrentMonth) return body.root.inkDeep;
                        return isWeekend ? body.root.seal : body.root.ink;
                    }

                    SquircleRect {
                        anchors.centerIn: parent
                        width: 26; height: 26
                        root: body.root
                        color: body.root.seal
                        visible: dayCell.isToday
                    }
                    SquircleRect {
                        anchors.centerIn: parent
                        width: 26; height: 26
                        root: body.root
                        color: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.08)
                        visible: dayMouse.containsMouse && !dayCell.isToday && dayCell.isCurrentMonth
                    }
                    SquircleRect {
                        anchors.centerIn: parent
                        width: 26; height: 26
                        root: body.root
                        color: "transparent"
                        borderColor: body.root.seal
                        borderWidth: 1
                        visible: dayCell.isSelected && !dayCell.isToday
                    }
                    Text {
                        anchors.centerIn: parent
                        text: dayCell.modelData.day === 0 ? "" : dayCell.modelData.day
                        color: dayCell.textColor
                        opacity: dayCell.isCurrentMonth ? 1.0 : 0.35
                        font.family: body.root.mono
                        font.pixelSize: 13
                        font.weight: dayCell.isToday ? Font.Medium : Font.Light
                    }
                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        hoverEnabled: dayCell.isCurrentMonth
                        enabled: dayCell.isCurrentMonth
                        cursorShape: dayCell.isCurrentMonth ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (body.shell) body.shell.calendarState.selectedDay = dayCell.modelData.day
                    }
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 1
            color: body.root.sep
            visible: body.shell && body.shell.calendarState.selectedDay > 0
        }
        Text {
            width: parent.width
            visible: body.shell && body.shell.calendarState.selectedDay > 0
            text: body.shell ? body.shell.calendarState.selectedDayDetail : ""
            color: body.root.ink
            font.family: body.root.mono
            font.pixelSize: 11
            font.letterSpacing: 2
        }
    }
}
