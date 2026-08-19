import "../../../fx"
import "MediaModel.js" as MediaModel
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import qs.Commons
import qs.Ui

BarWidget {
    id: root

    readonly property var mediaService: bar && bar.shell ? bar.shell.firstPartyServiceFor("omarchy.media") : null
    readonly property var activePlayer: mediaService ? mediaService.activePlayer : null
    readonly property bool hasMedia: activePlayer !== null && (activePlayer.trackTitle || activePlayer.trackArtist)
    readonly property bool playing: !!activePlayer && activePlayer.isPlaying
    readonly property bool canGoPrevious: MediaModel.canHandleAction(activePlayer, "previous")
    readonly property bool canPlayPause: MediaModel.canHandleAction(activePlayer, "playPause")
    readonly property bool canGoNext: MediaModel.canHandleAction(activePlayer, "next")
    readonly property string title: activePlayer ? (activePlayer.trackTitle || "") : ""
    readonly property string artist: activePlayer ? (activePlayer.trackArtist || "") : ""
    readonly property string artUrl: mediaService ? mediaService.artUrl : ""
    readonly property string mediaIconFont: "JetBrainsMono Nerd Font"
    readonly property string mediaGlyph: playing ? "\uf04c" : (hasMedia ? "\uf04b" : "\uf001")
    readonly property var visualShell: bar && bar.shell ? bar.shell : null
    readonly property var visualTheme: visualShell && visualShell.chromeTheme ? visualShell.chromeTheme : fallbackVisualTheme
    readonly property real openPanelIndicatorWidth: indicatorRow.implicitWidth
    property bool popupOpen: false
    property bool popoutSwitchClosing: false
    // KeyboardPanel covers the bar while another panel is open and forwards
    // toolbar clicks through Bar.clickTargets. Keep this custom-painted media
    // button in that registry just like WidgetButton/BarIconButton instances.
    property var registeredBar: null
    readonly property bool opened: popupOpen

    function open() {
        popupOpen = true;
    }

    function close() {
        popupOpen = false;
    }

    function closeForPopoutSwitch() {
        popoutSwitchClosing = true;
        close();
        Qt.callLater(function() {
            popoutSwitchClosing = false;
        });
    }

    function triggerPress(button) {
        if (bar)
            bar.hideTooltip(root);

        if (button === Qt.RightButton)
            runAction("next");
        else if (button === Qt.MiddleButton)
            runAction("playPause");
        else
            popupOpen = !popupOpen;
    }

    function runAction(action) {
        if (!mediaService || !activePlayer)
            return ;

        if (action === "previous" && !canGoPrevious)
            return ;

        if (action === "playPause" && !canPlayPause)
            return ;

        if (action === "next" && !canGoNext)
            return ;

        mediaService.runAction(action, false, mediaService.playerKey(activePlayer));
    }

    function syncClickRegistration() {
        if (registeredBar && registeredBar.unregisterClickTarget)
            registeredBar.unregisterClickTarget(root);

        registeredBar = bar;
        if (registeredBar && registeredBar.registerClickTarget)
            registeredBar.registerClickTarget(root);

    }

    // Popup presentation source: omarchy_quickshell@0584eb5, MediaPopup.qml.
    // MPRIS discovery and actions remain owned by Quattro's media service.
    moduleName: "omarchy.media"
    onBarChanged: syncClickRegistration()
    Component.onCompleted: {
        syncClickRegistration();
        glowTransition.stopAt(popupOpen ? 1 : 0);
    }
    Component.onDestruction: {
        if (registeredBar && registeredBar.unregisterClickTarget)
            registeredBar.unregisterClickTarget(root);

    }
    visible: true
    implicitWidth: indicatorRow.implicitWidth + Style.space(14)
    implicitHeight: barSize
    onPopupOpenChanged: {
        if (popupOpen) {
            glowTransition.open(glowTransition.phase < 0.001);
            Qt.callLater(artFrame.reloadCoverArt);
        } else {
            glowTransition.close();
        }
    }

    QtObject {
        id: fallbackVisualTheme

        readonly property color ink: Color.foreground
        readonly property color inkDeep: Color.inkDeep
        readonly property color accent: Color.accent
        readonly property int animationDuration: Style.animationDuration
    }

    PopupContentTransition {
        id: glowTransition

        // Keep the border's one-global-duration opening hold, but give the
        // glow its own full-duration fade in both directions.
        duration: root.visualTheme.animationDuration
        delayFactor: 1
    }

    Connections {
        function onArtUrlChanged() {
            artFrame.reloadCoverArt(true);
        }

        function onActivePlayerChanged() {
            artFrame.reloadCoverArt(true);
        }

        target: root
    }

    Connections {
        function onPostTrackChanged() {
            artFrame.reloadCoverArt(true);
        }

        function onIsPlayingChanged() {
            if (root.activePlayer && root.activePlayer.isPlaying)
                artFrame.reloadCoverArt(true);

        }

        target: root.activePlayer
    }

    Item {
        id: indicator

        anchors.fill: parent
        layer.enabled: indicatorGlitch.active
        layer.smooth: false

        Glitch {
            id: indicatorGlitch

            anchors.fill: parent
            root: root.visualTheme
        }

        SquircleSurface {
            id: indicatorSurface

            anchors.fill: parent
            anchors.leftMargin: 0
            anchors.rightMargin: 0
            anchors.topMargin: Style.space(2)
            anchors.bottomMargin: Style.space(4)
            color: indicatorMouse.containsMouse ? Qt.rgba(root.visualTheme.ink.r, root.visualTheme.ink.g, root.visualTheme.ink.b, 0.08) : "transparent"
            radius: root.visualShell ? root.visualShell.contentCornerRadius : 16
            power: root.visualShell ? root.visualShell.contentCornerPower : 4

            Behavior on color {
                ColorAnimation {
                    duration: root.visualTheme.animationDuration
                    easing.type: Easing.InOutCubic
                }

            }

        }

        Row {
            id: indicatorRow

            anchors.centerIn: indicatorSurface
            spacing: Style.space(5)

            OpticalGlyph {
                anchors.verticalCenter: parent.verticalCenter
                text: root.mediaGlyph
                color: root.playing ? root.visualTheme.accent : root.visualTheme.ink
                fontFamily: root.mediaIconFont
                fontSize: Style.font.body
                renderType: Text.QtRendering
                centerPaintedVertically: true
            }

            OpticalGlyph {
                anchors.verticalCenter: parent.verticalCenter
                text: "MEDIA"
                color: root.playing ? root.visualTheme.accent : root.visualTheme.ink
                fontFamily: root.bar.fontFamily
                fontSize: Style.font.bodySmall
                fontLetterSpacing: 1
                fontWeight: Font.Medium
                centerPaintedVertically: true
            }

        }

        MouseArea {
            id: indicatorMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            onEntered: {
                indicatorGlitch.fire(mouseX, mouseY);
                if (root.bar)
                    root.bar.showTooltip(root, root.hasMedia ? (root.title + (root.artist ? " — " + root.artist : "")) : "Media");

            }
            onExited: {
                if (root.bar)
                    root.bar.hideTooltip(root);

            }
            onClicked: function(mouse) {
                root.triggerPress(mouse.button);
            }
            onWheel: function(wheel) {
                if (wheel.angleDelta.y > 0)
                    root.runAction("previous");
                else if (wheel.angleDelta.y < 0)
                    root.runAction("next");
            }
        }

        layer.effect: HoverGlitchEffect {
            beat: indicatorGlitch.beat
            quality: indicatorGlitch.quality
            duration: indicatorGlitch.dur
            seed: indicatorGlitch.seed
            originX: indicatorGlitch.ox
            originY: indicatorGlitch.oy
            splitStrength: indicatorGlitch.split
            accentMix: indicatorGlitch.accentMix
            accent: indicatorGlitch.accent
        }

    }

    KeyboardPanel {
        id: popup

        anchorItem: root
        bar: root.bar
        owner: root
        open: root.popupOpen
        focusTarget: keyCatcher
        alignToFrameRight: true
        frameAttachRight: true
        margin: popup.frameAttached && root.visualShell ? root.visualShell.chromeState.frameThickness : Style.gapsOut
        padding: 0
        paddingTop: Style.space(8)
        paddingRight: -Style.space(4)
        paddingBottom: Style.space(16)
        paddingLeft: -Style.space(2)
        contentWidth: popup.fittedContentWidth(Style.space(448))
        contentHeight: popup.fittedContentHeight(Style.space(144))

        Item {
            id: keyCatcher

            anchors.fill: parent
            focus: true
            Keys.priority: Keys.BeforeItem
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                    root.close();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Space) {
                    root.runAction("playPause");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left) {
                    root.runAction("previous");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right) {
                    root.runAction("next");
                    event.accepted = true;
                }
            }

            RowLayout {
                id: mediaRow

                anchors.fill: parent
                spacing: Style.space(16)

                Item {
                    id: artStack

                    Layout.preferredWidth: Style.space(144)
                    Layout.preferredHeight: Style.space(144)
                    Layout.alignment: Qt.AlignTop | Qt.AlignLeft

                    // Keep the high-opacity center of the blurred copy behind
                    // the artwork. Only the soft tail reaches past artFrame,
                    // avoiding a second, solid-looking squircle around it.
                    ShaderEffectSource {
                        id: glowSource

                        anchors.fill: artFrame
                        anchors.margins: Style.space(16)
                        sourceItem: artFrame
                        live: true
                        visible: root.artUrl !== "" && coverArt.status === Image.Ready && glowTransition.phase > 0.0001
                    }

                    MultiEffect {
                        id: artGlow

                        anchors.fill: glowSource
                        source: glowSource
                        visible: glowSource.visible
                        opacity: glowTransition.progress
                        brightness: 0.35
                        autoPaddingEnabled: true
                        blurEnabled: true
                        blur: 1
                        blurMax: 64
                        blurMultiplier: 0
                        saturation: 0.5
                    }

                    SquircleClipHost {
                        id: artFrame

                        property int coverArtRetryAttempt: 0
                        property int coverArtReloadSerial: 0

                        function reloadCoverArt(resetRetries) {
                            var url = root.artUrl;
                            var serial = ++coverArtReloadSerial;
                            coverArtRetry.stop();
                            if (resetRetries !== false)
                                coverArtRetryAttempt = 0;

                            coverArt.source = "";
                            if (url.length === 0)
                                return ;

                            // Reassign on the next turn so Qt observes a real source
                            // transition even when MPRIS republishes the same URL.
                            Qt.callLater(function() {
                                if (serial === artFrame.coverArtReloadSerial && root.artUrl === url)
                                    coverArt.source = url;

                            });
                        }

                        function scheduleCoverArtRetry() {
                            var delay = MediaModel.artworkRetryDelay(coverArtRetryAttempt);
                            if (delay < 0 || root.artUrl.length === 0)
                                return ;

                            coverArtRetryAttempt += 1;
                            coverArtRetry.interval = delay;
                            coverArtRetry.restart();
                        }

                        anchors.fill: parent
                        root: root.visualShell
                        radius: Style.contentCornerRadius
                        power: root.visualShell ? root.visualShell.contentCornerPower : 4

                        SquircleSurface {
                            anchors.fill: parent
                            visible: root.artUrl === "" || coverArt.status !== Image.Ready
                            color: Qt.rgba(root.visualTheme.ink.r, root.visualTheme.ink.g, root.visualTheme.ink.b, 0.08)
                            radius: artFrame.effectiveRadius
                            power: artFrame.power
                        }

                        Image {
                            id: coverArt

                            anchors.fill: parent
                            source: ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            visible: status === Image.Ready
                            Component.onCompleted: artFrame.reloadCoverArt(true)
                            onStatusChanged: {
                                if (status === Image.Error) {
                                    artFrame.scheduleCoverArtRetry();
                                } else if (status === Image.Ready) {
                                    artFrame.coverArtRetryAttempt = 0;
                                    coverArtRetry.stop();
                                }
                            }
                        }

                        Timer {
                            id: coverArtRetry

                            repeat: false
                            onTriggered: artFrame.reloadCoverArt(false)
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: root.artUrl === "" || coverArt.status !== Image.Ready
                            text: "\uf001"
                            color: root.visualTheme.inkDeep
                            font.pixelSize: Style.space(42)
                            font.family: root.mediaIconFont
                        }

                    }

                }

                ColumnLayout {
                    id: mediaDetails

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Style.space(6)

                    Text {
                        Layout.fillWidth: true
                        text: root.title || "Nothing playing"
                        color: root.visualTheme.ink
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        wrapMode: Text.WordWrap
                        font.family: root.mediaIconFont
                        font.pixelSize: Style.space(20)
                        font.letterSpacing: 1
                        font.weight: Font.Medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: root.artist || "Start media in any MPRIS-capable app"
                        color: root.visualTheme.inkDeep
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        font.family: root.mediaIconFont
                        font.pixelSize: Style.space(13)
                        font.letterSpacing: 1.5
                    }

                    Item {
                        Layout.fillHeight: true
                        Layout.minimumHeight: 0
                    }

                    Row {
                        id: controls

                        Layout.alignment: Qt.AlignLeft | Qt.AlignBottom
                        spacing: Style.space(8)

                        Button {
                            iconText: "󰒮"
                            shell: root.visualShell
                            fontFamily: root.mediaIconFont
                            foreground: root.visualTheme.ink
                            accent: root.visualTheme.accent
                            enabled: root.canGoPrevious
                            implicitHeight: Style.space(36)
                            implicitWidth: implicitHeight + Style.space(4)
                            onClicked: root.runAction("previous")
                        }

                        Button {
                            iconText: root.playing ? "\uf04c" : "\uf04b"
                            shell: root.visualShell
                            fontFamily: root.mediaIconFont
                            foreground: root.visualTheme.ink
                            accent: root.visualTheme.accent
                            enabled: root.canPlayPause
                            implicitHeight: Style.space(36)
                            implicitWidth: implicitHeight + Style.space(12)
                            onClicked: root.runAction("playPause")
                        }

                        Button {
                            iconText: "󰒭"
                            shell: root.visualShell
                            fontFamily: root.mediaIconFont
                            foreground: root.visualTheme.ink
                            accent: root.visualTheme.accent
                            enabled: root.canGoNext
                            implicitHeight: Style.space(36)
                            implicitWidth: implicitHeight + Style.space(4)
                            onClicked: root.runAction("next")
                        }

                    }

                }

            }

        }

    }

}
