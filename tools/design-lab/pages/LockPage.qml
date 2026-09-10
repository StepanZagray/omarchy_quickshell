// Lock screen directions, rendered with the production plugins/lock/LockView.
//
// Every tile is a real LockView at the laptop's logical size (1600x1000),
// scaled down, so what is being compared is the composition on a real screen
// rather than a control sitting in a box. The four columns are the `variant`
// values LockView ships; adopting one means setting that variant at the call
// sites in plugins/lock/Service.qml.
//
// The clock is posed at a deliberately worst-case value — the longest weekday
// and month names, and the four widest digits — so a still capture shows the
// layout at its widest rather than at a flattering one.
//
//   DESIGN_LAB_PAGE=lock bin/omarchy-design-lab
//   DESIGN_LAB_PAGE=lock DESIGN_LAB_VARIANT=error bin/omarchy-design-lab
//   DESIGN_LAB_PAGE=lock DESIGN_LAB_VARIANT=ledger bin/omarchy-design-lab
//   tools/design-lab/render-headless.sh -p lock -W 1220 -H 972 -o /tmp/lock.png
//
// DESIGN_LAB_VARIANT accepts, in any order, hyphen-separated tokens:
//   a state — typing | error | auth   (default: idle)
//   a variant name — stack | plate | ledger | hud, which shows that one
//   direction alone at near-full size instead of the four-up sheet.
import QtQuick
import Quickshell
import qs.Commons
import qs.Ui

