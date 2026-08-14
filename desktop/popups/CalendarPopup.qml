import QtQuick
import "../quick"

CardWindow {
    id: calendarPopup
    required property var root
    property string shellScreenName: ""
    readonly property string wantedScreen: root.chromeState.popupAnchorScreen || root.chromeState.focusedScreenName()
    readonly property bool targetScreen: wantedScreen.length === 0
                                                 || shellScreenName.length === 0
                                                 || wantedScreen === shellScreenName

    theme: root
    revealed: root.calendarState.calendarVisible && targetScreen
    frameScreenName: shellScreenName
    cardWidth: 300
    contentOpenDelayFactor: 0
    contentOpenDurationFactor: 1
    contentCloseDurationFactor: 0.6
    bodyPaddingTop: 8
    bodyPaddingBottom: 16
    bodyPaddingLeft: 8
    bodyPaddingRight: 8
    layerNamespace: "omarchy-calendar"
    frameAttached: true

    onDismiss: root.calendarState.calendarVisible = false
    onRevealedChanged: {
        if (revealed)
            calendarBody.preferredDay = root.calendarState.selectedDay > 0
                ? root.calendarState.selectedDay
                : (new Date()).getDate();
    }
    onKeyPressed: function(event) {
        if (event.key === Qt.Key_Q) {
            calendarPopup.dismiss();
            event.accepted = true;
            return;
        }
        event.accepted = calendarBody.kbdHandle(event);
    }

    QuickCalendarBody {
        id: calendarBody
        root: calendarPopup.root
        shell: calendarPopup.root
    }
}
