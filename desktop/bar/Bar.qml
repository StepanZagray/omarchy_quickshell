import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: bar

    required property var root
    property string shellScreenName: ""
    readonly property color dim: Qt.rgba(bar.root.ink.r, bar.root.ink.g, bar.root.ink.b, 0.45)

    color: "transparent"
    implicitHeight: bar.root.barInset
    exclusiveZone: bar.root.barInset
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "omarchy-menu"
    // Re-claim popup anchors when the bar becomes visible. Popups read these
    // at open time, so the mapped bar must own them.
    onVisibleChanged: {
        if (visible)
            bar.root.chromeState.calendarAnchorItem = clockItem;

    }

    anchors {
        top: true
        left: true
        right: true
    }

    // Container for clock + modules + hairlines.
    Rectangle {
        id: slabBg

        anchors.fill: parent
        color: "transparent"

        // Centre cluster: clock only, clickable.
        Item {
            id: clockItem

            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            z: 10
            Component.onCompleted: bar.root.chromeState.calendarAnchorItem = clockItem
            implicitWidth: clockOneLine.implicitWidth + 14
            implicitHeight: clockOneLine.implicitHeight + 8
            layer.enabled: clockGlitch.active
            layer.smooth: false

            Glitch {
                id: clockGlitch

                anchors.fill: parent
                root: bar.root
            }

            Text {
                id: clockOneLine

                anchors.centerIn: parent
                anchors.verticalCenterOffset: Style.space(4)
                text: bar.root.powerState.hh + ":" + bar.root.powerState.mm + " " + bar.root.powerState.dd + " " + bar.root.powerState.mon
                color: clockMouse.containsMouse ? bar.root.seal : bar.root.ink
                font.family: bar.root.mono
                font.pixelSize: 12
                font.letterSpacing: 2
                font.weight: Font.Light

                Behavior on color {
                    ColorAnimation {
                        duration: bar.root.animationDuration
                        easing.type: Easing.InOutCubic
                    }

                }

            }

            Timer {
                id: clockTipDelay

                interval: 320
                onTriggered: {
                    const p = clockItem.mapToItem(null, clockItem.width / 2, clockItem.height / 2);
                    bar.root.chromeState.showTooltip("Calendar", p.x, p.y);
                }
            }

            MouseArea {
                id: clockMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    clockGlitch.fire(mouseX, mouseY);
                    clockTipDelay.restart();
                }
                onExited: {
                    clockTipDelay.stop();
                    bar.root.chromeState.hideTooltip("Calendar");
                }
                onClicked: {
                    clockTipDelay.stop();
                    bar.root.chromeState.hideTooltip("Calendar");
                    if (bar.root.calendarState.calendarVisible)
                        bar.root.calendarState.calendarVisible = false;
                    else
                        bar.root.openCalendar(bar.shellScreenName);
                }
            }

            layer.effect: HoverGlitchEffect {
                beat: clockGlitch.beat
                quality: clockGlitch.quality
                duration: clockGlitch.dur
                seed: clockGlitch.seed
                originX: clockGlitch.ox
                originY: clockGlitch.oy
                splitStrength: clockGlitch.split
                accentMix: clockGlitch.accentMix
                accent: clockGlitch.accent
            }

        }

        GridLayout {
            // Aether / Display / Screenshots / Videos moved into the
            // OmniMenu Quick panel (Alt+Space). The bar keeps only the
            // always-glanced status indicators on the right.

            anchors.fill: parent
            anchors.leftMargin: 2
            anchors.rightMargin: 2
            flow: GridLayout.LeftToRight
            rowSpacing: 0
            columnSpacing: 0

            BarButton {
                root: bar.root
                glyph: bar.root.icoOmarchy
                tooltip: "Menu"
                color: bar.root.seal
                fontFamily: "omarchy"
                fontSize: 14
                onActivated: bar.root.paletteToggleRequested()
                onRightActivated: bar.root.run("xdg-terminal-exec")
            }

            Separator {
                root: bar.root
            }

            RowLayout {
                Layout.leftMargin: 3
                Layout.rightMargin: 3
                spacing: 0

                Repeater {
                    model: 10

                    delegate: Workspace {
                        required property int index

                        root: bar.root
                        wsId: index + 1
                        active: bar.root.workspaceState.activeWs === (index + 1)
                        present: bar.root.workspaceState.existingWs.indexOf(index + 1) !== -1
                        onActivated: bar.root.run("hyprctl dispatch workspace " + (index + 1))
                    }

                }

            }

            Item {
                Layout.fillWidth: true
            }

            Separator {
                root: bar.root
            }

            BarButton {
                id: mediaMod

                root: bar.root
                Component.onCompleted: bar.root.chromeState.mediaAnchorItem = mediaMod
                glyph: bar.root.mediaState.musicPlaying ? bar.root.icoPause : (bar.root.mediaState.musicTitle.length > 0 ? bar.root.icoPlay : bar.root.icoMusic)
                value: "MEDIA"
                valueColor: bar.root.mediaState.musicPlaying ? bar.root.seal : bar.root.ink
                tooltip: bar.root.mediaState.musicTitle.length > 0 ? (bar.root.mediaState.musicArtist.length > 0 ? bar.root.mediaState.musicTitle + " - " + bar.root.mediaState.musicArtist : "Media · " + bar.root.mediaState.musicTitle) : "Media"
                onActivated: {
                    bar.root.chromeState.mediaAnchorItem = mediaMod;
                    if (bar.root.mediaState.mediaVisible)
                        bar.root.mediaState.mediaVisible = false;
                    else
                        bar.root.openMedia(bar.shellScreenName);
                }
                onRightActivated: bar.root.mediaState.musicNext()
            }

            BarButton {
                root: bar.root
                glyph: bar.root.audioState.audioIcon
                value: bar.root.audioState.audioMuted ? "MUTE" : bar.root.audioState.audioVol + "%"
                valueColor: bar.root.audioState.audioMuted ? bar.root.seal : bar.root.ink
                tooltip: bar.root.audioState.audioMuted ? "Audio muted · " + bar.root.audioState.audioVol + "%" : "Audio " + bar.root.audioState.audioVol + "%"
                onActivated: bar.root.run("omarchy-launch-audio")
                onRightActivated: bar.root.run("pamixer -t")
            }

            BarButton {
                root: bar.root
                glyph: bar.root.connectivityState.netIcon
                value: bar.root.connectivityState.netKind === "none" ? "OFFLINE" : ""
                valueColor: bar.root.connectivityState.netKind === "none" ? bar.root.seal : bar.root.ink
                tooltip: {
                    if (bar.root.connectivityState.netKind === "eth")
                        return "Ethernet";

                    if (bar.root.connectivityState.netKind === "wifi") {
                        const name = bar.root.connectivityState.wifiSsid || "(hidden)";
                        return "Wi-Fi · " + name + " · " + bar.root.connectivityState.wifiSignal + "%";
                    }
                    return "Offline";
                }
                onActivated: bar.root.run("omarchy-launch-wifi")
            }

            BarButton {
                root: bar.root
                glyph: bar.root.connectivityState.btIcon
                valueColor: bar.root.connectivityState.btPowered ? bar.root.ink : bar.dim
                tooltip: {
                    if (!bar.root.connectivityState.btPowered)
                        return "Bluetooth off";

                    return bar.root.connectivityState.btCount > 0 ? "Bluetooth · " + bar.root.connectivityState.btCount + " connected" : "Bluetooth on";
                }
                onActivated: bar.root.run("omarchy-launch-bluetooth")
            }

            BarButton {
                root: bar.root
                visible: bar.root.inputState.layoutCount > 1
                value: bar.root.inputState.layoutLabel
                valueColor: {
                    const first = bar.root.inputState.layoutCodes[0];
                    if (!first)
                        return bar.root.ink;

                    return bar.root.inputState.layoutLabel === first.toUpperCase() ? bar.root.ink : bar.root.seal;
                }
                tooltip: bar.root.inputState.layoutTooltip
                onActivated: bar.root.inputState.cycleLayout()
            }

            BarButton {
                root: bar.root
                glyph: "󰍛"
                tooltip: "CPU " + Math.round(bar.root.systemStateModel.cpuVal) + "%"
                color: bar.root.systemStateModel.cpuVal > 80 ? bar.root.seal : bar.root.ink
                onActivated: bar.root.run("omarchy-launch-or-focus-tui btop")
            }

            BarButton {
                root: bar.root
                visible: bar.root.systemStateModel.omarchyUpdateAvailable
                value: "UPD"
                valueColor: bar.root.seal
                blink: true
                tooltip: bar.root.systemStateModel.omarchyLatestTag ? "Omarchy update available · " + bar.root.systemStateModel.omarchyLatestTag : "Omarchy update available"
                onActivated: bar.root.systemStateModel.openOmarchyUpdate()
            }

            BarButton {
                root: bar.root
                label: "BAT"
                value: bar.root.powerState.batVal + "%"
                valueColor: bar.root.powerState.batVal <= 10 ? bar.root.seal : bar.root.powerState.batVal <= 20 ? bar.root.indigo : bar.root.ink
                gaugeColor: bar.root.powerState.batState === "Charging" || bar.root.powerState.batState === "Full" ? bar.root.indigo : (bar.root.powerState.batVal <= 20 ? bar.root.seal : bar.root.ink)
                tooltip: {
                    let s = "Battery " + bar.root.powerState.batVal + "%";
                    if (bar.root.powerState.batPower >= 0.05) {
                        const sign = bar.root.powerState.batState === "Charging" ? "+" : bar.root.powerState.batState === "Discharging" ? "-" : "";
                        s += "  " + sign + bar.root.powerState.batPower.toFixed(1) + " W";
                    }
                    return s;
                }
                onActivated: bar.root.run("omarchy-menu power")
            }

        }

    }

}
