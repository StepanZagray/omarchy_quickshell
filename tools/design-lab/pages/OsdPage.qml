// Design lab page: the shell's two OSD placements.
//
// Volume and brightness meters use the frame corner. All text messages and
// other requests use the bottom-centre notice. The routing preset drives the
// production Osd with simultaneous volume and shutdown requests.
//
// NOTE both cards are frame-attached in the real shell, and the frame paints
// their outline and shadow (Chrome/FrameBorder's "bottomRight" and "bottom"
// pocket kinds). The lab has no desktop frame, so every card here draws its
// own border and shadow — the free-standing fallback it uses when the frame is
// gone, e.g. under a fullscreen window. For the in-frame article, render the
// frame fixture: tests/osd-remorph-visual-test.sh with
// OSD_REMORPH_TEST_ARTIFACT_DIR set writes both.png.
//
//   DESIGN_LAB_PAGE=osd bin/omarchy-design-lab
//   tools/design-lab/render-headless.sh -p osd -W 1500 -H 980 -o /tmp/osd.png
import QtQuick
import qs.Commons
import qs.Ui
import "../plugins/osd" as Osd

Item {
    id: page

    readonly property string pageTitle: "osd placements"
    property string capturePreset: ""
    // Drives the live corner meter so a still capture shows a real ratio.
    property real level: 0.62
    // A panel never fades itself out (see tests/no-panel-fade-out-test.sh), so
    // the only way to see what a close actually looks like is to catch one
    // mid-flight. DESIGN_LAB_VARIANT=closing shuts every card at a known
    // instant; render ~150ms later, when the old border fade would have been
    // half gone, and the outline must still be at full strength:
    //   render-headless.sh -p osd -v closing -s 1.35
    property bool cardsOpen: true

    Timer {
        interval: 1200
        running: page.capturePreset === "closing"
        onTriggered: page.cardsOpen = false
    }

    implicitWidth: 1500
    implicitHeight: 980

    Timer {
        running: !Style.reducedMotion
        interval: 1100
        repeat: true
        onTriggered: page.level = 0.2 + Math.random() * 0.75
    }

    Loader {
        active: page.capturePreset === "routing"
        sourceComponent: Component {
            Osd.Osd {
                Component.onCompleted: {
                    show("volume", "", "62", "100", "", "0");
                    show("shutdown", "Shutting down", "", "100", "", "0");
                    if (!system.opened || system.iconKey !== "volume"
                            || !notice.opened || notice.iconKey !== "shutdown")
                        console.error("OSD_LAB FAIL: shutdown displaced the corner volume meter");
                    else
                        console.info("OSD_LAB PASS: volume corner and shutdown centre");
                }
            }
        }
    }

    Text {
        x: Style.space(20)
        y: Style.space(20)
        text: "DESIGN LAB / OSD PLACEMENTS"
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.letterSpacing: 2
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: Style.space(20)
        y: Style.space(24)
        text: "VOLUME / BRIGHTNESS → CORNER  ·  ALL MESSAGES → BOTTOM CENTRE  ·  PRODUCTION plugins/osd/OsdCard  ·  LIVE THEME"
        color: Color.textTertiary
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1.2
    }

    Column {
        visible: page.capturePreset !== "routing"
        x: Style.space(20)
        y: Style.space(56)
        width: page.width - Style.space(40)
        spacing: Style.space(16)

        // ------------------------------------------------- placement preview
        Text {
            text: "01  IN PLACE — MOCK SCREEN, BOTH CARDS UP AT ONCE"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.weight: Font.DemiBold
            font.letterSpacing: 1.3
        }

        Text {
            width: parent.width
            text: "The two channels are independent, so a volume nudge and a launcher notice can be on screen together — that is the case shown here."
            color: Color.textSecondary
            wrapMode: Text.Wrap
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
        }

        // A stand-in desktop: wallpaper wash plus the frame rail, so the
        // corner chip's join and the centre card's float read correctly.
        Item {
            id: mockScreen

            width: parent.width
            height: Style.space(420)

            readonly property int frameThickness: 4
            readonly property int noticeBottomGap: frameThickness + Style.gapsOut

            Rectangle {
                anchors.fill: parent
                color: Qt.darker(Color.background, 1.35)

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Style.space(60)
                    radius: Style.space(6)
                    color: Util.alpha(Color.accent1, 0.05)

                    Text {
                        anchors.centerIn: parent
                        text: "desktop"
                        color: Util.alpha(Color.foreground, 0.18)
                        font.family: Style.font.family
                        font.pixelSize: Style.font.heading
                    }
                }
            }

            // Stand-in for the frame rail both pockets are cut into. The real
            // rail deforms around them; this one is just a border.
            Rectangle {
                anchors.fill: parent
                color: "transparent"
                border.width: mockScreen.frameThickness
                border.color: Util.alpha(Color.background, 0.9)
            }

            Osd.OsdCard {
                id: cornerPreview

                placement: "corner"
                open: page.cardsOpen
                icon: "󰕾"
                hasProgress: true
                value: Math.round(page.level * 100)
                x: Math.round(parent.width - mockScreen.frameThickness - Style.space(2) - width)
                y: Math.round(parent.height - mockScreen.frameThickness - Style.space(2) - height)
            }

            Osd.OsdCard {
                id: noticePreview

                placement: "centre"
                open: page.cardsOpen
                icon: "󱓞"
                message: "Launching Firefox…"
                availableWidth: Math.max(0, parent.width - (Style.shadow.spill + Style.gapsOut) * 2)
                x: Math.round((parent.width - width) / 2)
                y: Math.round(parent.height - mockScreen.noticeBottomGap - height)
            }

            Text {
                anchors.bottom: cornerPreview.top
                anchors.bottomMargin: Style.space(8)
                anchors.right: cornerPreview.right
                text: "SYSTEM CHANNEL"
                color: Color.textTertiary
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: Style.sectionHeaderSpacing
            }

            Text {
                anchors.bottom: noticePreview.top
                anchors.bottomMargin: Style.space(8)
                anchors.horizontalCenter: noticePreview.horizontalCenter
                text: "NOTICE CHANNEL"
                color: Color.textTertiary
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: Style.sectionHeaderSpacing
            }
        }

        // ---------------------------------------------------- state matrix
        Text {
            text: "02  CONTENT FORMS — EVERY SHAPE EACH CARD CAN PAINT"
            color: Color.foreground
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.weight: Font.DemiBold
            font.letterSpacing: 1.3
        }

        Row {
            width: parent.width
            spacing: Style.space(40)

            Column {
                spacing: Style.space(10)

                Text {
                    text: "CORNER  ·  FREE-STANDING FALLBACK"
                    color: Color.textTertiary
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: Style.sectionHeaderSpacing
                }

                // Off the frame (no shell), so these carry their own border
                // and shadow — the shape the corner takes on a bare compositor.
                Specimen { label: "volume 0%"; placement: "corner"; icon: "󰕿"; hasProgress: true; value: 0 }
                Specimen { label: "volume 62%"; placement: "corner"; icon: "󰕾"; hasProgress: true; value: 62 }
                Specimen { label: "volume 100%"; placement: "corner"; icon: "󰕾"; hasProgress: true; value: 100 }
                Specimen { label: "muted"; placement: "corner"; icon: ""; hasProgress: true; value: 0; muted: true }
                Specimen { label: "brightness"; placement: "corner"; icon: "󰍹"; hasProgress: true; value: 70 }
            }

            Column {
                spacing: Style.space(10)

                Text {
                    text: "CENTRE  ·  NOTICE"
                    color: Color.textTertiary
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                    font.letterSpacing: Style.sectionHeaderSpacing
                }

                Specimen { label: "caps lock"; placement: "centre"; icon: "󰪛"; message: "Caps Lock on" }
                Specimen { label: "power action"; placement: "centre"; icon: "󰐥"; message: "Shutting down" }
                Specimen { label: "launching"; placement: "centre"; icon: "󱓞"; message: "Launching Firefox…" }
                Specimen { label: "short — hits the floor width"; placement: "centre"; icon: "󱓞"; message: "Saved" }
                Specimen { label: "no icon"; placement: "centre"; message: "No audio devices found" }
                Specimen { label: "download progress"; placement: "centre"; icon: "󰇚"; hasProgress: true; value: 45 }
                Specimen {
                    label: "long — elides at the ceiling"
                    placement: "centre"
                    icon: "󱓞"
                    message: "Launching JetBrains IntelliJ IDEA Ultimate Edition 2026.2 Preview…"
                }
            }
        }
    }

    // One labelled card. The lab has no shell object, so every card falls back
    // to the Style/Color tokens exactly as the OSD does on a bare compositor.
    component Specimen: Row {
        id: specimen

        property string label: ""
        property string placement: "corner"
        property string icon: ""
        property string message: ""
        property bool hasProgress: false
        property int value: 0
        property bool muted: false

        spacing: Style.space(12)

        Item {
            width: Style.space(300)
            height: specimenCard.height

            Osd.OsdCard {
                id: specimenCard

                placement: specimen.placement
                open: page.cardsOpen
                icon: specimen.icon
                message: specimen.message
                hasProgress: specimen.hasProgress
                value: specimen.value
                iconColor: specimen.muted ? Color.accent : Color.panels.text
                availableWidth: Style.space(300)
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: specimen.label
            color: Color.textTertiary
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
        }
    }
}
