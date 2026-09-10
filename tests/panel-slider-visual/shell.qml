// Visual and interaction fixture for Ui/PanelSlider.qml. It renders the three
// production shapes: a slider-only row, an input slider with a footer meter,
// and a stream slider with interactive header content.
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Ui
import "desktop/quick" as Quick

ShellRoot {
    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: window

            required property var modelData
            property real plainValue: 0.25
            property real inputValue: 0.58
            property real streamValue: 0.42
            property bool streamMuted: false
            readonly property QtObject fakeBar: QtObject {
                readonly property color foreground: "#cacccc"
                readonly property color background: "#101315"
            }
            readonly property QtObject fakeQuickTheme: QtObject {
                readonly property color bg: "#101315"
                readonly property color fg: "#cacccc"
                readonly property color ink: "#cacccc"
                readonly property color inkDeep: "#8a9092"
                readonly property color seal: "#c8a96b"
                readonly property color sep: "#3b4042"
                readonly property int contentCornerRadius: 8
                readonly property real contentCornerPower: 4
                readonly property int animationDuration: 0
                readonly property string mono: "monospace"
                readonly property string icoMute: "M"
                readonly property string icoPower: "P"
            }

            function toggleStreamMute() {
                streamMuted = !streamMuted;
                console.info("PANELSLIDER_MUTE muted=" + streamMuted);
            }

            screen: modelData
            color: "#101315"
            WlrLayershell.namespace: "panel-slider-visual"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore

            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            Text {
                x: 340
                y: 82
                text: "PLAIN"
                color: window.fakeBar.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
            }

            Column {
                x: 340
                y: 110
                width: 600

                SliderRow {
                    id: plainRow

                    width: parent.width
                    slider: PanelSlider {
                        id: plainSlider

                        anchors.fill: parent
                        bar: window.fakeBar
                        value: window.plainValue
                        onMoved: function(v) {
                            window.plainValue = v;
                            console.info("PANELSLIDER_MOVED value=" + Number(v).toFixed(3));
                        }
                    }
                }
            }

            // The quick-menu callers use the same slider-only composition, but
            // keep their own theme object and labels/actions.
            Quick.QuickAudioBody {
                x: 20
                y: 110
                width: 280
                root: window.fakeQuickTheme
                shell: null
            }

            Quick.QuickDisplayBody {
                id: quickDisplayBody
                x: 20
                y: 280
                width: 280
                root: window.fakeQuickTheme
                shell: null
            }

            Text {
                x: 340
                y: 202
                text: "FOOTER / INPUT PEAK"
                color: window.fakeBar.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
            }

            Column {
                x: 340
                y: 230
                width: 600

                SliderRow {
                    id: inputRow

                    width: parent.width
                    contentPosition: "below"
                    contentSpacing: Style.space(5)
                    hasCursor: true

                    slider: PanelSlider {
                        id: inputSlider

                        anchors.fill: parent
                        bar: window.fakeBar
                        value: window.inputValue
                    }

                    content: Rectangle {
                        id: inputFooter

                        width: parent.width
                        implicitHeight: Math.max(Style.space(5), Style.spacing.xs)
                        color: Util.alpha(window.fakeBar.foreground, 0.18)

                        Rectangle {
                            width: parent.width * 0.7
                            height: parent.height
                            color: window.fakeBar.foreground
                        }
                    }
                }
            }

            Text {
                x: 340
                y: 322
                text: "HEADER / AUDIO STREAM"
                color: window.fakeBar.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
            }

            Column {
                x: 340
                y: 350
                width: 600

                SliderRow {
                    id: streamRow

                    width: parent.width
                    contentPosition: "above"
                    contentSpacing: Style.space(2)

                    content: Item {
                        id: streamHeader

                        width: parent.width
                        implicitHeight: Style.space(14)
                        readonly property real iconInset: muteIcon.x
                        readonly property real percentInset: width - streamPercent.x - streamPercent.width

                        Text {
                            id: muteIcon

                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            width: Style.space(24)
                            horizontalAlignment: Text.AlignHCenter
                            text: window.streamMuted ? "󰝟" : "󰕾"
                            color: window.fakeBar.foreground
                            font.family: Style.font.family
                            font.pixelSize: Style.font.title

                            MouseArea {
                                anchors.centerIn: parent
                                width: Style.space(22)
                                height: parent.height
                                cursorShape: Qt.PointingHandCursor
                                onClicked: window.toggleStreamMute()
                            }
                        }

                        Text {
                            anchors.left: muteIcon.right
                            anchors.leftMargin: Style.space(8)
                            anchors.right: streamPercent.left
                            anchors.rightMargin: Style.space(8)
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Browser audio"
                            color: window.fakeBar.foreground
                            font.family: Style.font.family
                            font.pixelSize: Style.font.body
                            elide: Text.ElideRight
                        }

                        Text {
                            id: streamPercent

                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: Style.space(36)
                            horizontalAlignment: Text.AlignRight
                            text: Math.round(window.streamValue * 100) + "%"
                            color: window.fakeBar.foreground
                            font.family: Style.font.family
                            font.pixelSize: Style.font.caption
                            font.bold: true
                        }
                    }

                    slider: PanelSlider {
                        id: streamSlider

                        anchors.fill: parent
                        bar: window.fakeBar
                        maximum: 1.5
                        value: window.streamValue
                        sliderOpacity: window.streamMuted ? 0.5 : 1
                    }
                }
            }

            Timer {
                interval: 150
                running: true
                onTriggered: {
                    var plainSlider = plainRow.sliderItem;
                    var inputSlider = inputRow.sliderItem;
                    var streamSlider = streamRow.sliderItem;
                    var streamHeader = streamRow.contentItem;
                    var inputFooter = inputRow.contentItem;
                    var plainPoint = plainSlider.mapToItem(plainRow, 0, 0);
                    var inputPoint = inputSlider.mapToItem(inputRow, 0, 0);
                    var headerPoint = streamHeader.mapToItem(streamRow, 0, 0);
                    var streamSliderPoint = streamSlider.mapToItem(streamRow, 0, 0);
                    var footerPoint = inputFooter.mapToItem(inputRow, 0, 0);
                    console.info("PANELSLIDER_GEOMETRY plainSlider=" + plainSlider.implicitHeight
                                 + " plainRow=" + plainRow.implicitHeight
                                 + " plainX=" + plainPoint.x
                                 + " plainY=" + plainPoint.y
                                 + " plainBottom=" + (plainRow.height - plainPoint.y - plainSlider.height)
                                 + " inputSlider=" + inputSlider.implicitHeight
                                 + " inputRow=" + inputRow.implicitHeight
                                 + " inputX=" + inputPoint.x
                                 + " inputY=" + inputPoint.y
                                 + " footerBottom=" + (inputRow.height - footerPoint.y - inputFooter.height)
                                 + " streamSlider=" + streamSlider.implicitHeight
                                 + " streamRow=" + streamRow.implicitHeight
                                 + " headerX=" + headerPoint.x
                                 + " headerY=" + headerPoint.y
                                 + " streamBottom=" + (streamRow.height - streamSliderPoint.y - streamSlider.height)
                                 + " footerX=" + footerPoint.x
                                 + " footerRight=" + (inputRow.width - footerPoint.x - inputFooter.width)
                                 + " iconX=" + (headerPoint.x + streamHeader.iconInset)
                                 + " percentRight=" + (streamRow.width - headerPoint.x - streamHeader.width + streamHeader.percentInset));
                }
            }

            Timer {
                interval: 300
                running: true
                onTriggered: {
                    // Exercise the same drag functions used by PanelSlider's
                    // MouseArea without requiring a physical or host-wide
                    // pointer injector in the isolated compositor.
                    plainRow.sliderItem._beginDrag(438);
                    plainRow.sliderItem._endDrag();
                    window.toggleStreamMute();
                }
            }
        }
    }
}