Item {
    id: page

    readonly property string pageTitle: "lock screen — directions"
    property string capturePreset: ""

    // eDP-2 is 2560x1600 at scale 1.6; this is what LockView actually gets.
    readonly property int screenWidth: 1600
    readonly property int screenHeight: 1000
    readonly property real sheetScale: 0.36
    readonly property real soloScale: 0.82

    readonly property int margin: Style.space(24)
    readonly property int gap: Style.space(20)
    readonly property int headerHeight: Style.space(58)
    readonly property int captionHeight: Style.space(48)
    readonly property int tileWidth: Math.round(screenWidth * sheetScale)
    readonly property int tileHeight: Math.round(screenHeight * sheetScale)

    readonly property var variantNames: ["stack", "plate", "ledger", "hud"]
    readonly property var stateNames: ["typing", "error", "auth"]
    readonly property var presetTokens: String(capturePreset).toLowerCase().split("-").filter(function (token) {
        return token.length > 0;
    })
    readonly property string soloVariant: {
        for (var i = 0; i < presetTokens.length; i++)
            if (variantNames.indexOf(presetTokens[i]) >= 0)
                return presetTokens[i];
        return "";
    }
    readonly property string poseState: {
        for (var i = 0; i < presetTokens.length; i++)
            if (stateNames.indexOf(presetTokens[i]) >= 0)
                return presetTokens[i];
        return "idle";
    }

    // Held still so two captures of the same variant differ only where the
    // design does. Wednesday 24 September is the widest weekday/month pair in
    // English; 23:47 is four wide digits plus the colon.
    readonly property var poseNow: new Date(2025, 8, 24, 23, 47)
    readonly property string posePassword: poseState === "typing" ? "correcthorsebattery" : ""
    readonly property string poseFailure: poseState === "error" ? "Authentication failed" : ""
    readonly property bool poseAuth: poseState === "auth"
    readonly property int poseAttempts: poseState === "error" ? 3 : 0
    readonly property string poseLabel: poseState.toUpperCase() + "  ·  23:47 WED 24 SEP  ·  FINGERPRINT ENROLLED"

    // The lock reads the live wallpaper through the same symlink the service
    // resolves, so legibility is judged against the picture actually behind it.
    readonly property string wallpaperPath: Quickshell.env("HOME") + "/.local/state/omarchy/current/background"

    readonly property var looks: ({
        "stack": {
            marker: "01",
            title: "Stack",
            blurb: "The field stays exactly where it is today; the readout lands above it. Smallest change, no new object on screen."
        },
        "plate": {
            marker: "02",
            title: "Plate",
            blurb: "Readout and field share one glass card with the shell's frame radius, so the lock reads like a panel rather than text on a photo."
        },
        "ledger": {
            marker: "03",
            title: "Ledger",
            blurb: "Left margin, one shared edge, a masthead rule over the time. Most editorial, and the only one that abandons the centre."
        },
        "hud": {
            marker: "04",
            title: "HUD",
            blurb: "Time to the corner at half size, field alone at the optical centre. Chrome at the edges, input in the middle."
        }
    })

    implicitWidth: soloVariant.length > 0
        ? margin * 2 + Math.round(screenWidth * soloScale)
        : margin * 2 + tileWidth * 2 + gap
    implicitHeight: soloVariant.length > 0
        ? margin * 2 + headerHeight + Style.space(14) + Math.round(screenHeight * soloScale) + Style.space(8) + captionHeight
        : margin * 2 + headerHeight + Style.space(14) + (tileHeight + Style.space(8) + captionHeight) * 2 + gap

    Column {
        anchors.fill: parent
        anchors.margins: page.margin
        spacing: Style.space(14)

        Column {
            width: parent.width
            height: page.headerHeight
            spacing: Style.spacing.xs

            Text {
                text: "LOCK SCREEN"
                color: Color.foreground
                opacity: 0.82
                font.family: Style.font.family
                font.pixelSize: Style.font.title
                font.bold: true
                font.letterSpacing: Style.spaceReal(2)
            }

            Text {
                text: page.poseLabel
                color: Color.foreground
                opacity: 0.4
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                font.letterSpacing: Style.spaceReal(1.2)
            }
        }

        // ------------------------------------------------------- four-up
        Grid {
            visible: page.soloVariant === ""
            columns: 2
            spacing: page.gap

            Repeater {
                model: page.variantNames

                LockTile {
                    required property string modelData

                    variantName: modelData
                    marker: page.looks[modelData].marker
                    titleText: page.looks[modelData].title
                    blurb: page.looks[modelData].blurb
                    screenScale: page.sheetScale
                    captionSpace: page.captionHeight
                    backgroundPath: page.wallpaperPath
                    poseNow: page.poseNow
                    posePassword: page.posePassword
                    poseFailure: page.poseFailure
                    poseAuth: page.poseAuth
                    poseAttempts: page.poseAttempts
                    // Four live fields would fight over the keyboard; the
                    // sheet is for composition, the solo view for the cursor.
                    interactive: false
                }
            }
        }

        // ----------------------------------------------------------- solo
        LockTile {
            visible: page.soloVariant !== ""
            variantName: page.soloVariant === "" ? "stack" : page.soloVariant
            marker: page.soloVariant === "" ? "" : page.looks[page.soloVariant].marker
            titleText: page.soloVariant === "" ? "" : page.looks[page.soloVariant].title
            blurb: page.soloVariant === "" ? "" : page.looks[page.soloVariant].blurb
            screenScale: page.soloScale
            captionSpace: page.captionHeight
            backgroundPath: page.wallpaperPath
            poseNow: page.poseNow
            posePassword: page.posePassword
            poseFailure: page.poseFailure
            poseAuth: page.poseAuth
            poseAttempts: page.poseAttempts
            interactive: true
        }
    }

    component LockTile: Column {
        id: tile

        required property string variantName
        required property string marker
        required property string titleText
        required property string blurb
        required property real screenScale
        required property int captionSpace
        required property string backgroundPath
        required property var poseNow
        required property string posePassword
        required property string poseFailure
        required property bool poseAuth
        required property int poseAttempts
        required property bool interactive

        readonly property int viewportWidth: Math.round(1600 * screenScale)
        readonly property int viewportHeight: Math.round(1000 * screenScale)

        spacing: Style.space(8)

        Item {
            width: tile.viewportWidth
            height: tile.viewportHeight
            clip: true

            // Loaded by absolute path rather than imported: the lab reaches
            // the shell through symlinks, and an import across one resolves
            // outside the lab root, where LockView can no longer see its own
            // sibling LockField. CalendarPage loads CalendarBody the same way.
            Loader {
                id: view

                function reload() {
                    setSource(Util.fileUrl(Quickshell.shellDir + "/../../plugins/lock/LockView.qml"), {
                        "variant": tile.variantName,
                        "backgroundPath": tile.backgroundPath,
                        "backgroundVersion": 1,
                        "loadBackground": true,
                        "fingerprintConfigured": true,
                        "now": tile.poseNow,
                        "passwordText": tile.posePassword,
                        "failureMessage": tile.poseFailure,
                        "authenticatingPassword": tile.poseAuth,
                        "failedAttempts": tile.poseAttempts,
                        "inputEnabled": tile.interactive
                    });
                }

                // The lock is built for a whole output, so it is instantiated
                // at one and scaled here rather than squeezed into the tile —
                // a shrunken 1600px composition is the thing under review, a
                // reflowed 600px one is not.
                width: 1600
                height: 1000
                transformOrigin: Item.TopLeft
                scale: tile.screenScale
                // setSource takes initial values, not bindings, and the page
                // learns its capture preset only after the tile is built, so
                // the view is rebuilt whenever the pose changes.
                onPoseKeyChanged: reload()
                Component.onCompleted: reload()

                readonly property string poseKey: tile.variantName + "|" + tile.posePassword
                    + "|" + tile.poseFailure + "|" + tile.poseAuth + "|" + tile.poseAttempts
                    + "|" + tile.interactive
            }
        }

        Column {
            width: tile.viewportWidth
            height: tile.captionSpace
            spacing: Style.spacing.xxs

            Text {
                text: tile.marker + "  " + tile.titleText.toUpperCase()
                color: Color.foreground
                font.family: Style.font.family
                font.pixelSize: Style.font.subtitle
                font.weight: Font.DemiBold
                font.letterSpacing: Style.spaceReal(1.3)
            }

            Text {
                width: parent.width
                text: tile.blurb
                color: Color.foreground
                opacity: 0.55
                wrapMode: Text.Wrap
                font.family: Style.font.family
                font.pixelSize: Style.font.caption
                lineHeight: 1.1
            }
        }
    }
}
