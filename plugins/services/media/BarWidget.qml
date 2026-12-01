import qs.fx
import "MediaModel.js" as MediaModel
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire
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
    // The node this player is actually pushing audio through. Service.qml
    // already binds it with a PwObjectTracker, so the monitor can attach
    // straight to it; when the player has no matching stream (a browser tab
    // that has not started, a stale MPRIS entry) the monitor stays idle and
    // the strip sits at rest rather than reporting somebody else's audio.
    readonly property var mediaStream: mediaService ? mediaService.activeStream : null
    // What the strip actually meters. Prefer the player's own stream; fall
    // back to the sink when it cannot be matched — plenty of apps name their
    // PipeWire stream nothing like their MPRIS identity, and metering total
    // output (which can catch a notification chime) beats a strip that sits
    // dead whenever the match misses.
    readonly property var meteredNode: root.mediaStream || (Pipewire.ready ? Pipewire.defaultAudioSink : null)
    readonly property var visualTheme: visualShell && visualShell.chromeTheme ? visualShell.chromeTheme : fallbackVisualTheme
    // Bar.qml sizes the open-panel mark off this, and the contract is that it
    // tracks what the module paints (tests/underline-contract.sh).
    readonly property real openPanelIndicatorWidth: indicatorRow.implicitWidth
    property bool panelOpen: false
    property bool popoutSwitchClosing: false
    // KeyboardPanel covers the bar while another panel is open and forwards
    // toolbar clicks through Bar.clickTargets. Keep this custom-painted media
    // button in that registry just like WidgetButton/BarIconButton instances.
    property var registeredBar: null
    readonly property bool opened: panelOpen

    function open() {
        panelOpen = true;
    }

    function close() {
        panelOpen = false;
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
            panelOpen = !panelOpen;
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

    // Panel presentation source: omarchy_quickshell@0584eb5, MediaPopup.qml.
    // MPRIS discovery and actions remain owned by Quattro's media service.
    moduleName: "omarchy.media"
    onBarChanged: syncClickRegistration()
    Component.onCompleted: {
        syncClickRegistration();
        glowTransition.stopAt(panelOpen ? 1 : 0);
    }
    Component.onDestruction: {
        if (registeredBar && registeredBar.unregisterClickTarget)
            registeredBar.unregisterClickTarget(root);

    }
    visible: true
    // This button is hand-rolled rather than a WidgetButton, so it has to
    // repeat the bar's icon slot by hand: without the floor it measures just
    // its glyph plus padding and comes out narrower than its neighbours.
    implicitWidth: Math.max(Style.bar.iconSlot, indicatorRow.implicitWidth + Style.space(14))
    implicitHeight: barSize
    onPanelOpenChanged: {
        if (panelOpen) {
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

    // Only runs while the panel is open: a peak monitor is a live PipeWire
    // subscription, and the strip is the only thing that reads it.
    // Service.qml binds the per-app streams; the sink needs its own tracker
    // for the fallback path, and Quickshell tolerates an empty list.
    PwObjectTracker {
        objects: root.meteredNode ? [root.meteredNode] : []
    }

    PwNodePeakMonitor {
        id: peakMonitor

        node: root.meteredNode
        // Only the PeakBands fallback reads this; keep the subscription
        // closed while the real analyser is doing the work.
        enabled: spectrumBands.failed && root.panelOpen && !!root.meteredNode
    }

    // The strip's band source. SpectrumBands is a real FFT of the default
    // sink's monitor (bin/omarchy-spectrum), so each column is a measured
    // frequency band. It runs only while the panel is open and something is
    // playing; the analyser goes quiet on silence by itself.
    SpectrumBands {
        id: spectrumBands

        bandCount: 26
        running: root.panelOpen && root.hasMedia && root.playing
    }

    // Fallback only: if the analyser cannot run on this machine (no C
    // compiler or pw-record), synthesise a silhouette from the peak monitor
    // instead of showing a dead strip. Read Ui/PeakBands.qml before trusting
    // that shape — the level is measured, the per-band detail is not.
    PeakBands {
        id: peakBands

        level: spectrumBands.failed && peakMonitor.enabled && root.playing ? peakMonitor.peak : 0
        running: spectrumBands.failed && root.panelOpen && root.hasMedia
    }

    PanelContentTransition {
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
            anchors.topMargin: Style.space(3)
            anchors.bottomMargin: Style.space(3)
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

            anchors.horizontalCenter: indicatorSurface.horizontalCenter
            // Placed, not center-anchored: see Ui/WidgetButton.qml.
            y: indicatorSurface.y
            height: indicatorSurface.height
            spacing: 0

            OpticalGlyph {
                height: indicatorRow.height
                text: root.mediaGlyph
                color: root.playing ? root.visualTheme.accent : root.visualTheme.ink
                fontFamily: root.mediaIconFont
                fontSize: Style.font.body
                renderType: Text.QtRendering
                centerPaintedVertically: true
                transform: Translate { x: 1 }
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
        open: root.panelOpen
        focusTarget: keyCatcher
        alignToFrameRight: true
        frameAttachRight: true
        margin: popup.frameAttached && root.visualShell ? root.visualShell.chromeState.frameThickness : Style.gapsOut
        paddingTop: Style.space(8)
        // Tuned against the frame join; see Ui/KeyboardPanel.
        paddingRight: popup.frameAttached ? -Style.space(16) : popup.padding
        paddingBottom: Style.space(16)
        paddingLeft: popup.frameAttached ? -Style.space(2) : popup.padding
        contentWidth: popup.fittedContentWidth(Style.space(428))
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

                    ArtworkGlow {
                        id: artGlow

                        anchors.fill: artFrame
                        sourceItem: artFrame
                        radius: artFrame.effectiveRadius
                        power: artFrame.power
                        visible: root.artUrl !== "" && coverArt.status === Image.Ready && glowTransition.phase > 0.0001
                        // Half strength: the strip below carries the same
                        // glow, and two full-strength sources would fight.
                        opacity: glowTransition.progress * 0.5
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

                    MarqueeText {
                        id: mediaTitle

                        Layout.fillWidth: true
                        Layout.minimumWidth: 0
                        text: root.title || "Nothing playing"
                        color: root.visualTheme.ink
                        fontFamily: root.mediaIconFont
                        fontSize: Style.space(20)
                        fontLetterSpacing: 0
                        fontWeight: Font.Medium
                        animate: root.panelOpen
                        animationDuration: root.visualTheme.animationDuration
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

                    // The column's slack sits ABOVE the strip, so title and
                    // artist stay one block at the top and the strip groups
                    // with the transport row it reports on.
                    Item {
                        Layout.fillHeight: true
                        Layout.minimumHeight: 0
                    }

                    SoundVisualizer {
                        id: levels

                        // "mirror": stems fanned about a centre axis.
                        variant: "mirror"
                        // Dials every pass together, so the falloff keeps its
                        // shape and only its brightness changes.
                        stemGlow: root.hasMedia ? glowTransition.progress * 0.7 : 0
                        Layout.fillWidth: true
                        // 44 keeps the mirror's axis and the ladder's rows on
                        // whole pixels; the extra comes out of this column's
                        // slack above the strip.
                        Layout.preferredHeight: Style.space(44)
                        // The cover fixes the row at 144px, so at a large font
                        // scale the two text lines can crowd the column. Let
                        // the strip give way rather than push the buttons out.
                        Layout.minimumHeight: Style.space(14)
                        Layout.maximumHeight: Style.space(44)
                        Layout.bottomMargin: Style.space(2)
                        foreground: root.visualTheme.ink
                        accentHigh: root.visualTheme.accent
                        levels: spectrumBands.failed ? peakBands.bands : spectrumBands.bands
                        active: root.playing
                        available: root.hasMedia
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
