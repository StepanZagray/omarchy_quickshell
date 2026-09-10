// Design lab page: the shell's composed surfaces — bar strip, panel card,
// notification toast, OSD chip, tooltip — rendered as one column per design
// direction so the whole look can be judged at once, not one control at a
// time. Column 00 is the current shell drawn from the live tokens; the other
// columns are candidate directions expressed as token deltas in `looks`.
//
// Rows, meters and buttons are the production Ui/ListItem, Ui/LevelMeter and
// Ui/Button (they were chosen in earlier lab rounds and are not up for
// redesign here); everything around them — card chrome, hero, headers, the
// text ramp, chip surfaces, bar treatment — is what each direction changes.
//
//   DESIGN_LAB_PAGE=shell-surfaces bin/omarchy-design-lab
//   tools/design-lab/render-headless.sh -p shell-surfaces -W 2400 -H 1060 -o /tmp/shell.png
import QtQuick
import qs.Commons
import qs.Ui
import "../fx"

Item {
    id: page

    readonly property string pageTitle: "shell surfaces — directions"
    property string capturePreset: ""
    // Drives the live meters so a still capture shows motion behaviour.
    property real liveLevel: 0.62

    implicitWidth: 2400
    implicitHeight: 1060

    // ------------------------------------------------------------ directions
    // Every value here is a token delta a theme or component could adopt.
    // `current` mirrors what the shell paints today, read straight from the
    // tokens, so the other columns are measured against a truthful baseline.
    readonly property var looks: ({
        "current": {
            marker: "00",
            title: "Current",
            blurb: "What the shell paints today, from the live tokens (01 Refine was adopted; this column tracks it).",
            cardRadius: Style.frameCornerRadius,
            controlRadius: Style.cornerRadius,
            chipRadius: Style.cornerRadius,
            borderAlpha: 0.18,
            borderWidth: 1,
            edgeLight: 0,
            shadow: true,
            secondaryText: Color.textSecondary,
            tertiaryText: Color.textTertiary,
            headerCaps: true,
            headerSpacing: Style.sectionHeaderSpacing,
            headerColor: Color.textTertiary,
            heroTitleSize: Style.font.heading,
            heroWeight: Font.DemiBold,
            toastFamily: Style.font.family,
            toastTitleSize: Style.font.subtitle,
            toastBodySize: Style.font.body,
            toastBorderWidth: 1,
            osdMeter: "tube",
            osdFontSize: Style.font.subtitle,
            osdSpacing: 0.5,
            barActive: "underline",
            barBorder: 0,
            grain: 0,
            urgentBorder: true,
            urgentTitle: true,
            urgentColor: Color.urgent
        },
        // Kept as the record of the pre-adoption baseline: the values the
        // shell painted before 01 Refine landed.
        "before": {
            marker: "00b",
            title: "Before refine",
            blurb: "The pre-adoption baseline: Qt.darker dims, bold sentence-case headers, sans toast, rect OSD bar.",
            cardRadius: Style.frameCornerRadius,
            controlRadius: Style.cornerRadius,
            chipRadius: Style.frameCornerRadius,
            borderAlpha: 0.18,
            borderWidth: 1,
            edgeLight: 0,
            shadow: true,
            secondaryText: Qt.darker(Color.foreground, 1.4),
            tertiaryText: Util.alpha(Color.foreground, 0.55),
            headerCaps: false,
            headerSpacing: 0,
            headerColor: Qt.darker(Color.foreground, 1.4),
            heroTitleSize: Style.font.title,
            heroWeight: Font.Bold,
            toastFamily: "Liberation Sans",
            toastTitleSize: Style.font.title,
            toastBodySize: Style.font.title,
            toastBorderWidth: 1,
            osdMeter: "rect",
            osdFontSize: Style.space(15),
            osdSpacing: 1,
            barActive: "underline",
            barBorder: 0,
            grain: 0,
            urgentBorder: false,
            urgentTitle: false,
            urgentColor: Color.urgent
        },
        "refine": {
            marker: "01",
            title: "Refine  ·  adopted",
            blurb: "Same character; one text ramp, one hairline, one chip radius, tokens everywhere.",
            cardRadius: Style.frameCornerRadius,
            controlRadius: Style.cornerRadius,
            chipRadius: Style.cornerRadius,
            borderAlpha: 0.18,
            borderWidth: 1,
            edgeLight: 0,
            shadow: true,
            secondaryText: Util.alpha(Color.foreground, 0.62),
            tertiaryText: Util.alpha(Color.foreground, 0.42),
            headerCaps: true,
            headerSpacing: 1.2,
            headerColor: Util.alpha(Color.foreground, 0.42),
            heroTitleSize: Style.font.heading,
            heroWeight: Font.DemiBold,
            toastFamily: Style.font.family,
            toastTitleSize: Style.font.subtitle,
            toastBodySize: Style.font.body,
            toastBorderWidth: 1,
            osdMeter: "tube",
            osdFontSize: Style.font.subtitle,
            osdSpacing: 0.5,
            barActive: "underline",
            barBorder: 0,
            grain: 0,
            urgentBorder: true,
            urgentTitle: true,
            urgentColor: Color.urgent
        },
        "ink": {
            marker: "02",
            title: "Quiet ink",
            blurb: "Chrome recedes: fainter hairlines, no shadow, softer ramp, larger radii, type carries hierarchy.",
            cardRadius: Style.frameCornerRadius + Style.space(4),
            controlRadius: Style.cornerRadius,
            chipRadius: Style.cornerRadius,
            borderAlpha: 0.10,
            borderWidth: 1,
            edgeLight: 0,
            shadow: false,
            secondaryText: Util.alpha(Color.foreground, 0.55),
            tertiaryText: Util.alpha(Color.foreground, 0.34),
            headerCaps: true,
            headerSpacing: 1.6,
            headerColor: Util.alpha(Color.foreground, 0.34),
            heroTitleSize: Style.font.heading,
            heroWeight: Font.Medium,
            toastFamily: Style.font.family,
            toastTitleSize: Style.font.subtitle,
            toastBodySize: Style.font.body,
            toastBorderWidth: 1,
            osdMeter: "tube",
            osdFontSize: Style.font.body,
            osdSpacing: 0.5,
            barActive: "dot",
            barBorder: 0,
            grain: 0,
            urgentBorder: false,
            urgentTitle: true,
            urgentColor: Color.urgent
        },
        "signal": {
            marker: "03",
            title: "Signal",
            blurb: "Charged: tighter radii, a lit top edge on every card, accent-tinted hairlines, faint grain.",
            cardRadius: Style.space(12),
            controlRadius: Style.space(8),
            chipRadius: Style.space(8),
            borderAlpha: 0.24,
            borderWidth: 1,
            edgeLight: 0.5,
            shadow: true,
            secondaryText: Util.alpha(Color.foreground, 0.62),
            tertiaryText: Util.alpha(Color.accent1, 0.7),
            headerCaps: true,
            headerSpacing: 1.8,
            headerColor: Util.alpha(Color.accent1, 0.8),
            heroTitleSize: Style.font.heading,
            heroWeight: Font.DemiBold,
            toastFamily: Style.font.family,
            toastTitleSize: Style.font.subtitle,
            toastBodySize: Style.font.body,
            toastBorderWidth: 1,
            osdMeter: "tube",
            osdFontSize: Style.font.subtitle,
            osdSpacing: 1.4,
            barActive: "glow",
            barBorder: 1,
            grain: 0.05,
            urgentBorder: true,
            urgentTitle: true,
            urgentColor: Color.urgent
        },
        "quiet-signal": {
            marker: "04",
            title: "Quiet signal",
            blurb: "Refine's restraint, Signal's 16/10 radii and type, hairlines at 0.12, and a real danger red so urgent stops meaning selected.",
            cardRadius: Style.space(16),
            controlRadius: Style.space(10),
            chipRadius: Style.space(10),
            borderAlpha: 0.12,
            borderWidth: 1,
            edgeLight: 0,
            shadow: true,
            secondaryText: Util.alpha(Color.foreground, 0.72),
            tertiaryText: Util.alpha(Color.foreground, 0.52),
            headerCaps: true,
            headerSpacing: 1.2,
            headerColor: Util.alpha(Color.foreground, 0.52),
            heroTitleSize: Style.font.heading,
            heroWeight: Font.DemiBold,
            toastFamily: Style.font.family,
            toastTitleSize: Style.font.subtitle,
            toastBodySize: Style.font.body,
            toastBorderWidth: 1,
            osdMeter: "tube",
            osdFontSize: Style.font.body,
            osdSpacing: 0.5,
            barActive: "underline",
            barBorder: 0,
            grain: 0,
            urgentBorder: true,
            urgentTitle: true,
            // Candidate `Color.danger` role: no token names it yet, so this
            // is the theme's color9 written out. Adopting it means adding the
            // role to Commons/Color.qml, not copying the hex.
            urgentColor: "#ff7a93"
        }
    })

    readonly property var order: ["before", "current", "refine", "ink", "signal", "quiet-signal"]

    Timer {
        running: !Style.reducedMotion
        interval: 900
        repeat: true
        onTriggered: page.liveLevel = 0.35 + Math.random() * 0.55
    }

    // ---------------------------------------------------------------- chrome
    Text {
        x: Style.space(20)
        y: Style.space(20)
        text: "DESIGN LAB / SHELL SURFACES"
        color: Color.foreground
        font.family: Style.font.family
        font.pixelSize: Style.font.title
        font.letterSpacing: 2
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: Style.space(20)
        y: Style.space(24)
        text: "BAR · PANEL CARD · TOAST · OSD · TOOLTIP  —  PRODUCTION ROWS, METERS, BUTTONS  —  LIVE THEME"
        color: Util.alpha(Color.foreground, 0.5)
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.letterSpacing: 1.2
    }

    Row {
        id: columns

        x: Style.space(20)
        y: Style.space(56)
        width: page.width - Style.space(40)
        height: page.height - y - Style.space(20)
        spacing: Style.space(16)

        Repeater {
            model: page.order

            Direction {
                required property string modelData

                variant: modelData
                width: (columns.width - columns.spacing * (page.order.length - 1)) / page.order.length
                height: columns.height
            }
        }
    }

    // ----------------------------------------------------------- one column
    component Direction: Item {
        id: direction

        property string variant: "current"
        readonly property var look: page.looks[variant]

        Column {
            anchors.fill: parent
            spacing: Style.space(12)

            // Persistent label so the user can name a choice.
            Column {
                width: parent.width
                spacing: Style.space(2)

                Text {
                    text: direction.look.marker + "  " + direction.look.title.toUpperCase()
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.subtitle
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.3
                }

                Text {
                    width: parent.width
                    height: Style.space(30)
                    text: direction.look.blurb
                    color: Util.alpha(Color.foreground, 0.55)
                    wrapMode: Text.Wrap
                    font.family: Style.font.family
                    font.pixelSize: Style.font.caption
                }
            }

            BarStrip { look: direction.look; width: parent.width }
            PanelSpecimen { look: direction.look; width: parent.width }

            Row {
                width: parent.width
                spacing: Style.space(12)

                OsdChip { look: direction.look }
                TooltipChip { look: direction.look; text: "Mute microphone" }
            }

            ToastSpecimen { look: direction.look; width: parent.width }

            Text {
                text: "STATES  ·  CRITICAL TOAST  ·  MUTED OSD  ·  DISABLED"
                color: Util.alpha(Color.foreground, 0.4)
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: 1.2
                topPadding: Style.space(6)
            }

            ToastSpecimen {
                look: direction.look
                width: parent.width
                critical: true
                app: "Battery"
                body: "5% remaining — plug in now."
            }

            Row {
                width: parent.width
                spacing: Style.space(12)

                OsdChip { look: direction.look; muted: true }

                Item {
                    width: Style.space(8)
                    height: 1
                }

                Button {
                    text: "Disconnect"
                    enabled: false
                    radius: direction.look.controlRadius
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // ------------------------------------------------------- shared surface
    // Every card/chip in a direction paints through this, so the direction's
    // border, radius, edge light and grain apply uniformly.
    component Surface: BorderSurface {
        id: surface

        required property var look
        property real cornerRadius: look.cardRadius
        property bool floating: true

        radius: cornerRadius
        color: Color.panels.background
        borderSpec: Border.flat(Util.alpha(Color.foreground, surface.look.borderAlpha), surface.look.borderWidth)
        shadow: floating && surface.look.shadow

        // Lit top edge: a one-pixel accent line just inside the border,
        // fading out along the sides. Only paints when the direction asks.
        SquircleClipHost {
            anchors.fill: parent
            anchors.margins: surface.look.borderWidth
            radius: Math.max(0, surface.cornerRadius - surface.look.borderWidth)
            visible: surface.look.edgeLight > 0
            z: 2

            Rectangle {
                width: parent.width
                y: 1
                height: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "transparent" }
                    GradientStop { position: 0.5; color: Util.alpha(Color.accent1, surface.look.edgeLight) }
                    GradientStop { position: 1; color: "transparent" }
                }
            }

            // Faint grain, a static wash so cards stop reading as flat vector.
            // Cheap: one quad, no texture read (pages/shaders/grain.frag).
            ShaderEffect {
                anchors.fill: parent
                visible: surface.look.grain > 0
                opacity: surface.look.grain
                property vector2d uSize: Qt.vector2d(width, height)
                fragmentShader: Qt.resolvedUrl("shaders/grain.frag.qsb")
            }
        }
    }

    // ------------------------------------------------------------ bar strip
    component BarStrip: Item {
        id: bar

        required property var look

        height: Style.bar.sizeHorizontal + Style.shadow.spill * 2

        Surface {
            look: bar.look
            anchors.fill: parent
            anchors.margins: Style.shadow.spill
            cornerRadius: bar.look.chipRadius
            color: Color.bar.background
            borderSpec: bar.look.barBorder > 0
                ? Border.flat(Util.alpha(Color.foreground, bar.look.borderAlpha), bar.look.barBorder)
                : Border.none()
            floating: false

            Row {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8)
                anchors.verticalCenter: parent.verticalCenter
                spacing: 0

                Repeater {
                    model: ["01", "02", "03", "04", "05"]

                    Item {
                        required property string modelData
                        required property int index
                        readonly property bool focused: index === 1
                        readonly property bool present: index < 3

                        width: Style.space(22)
                        height: Style.bar.sizeHorizontal

                        // Focused workspace: accent glow wash only in the
                        // "glow" bar treatment — a state signal, not decor.
                        Loader {
                            anchors.fill: parent
                            anchors.margins: -Style.borderGlow.spill
                            active: bar.look.barActive === "glow" && focused

                            sourceComponent: BorderGlow {
                                anchors.fill: parent
                                radius: bar.look.controlRadius
                                inset: Style.borderGlow.spill
                                maxAlpha: 0.14
                            }
                        }

                        Text {
                            id: wsLabel
                            anchors.centerIn: parent
                            text: modelData
                            color: present ? Color.foreground : Util.alpha(Color.foreground, 0.44)
                            opacity: focused ? 1 : (present ? 0.85 : 0.5)
                            font.family: Style.font.family
                            font.pixelSize: Style.space(12)
                            font.weight: focused ? Font.Bold : Font.Normal
                        }

                        IndicatorLine {
                            visible: bar.look.barActive !== "dot"
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            shown: focused
                            extent: wsLabel.implicitWidth * 0.8
                            thickness: Style.space(2)
                            color: Color.accent1
                            animateInitial: false
                        }

                        Rectangle {
                            visible: bar.look.barActive === "dot" && focused
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: Style.space(3)
                            width: Style.space(4)
                            height: width
                            radius: width / 2
                            color: Color.accent1
                        }
                    }
                }
            }

            Text {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(8) + Style.space(22) * 5 + Style.space(12)
                anchors.right: trailing.left
                anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                text: "nvim — Commons/Style.qml"
                color: bar.look.secondaryText
                elide: Text.ElideRight
                font.family: Style.font.family
                font.pixelSize: Style.font.body
            }

            Row {
                id: trailing

                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(10)

                Repeater {
                    model: ["󰤨", "󰕾", "󰁹"]

                    Text {
                        required property string modelData
                        text: modelData
                        color: Color.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.bar.iconFont
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                Rectangle {
                    width: 1
                    height: Style.bar.sizeHorizontal - Style.space(12)
                    color: Util.alpha(Color.foreground, bar.look.borderAlpha)
                    anchors.verticalCenter: parent.verticalCenter
                }

                Text {
                    text: "09:41"
                    color: Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: Style.font.body
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // ----------------------------------------------------------- panel card
    component SectionHeader: Text {
        required property var look
        property string label: ""

        text: look.headerCaps ? label.toUpperCase() : label
        color: look.headerColor
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
        font.bold: !look.headerCaps
        font.letterSpacing: look.headerSpacing
        topPadding: Math.ceil(Style.font.caption * 0.15)
    }

    component PanelSpecimen: Item {
        id: panel

        required property var look

        height: card.implicitHeight + Style.shadow.spill * 2

        Surface {
            id: card

            look: panel.look
            anchors.fill: parent
            anchors.margins: Style.shadow.spill
            implicitHeight: body.implicitHeight + Style.spacing.panelCardPadding * 2 + borderTop + borderBottom
            clip: false

            Column {
                id: body

                anchors.fill: parent
                anchors.margins: Style.spacing.panelCardPadding
                spacing: Style.space(8)

                // Hero
                Item {
                    width: parent.width
                    height: Style.space(40)

                    Text {
                        id: heroIcon
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰤨"
                        color: Color.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.font.display
                    }

                    Column {
                        anchors.left: heroIcon.right
                        anchors.leftMargin: Style.space(14)
                        anchors.right: heroPill.left
                        anchors.rightMargin: Style.space(8)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Style.space(2)

                        Text {
                            width: parent.width
                            text: "Wi-Fi"
                            color: Color.foreground
                            elide: Text.ElideRight
                            font.family: Style.font.family
                            font.pixelSize: panel.look.heroTitleSize
                            font.weight: panel.look.heroWeight
                        }

                        Text {
                            width: parent.width
                            text: "Home Wi-Fi · 5 GHz · 780 Mb/s"
                            color: panel.look.secondaryText
                            elide: Text.ElideRight
                            font.family: Style.font.family
                            font.pixelSize: Style.font.bodySmall
                        }
                    }

                    BorderSurface {
                        id: heroPill
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: pillText.implicitWidth + Style.space(10)
                        implicitHeight: pillText.implicitHeight + Style.space(4)
                        color: "transparent"
                        borderSpec: Border.flat(Util.alpha(Color.foreground, panel.look.borderAlpha), 1)
                        radius: panel.look.controlRadius

                        Text {
                            id: pillText
                            anchors.centerIn: parent
                            text: "connected"
                            color: panel.look.tertiaryText
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 1
                    color: Util.alpha(Color.foreground, Math.min(0.12, panel.look.borderAlpha))
                }

                SectionHeader { look: panel.look; label: "Networks" }

                Column {
                    width: parent.width
                    spacing: 0

                    Repeater {
                        model: [
                            { label: "Home Wi-Fi", detail: "connected", glyph: "󰤨", current: true, cursor: false },
                            { label: "Office 5G", detail: "", glyph: "󰤥", current: false, cursor: true },
                            { label: "Cafe Guest", detail: "open", glyph: "󰤟", current: false, cursor: false }
                        ]

                        ListItem {
                            id: row
                            required property var modelData

                            width: parent.width
                            height: rowHeight
                            current: modelData.current
                            hasCursor: modelData.cursor
                            radius: panel.look.controlRadius

                            icon: Text {
                                anchors.centerIn: parent
                                text: row.modelData.glyph
                                color: row.contentColor
                                font.family: Style.font.family
                                font.pixelSize: row.iconFontSize
                            }

                            content: Column {
                                width: parent.width
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Style.space(1)

                                Text {
                                    width: parent.width
                                    text: row.modelData.label
                                    color: row.contentColor
                                    elide: Text.ElideRight
                                    font.family: Style.font.family
                                    font.pixelSize: row.labelFontSize
                                }

                                Text {
                                    width: parent.width
                                    visible: row.modelData.detail.length > 0
                                    text: row.modelData.detail
                                    color: row.current ? row.contentColor : panel.look.secondaryText
                                    opacity: row.current ? 0.7 : 1
                                    elide: Text.ElideRight
                                    font.family: Style.font.family
                                    font.pixelSize: row.detailFontSize
                                }
                            }

                            endIcon: Text {
                                anchors.centerIn: parent
                                text: row.current ? "›" : ""
                                color: row.contentColor
                                font.family: Style.font.family
                                font.pixelSize: Style.font.body
                                width: Style.space(10)
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                }

                SectionHeader { look: panel.look; label: "Output volume" }

                Item {
                    width: parent.width
                    height: Style.spacing.controlHeight

                    Text {
                        id: meterLabel
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "󰕾"
                        color: Color.foreground
                        font.family: Style.font.family
                        font.pixelSize: Style.font.icon
                    }

                    LevelMeter {
                        anchors.left: meterLabel.right
                        anchors.leftMargin: Style.space(10)
                        anchors.right: meterValue.left
                        anchors.rightMargin: Style.space(10)
                        anchors.verticalCenter: parent.verticalCenter
                        value: page.liveLevel
                        live: true
                        peakHold: false
                    }

                    Text {
                        id: meterValue
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: Math.round(page.liveLevel * 100) + "%"
                        color: panel.look.secondaryText
                        font.family: Style.font.family
                        font.pixelSize: Style.font.bodySmall
                        width: Style.space(32)
                        horizontalAlignment: Text.AlignRight
                    }
                }

                Row {
                    width: parent.width
                    spacing: Style.space(8)
                    topPadding: Style.space(4)

                    Button { text: "Forget"; radius: panel.look.controlRadius }
                    Button { text: "Details"; hasCursor: true; radius: panel.look.controlRadius }
                    Button { text: "Auto-connect"; selected: true; radius: panel.look.controlRadius }
                }
            }
        }
    }

    // ------------------------------------------------------------- OSD chip
    component OsdChip: Item {
        id: osd

        required property var look
        property bool muted: false
        readonly property real level: muted ? 0 : page.liveLevel

        width: Style.space(232) + Style.shadow.spill * 2
        height: Style.space(40) + Style.shadow.spill * 2

        Surface {
            look: osd.look
            anchors.fill: parent
            anchors.margins: Style.shadow.spill
            cornerRadius: osd.look.chipRadius
            color: Util.alpha(Color.background, 0.97)

            Row {
                anchors.left: parent.left
                anchors.leftMargin: Style.space(14)
                anchors.right: parent.right
                anchors.rightMargin: Style.space(14)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(12)

                Text {
                    text: osd.muted ? "󰝟" : "󰕾"
                    // The live OSD paints an inactive icon in the accent.
                    color: osd.muted ? Color.accent : Color.foreground
                    font.family: Style.font.family
                    font.pixelSize: osd.look.osdMeter === "rect" ? Style.space(18) : Style.font.iconLarge
                    anchors.verticalCenter: parent.verticalCenter
                }

                Item {
                    visible: !osd.muted
                    width: parent.width - Style.space(16) - Style.space(30) - parent.spacing * 2
                    height: Style.space(8)
                    anchors.verticalCenter: parent.verticalCenter

                    // Current OSD: a plain rounded Rectangle track, not the
                    // adopted LevelMeter tube.
                    Rectangle {
                        visible: osd.look.osdMeter === "rect"
                        anchors.fill: parent
                        color: Util.alpha(Color.foreground, 0.12)
                        radius: height / 2

                        Rectangle {
                            width: parent.width * osd.level
                            height: parent.height
                            color: Color.accent
                            radius: height / 2
                        }
                    }

                    LevelMeter {
                        visible: osd.look.osdMeter === "tube"
                        anchors.fill: parent
                        value: osd.level
                        live: true
                        peakHold: false
                    }
                }

                Text {
                    visible: !osd.muted
                    text: Math.round(osd.level * 100)
                    color: osd.look.secondaryText
                    font.family: Style.font.family
                    font.pixelSize: osd.look.osdFontSize
                    font.letterSpacing: osd.look.osdSpacing
                    width: Style.space(30)
                    horizontalAlignment: Text.AlignRight
                    anchors.verticalCenter: parent.verticalCenter
                }

                // The live OSD drops the bar for a status message when a
                // source is muted.
                Text {
                    visible: osd.muted
                    text: "Muted"
                    color: osd.look.secondaryText
                    font.family: Style.font.family
                    font.pixelSize: osd.look.osdFontSize
                    font.letterSpacing: osd.look.osdSpacing
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    // -------------------------------------------------------------- tooltip
    component TooltipChip: Item {
        id: tip

        required property var look
        property string text: ""

        width: chip.implicitWidth + Style.shadow.spill * 2
        height: chip.implicitHeight + Style.shadow.spill * 2

        Surface {
            id: chip

            look: tip.look
            anchors.centerIn: parent
            cornerRadius: tip.look.chipRadius
            color: Color.tooltip.background
            implicitWidth: tipLabel.implicitWidth + Style.spacing.controlPaddingX * 2 + borderLeft + borderRight
            implicitHeight: tipLabel.implicitHeight + Style.spacing.controlPaddingY * 2 + borderTop + borderBottom

            Text {
                id: tipLabel
                anchors.centerIn: parent
                text: tip.text
                color: Color.tooltip.text
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
            }
        }
    }

    // ---------------------------------------------------------------- toast
    component ToastSpecimen: Item {
        id: toast

        required property var look
        property bool critical: false
        property string app: "Calendar"
        property string body: "Design review with Mira in 10 minutes — Room 4B, bring the contact sheet."
        // Today a critical toast paints exactly like a normal one apart from
        // its countdown tint; the directions decide how urgency should read.
        readonly property bool paintUrgentBorder: critical && look.urgentBorder
        readonly property bool paintUrgentTitle: critical && look.urgentTitle

        height: toastCard.implicitHeight + Style.shadow.spill * 2

        Surface {
            id: toastCard

            look: toast.look
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Style.shadow.spill
            y: Style.shadow.spill
            color: Color.notifications.background
            borderSpec: Border.flat(toast.paintUrgentBorder
                ? Util.alpha(toast.look.urgentColor, 0.6)
                : Util.alpha(Color.foreground, toast.look.borderAlpha), toast.look.toastBorderWidth)
            implicitHeight: toastRow.implicitHeight + Style.space(20) + borderTop + borderBottom

            Row {
                id: toastRow

                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(12)

                Text {
                    text: toast.critical ? "󰂃" : "󰇮"
                    color: toast.paintUrgentTitle ? toast.look.urgentColor : Color.notifications.text
                    font.family: Style.font.family
                    font.pixelSize: Style.font.displayLarge
                    anchors.verticalCenter: parent.verticalCenter
                }

                Column {
                    width: parent.width - Style.space(40) - parent.spacing
                    spacing: Style.space(2)
                    anchors.verticalCenter: parent.verticalCenter

                    Row {
                        width: parent.width
                        spacing: Style.space(8)

                        Text {
                            text: toast.app
                            color: toast.paintUrgentTitle ? toast.look.urgentColor : Color.notifications.text
                            font.family: toast.look.toastFamily
                            font.pixelSize: toast.look.toastTitleSize
                            font.bold: toast.look.toastFamily !== Style.font.family
                            font.weight: toast.look.toastFamily === Style.font.family ? Font.DemiBold : Font.Bold
                        }

                        Text {
                            text: "now"
                            color: toast.look.tertiaryText
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                            anchors.baseline: parent.children[0].baseline
                        }
                    }

                    Text {
                        width: parent.width
                        text: toast.body
                        color: toast.look.toastFamily === Style.font.family
                            ? toast.look.secondaryText : Qt.darker(Color.notifications.text, 1.15)
                        wrapMode: Text.WordWrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        font.family: toast.look.toastFamily
                        font.pixelSize: toast.look.toastBodySize
                    }
                }
            }
        }
    }
}
