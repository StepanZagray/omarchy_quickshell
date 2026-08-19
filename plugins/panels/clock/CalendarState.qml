import QtQuick

QtObject {
    id: root

    property int calendarMonthOffset: 0
    property int calendarTick: 0
    property int selectedDay: 0
    property int weekStart: 1
    readonly property var calendarCells: {
        root.calendarTick;
        var now = new Date();
        var first = new Date(now.getFullYear(), now.getMonth() + root.calendarMonthOffset, 1);
        var year = first.getFullYear();
        var month = first.getMonth();
        var lastDay = new Date(year, month + 1, 0).getDate();
        var startDay = (first.getDay() - root.weekStart + 7) % 7;
        var today = new Date();
        var isCurrentMonth = year === today.getFullYear() && month === today.getMonth();
        var cells = [];
        for (var i = 0; i < startDay; i++) cells.push({
            "day": 0,
            "today": false,
            "weekday": (root.weekStart + i) % 7
        })
        for (var day = 1; day <= lastDay; day++) {
            cells.push({
                "day": day,
                "today": isCurrentMonth && day === today.getDate(),
                "weekday": new Date(year, month, day).getDay()
            });
        }
        while (cells.length < 42)cells.push({
            "day": 0,
            "today": false,
            "weekday": (root.weekStart + cells.length) % 7
        })
        return cells;
    }
    readonly property string calendarMonthName: {
        var months = ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST", "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"];
        var now = new Date();
        return months[(now.getMonth() + root.calendarMonthOffset + 12000) % 12];
    }
    readonly property string calendarYear: {
        var now = new Date();
        return String(new Date(now.getFullYear(), now.getMonth() + root.calendarMonthOffset, 1).getFullYear());
    }
    readonly property string selectedDayDetail: {
        if (root.selectedDay <= 0)
            return "";

        var months = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"];
        var now = new Date();
        var selected = new Date(now.getFullYear(), now.getMonth() + root.calendarMonthOffset, root.selectedDay);
        return root.selectedDay + " " + months[selected.getMonth()] + " " + selected.getFullYear();
    }

    function reset() {
        calendarMonthOffset = 0;
        calendarTick++;
        selectedDay = (new Date()).getDate();
    }

}
