import QtQuick
import "../fx"
import "../quick"

CardWindow {
    id: videosPopup

    required property var root

    theme: root
    revealed: root.captureState.videosVisible
    cardWidth: 566
    layerNamespace: "omarchy-videos"

    onDismiss: videosPopup.root.captureState.videosVisible = false
    onKeyPressed: event => {
        if (videosBody.handleKey(event))
            event.accepted = true;
    }

    Column {
        width: parent.width
        spacing: 12
        transform: Translate {
            y: (1 - videosPopup.contentReveal) * -videosPopup.contentTravel
        }

        PopupHeader {
            root: videosPopup.root
            title: "VIDEOS"
            subtitle: videosPopup.root.captureState.videoFiles.length === 0
                      ? "NO RECENT VIDEOS"
                      : "PAGE " + (videosPopup.root.captureState.videoPage + 1)
                        + " / " + videosPopup.root.captureState.videoPageCount
                        + "  ·  " + videosPopup.root.captureState.videoFiles.length + " TOTAL"
            rightContent: Row {
                spacing: 12

                CalendarChevron {
                    root: videosPopup.root
                    text: "‹"
                    opacity: videosPopup.root.captureState.videoPage > 0 ? 1.0 : 0.3
                    onTriggered: {
                        if (videosPopup.root.captureState.videoPage > 0) {
                            videosPopup.root.captureState.videoPage--;
                            videosPopup.root.captureState.selectedVideo = 0;
                        }
                    }
                }

                CalendarChevron {
                    root: videosPopup.root
                    text: videosPopup.root.icoRefresh
                    restColor: videosPopup.root.inkDeep
                    font.pixelSize: 24
                    onTriggered: videosPopup.root.captureState.refreshVideos()
                }

                CalendarChevron {
                    root: videosPopup.root
                    text: "›"
                    opacity: videosPopup.root.captureState.videoPage
                             < videosPopup.root.captureState.videoPageCount - 1 ? 1.0 : 0.3
                    onTriggered: {
                        if (videosPopup.root.captureState.videoPage
                                < videosPopup.root.captureState.videoPageCount - 1) {
                            videosPopup.root.captureState.videoPage++;
                            videosPopup.root.captureState.selectedVideo = 0;
                        }
                    }
                }
            }
        }

        VideosBody {
            id: videosBody

            root: videosPopup.root
            shell: videosPopup.root
            active: videosPopup.revealed
            onClose: videosPopup.root.captureState.videosVisible = false
        }
    }
}
