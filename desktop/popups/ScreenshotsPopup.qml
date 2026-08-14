import QtQuick
import "../fx"
import "../quick"

CardWindow {
    id: screenshotsPopup

    required property var root

    theme: root
    revealed: root.captureState.screenshotsVisible
    cardWidth: 566
    layerNamespace: "omarchy-screenshots"

    onDismiss: screenshotsPopup.root.captureState.screenshotsVisible = false
    onKeyPressed: event => {
        if (screenshotsBody.handleKey(event))
            event.accepted = true;
    }

    Column {
        width: parent.width
        spacing: 12
        transform: Translate {
            y: (1 - screenshotsPopup.contentReveal) * -screenshotsPopup.contentTravel
        }

        PopupHeader {
            root: screenshotsPopup.root
            title: "SCREENSHOTS"
            subtitle: screenshotsPopup.root.captureState.screenshotFiles.length === 0
                      ? "NO RECENT CAPTURES"
                      : "PAGE " + (screenshotsPopup.root.captureState.screenshotPage + 1)
                        + " / " + screenshotsPopup.root.captureState.screenshotPageCount
                        + "  ·  " + screenshotsPopup.root.captureState.screenshotFiles.length
                        + " TOTAL"
            rightContent: Row {
                spacing: 12

                CalendarChevron {
                    root: screenshotsPopup.root
                    text: "‹"
                    opacity: screenshotsPopup.root.captureState.screenshotPage > 0 ? 1.0 : 0.3
                    onTriggered: {
                        if (screenshotsPopup.root.captureState.screenshotPage > 0) {
                            screenshotsPopup.root.captureState.screenshotPage--;
                            screenshotsPopup.root.captureState.selectedScreenshot = 0;
                        }
                    }
                }

                CalendarChevron {
                    root: screenshotsPopup.root
                    text: screenshotsPopup.root.icoRefresh
                    restColor: screenshotsPopup.root.inkDeep
                    font.pixelSize: 24
                    onTriggered: screenshotsPopup.root.captureState.refreshScreenshots()
                }

                CalendarChevron {
                    root: screenshotsPopup.root
                    text: "›"
                    opacity: screenshotsPopup.root.captureState.screenshotPage
                             < screenshotsPopup.root.captureState.screenshotPageCount - 1 ? 1.0 : 0.3
                    onTriggered: {
                        if (screenshotsPopup.root.captureState.screenshotPage
                                < screenshotsPopup.root.captureState.screenshotPageCount - 1) {
                            screenshotsPopup.root.captureState.screenshotPage++;
                            screenshotsPopup.root.captureState.selectedScreenshot = 0;
                        }
                    }
                }
            }
        }

        ScreenshotsBody {
            id: screenshotsBody

            root: screenshotsPopup.root
            shell: screenshotsPopup.root
            active: screenshotsPopup.revealed
            onClose: screenshotsPopup.root.captureState.screenshotsVisible = false
        }
    }
}
