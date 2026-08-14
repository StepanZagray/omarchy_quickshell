import QtQuick
import "../fx"
import "../popups"
import "../services"

// Aether detail with three modes:
//   BLUEPRINTS — saved aether palettes (apply on Enter)
//   WALLHAVEN  — top wallpapers from wallhaven.cc with material toggle
//   THEMES     — omarchy themes with swatch strips
// Tab cycles modes; ↑/↓/Tab move through the visible content; Enter
// applies the focused item. ESC collapses (handled by OmniMenu).
Item {
    id: body
    required property var root
    required property var shell
    width: parent ? parent.width : 0

    signal close()

    implicitHeight: col.implicitHeight + 8
    property bool searchableWallhaven: false

    // ---------- Mode ----------
    property string mode: "blueprints"   // "blueprints" | "wallhaven" | "themes"
    readonly property var _modes: ["blueprints", "wallhaven", "themes"]
    readonly property int _modeIndex: _modes.indexOf(mode)

    // ---------- Auxiliary sources ----------
    WallhavenSource {
        id: wallhaven
        shell: body.shell
        active: body.mode === "wallhaven"
    }
    Themes {
        id: themes
        active: body.mode === "themes"
    }

    onModeChanged: {
        body.kbdIndex = body._headerCount;
        if (mode === "blueprints" && body.shell && body.shell.aetherState.aetherBlueprints.length === 0)
            body.shell.aetherState.refreshAetherBlueprints();
        else if (mode === "wallhaven" && wallhaven.items.length === 0)
            wallhaven.refresh();
        else if (mode === "themes" && !themes.loaded)
            themes.refresh();
    }

    Component.onCompleted: {
        if (body.shell && body.shell.aetherState.aetherBlueprints.length === 0)
            body.shell.aetherState.refreshAetherBlueprints();
    }

    // ---------- Lists per mode ----------
    readonly property var _bps: body.shell ? body.shell.aetherState.aetherBlueprints.slice(0, 6) : []
    readonly property var _wallhavenItems: wallhaven.items.slice(0, 8)
    readonly property var _themes: themes.items.slice(0, 8)

    // ---------- Keyboard ----------
    // Layout: 0..2 = tab chips, 3..N+2 = mode-specific content rows.
    readonly property int _headerCount: 3
    readonly property int _contentCount: {
        if (mode === "blueprints") return _bps.length + 1;       // +1 for RANDOM
        if (mode === "wallhaven")  return _wallhavenItems.length + 1; // +1 for MATERIAL toggle
        if (mode === "themes")     return _themes.length;
        return 0;
    }
    readonly property int _kbdMax: _headerCount + _contentCount
    property int kbdIndex: _headerCount   // start on first content row

    function _setMode(idx) { body.mode = body._modes[idx]; }

    function kbdHandle(event) {
        const k = event.key;
        const n = body._kbdMax;
        if (n === 0) return false;
        // Tab always cycles modes for predictable section switching.
        if (k === Qt.Key_Tab) {
            const next = (body._modeIndex + 1) % body._modes.length;
            body._setMode(next);
            return true;
        }
        if (k === Qt.Key_Backtab) {
            const prev = (body._modeIndex - 1 + body._modes.length) % body._modes.length;
            body._setMode(prev);
            return true;
        }
        // M toggles material extraction in wallhaven mode.
        if (k === Qt.Key_M && body.mode === "wallhaven") {
            wallhaven.material = !wallhaven.material;
            return true;
        }
        if (k === Qt.Key_R && body.mode === "wallhaven") {
            wallhaven.refresh();
            return true;
        }
        if (body.mode === "wallhaven" && body.searchableWallhaven) {
            if (k === Qt.Key_Backspace) {
                if (wallhaven.query.length > 0)
                    wallhaven.query = wallhaven.query.slice(0, -1);
                return true;
            }
            if (event.text && event.text.length === 1) {
                const ch = event.text;
                if (ch.charCodeAt(0) >= 32 && ch.charCodeAt(0) !== 127) {
                    wallhaven.query += ch;
                    return true;
                }
            }
        }
        if (k === Qt.Key_Up) {
            body.kbdIndex = Math.max(0, body.kbdIndex - 1);
            return true;
        }
        if (k === Qt.Key_Down) {
            body.kbdIndex = Math.min(n - 1, body.kbdIndex + 1);
            return true;
        }
        if (k === Qt.Key_Left) {
            if (body.kbdIndex < body._headerCount && body.kbdIndex > 0) {
                body.kbdIndex--;
                body._setMode(body.kbdIndex);
            } else {
                body.kbdIndex = Math.max(0, body.kbdIndex - 1);
            }
            return true;
        }
        if (k === Qt.Key_Right) {
            if (body.kbdIndex < body._headerCount - 1) {
                body.kbdIndex++;
                body._setMode(body.kbdIndex);
            } else {
                body.kbdIndex = Math.min(n - 1, body.kbdIndex + 1);
            }
            return true;
        }
        if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
            body._activateAt(body.kbdIndex);
            return true;
        }
        return false;
    }

    function _activateAt(i) {
        body.kbdIndex = i;
        if (i < body._headerCount) {
            body._setMode(i);
            return;
        }
        const ci = i - body._headerCount;
        if (body.mode === "blueprints") {
            if (ci < body._bps.length) {
                if (body.shell) body.shell.aetherState.applyAetherBlueprint(body._bps[ci].name);
                body.close();
            } else {
                if (body.shell) body.shell.run("sh -c 'aether --generate \"$(aether --random-wallpaper)\"'");
                body.close();
            }
        } else if (body.mode === "wallhaven") {
            if (ci === 0) {
                wallhaven.material = !wallhaven.material;
            } else if (ci - 1 < body._wallhavenItems.length) {
                wallhaven.applyItem(body._wallhavenItems[ci - 1]);
                body.close();
            }
        } else if (body.mode === "themes") {
            if (ci < body._themes.length) {
                const t = body._themes[ci];
                if (t && body.shell) {
                    body.shell.run("sh -c 'setsid -f uwsm-app -- omarchy-theme-set \"$1\" >/dev/null 2>&1' sh "
                                 + JSON.stringify(t.themeName));
                }
                body.close();
            }
        }
    }

    // ---------- Layout ----------
    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 6
        spacing: 10

        // Tab row
        Row {
            width: parent.width
            spacing: 6
            Repeater {
                model: [
                    { label: "BLUEPRINTS", key: "blueprints" },
                    { label: "WALLHAVEN",  key: "wallhaven" },
                    { label: "THEMES",     key: "themes" }
                ]
                delegate: QuickButton {
                    required property var modelData
                    required property int index
                    root: body.root
                    label: modelData.label
                    selected: body.mode === modelData.key || body.kbdIndex === index
                    onClicked: body._setMode(index)
                }
            }
        }

        // Sub-line
        Text {
            text: {
                if (body.mode === "blueprints")
                    return body.shell && body.shell.aetherState.aetherLoading
                           ? "LOADING…"
                           : (body.shell
                              ? (body.shell.aetherState.aetherBlueprints.length + " BLUEPRINTS")
                              : "—");
                if (body.mode === "wallhaven") {
                    const m = wallhaven.material ? "MATERIAL" : "NORMAL";
                    const q = wallhaven.query.length > 0 ? "  ·  “" + wallhaven.query + "”" : "";
                    return wallhaven.loading
                           ? "LOADING…  ·  " + m
                           : (wallhaven.items.length + " WALLPAPERS  ·  " + m + q);
                }
                return themes.running ? "LOADING…"
                                      : (themes.items.length + " THEMES");
            }
            color: body.root.inkDeep
            font.family: body.root.mono
            font.pixelSize: 10
            font.letterSpacing: 2
        }

        // ---------- BLUEPRINTS ----------
        Column {
            visible: body.mode === "blueprints"
            width: parent.width
            spacing: 8

            Repeater {
                model: body._bps
                delegate: SquircleRect {
                    required property var modelData
                    required property int index
                    readonly property bool kbdFocused: body.kbdIndex === (body._headerCount + index)
                    width: col.width
                    height: 36
                    root: body.root
                    color: kbdFocused ? body.root.rowSel
                                      : rowMouse.containsMouse ? body.root.rowHi : "transparent"
                    borderColor: kbdFocused ? body.root.seal : body.root.sep
                    borderWidth: kbdFocused ? 2 : 1
                    Behavior on color        { ColorAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                    Behavior on borderColor { ColorAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                    Behavior on borderWidth { NumberAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }

                    Row {
                        id: swatchRow
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater {
                            model: (modelData.colors || []).slice(0, 8)
                            delegate: SquircleRect {
                                required property string modelData
                                width: 10; height: 10
                                root: body.root
                                color: modelData
                                borderColor: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.10)
                                borderWidth: 1
                            }
                        }
                    }
                    Text {
                        anchors.left: swatchRow.right
                        anchors.right: lightTag.left
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.name || "untitled"
                        elide: Text.ElideRight
                        color: body.root.ink
                        font.family: body.root.mono
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    Text {
                        id: lightTag
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.lightMode ? "LIGHT" : "DARK"
                        color: body.root.inkDeep
                        font.family: body.root.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.5
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            body._activateAt(body._headerCount + index);
                        }
                    }
                }
            }

            QuickButton {
                root: body.root
                glyph: ""
                label: "RANDOM"
                selected: body.kbdIndex === (body._headerCount + body._bps.length)
                onClicked: {
                    if (body.shell) body.shell.run("sh -c 'aether --generate \"$(aether --random-wallpaper)\"'");
                    body.close();
                }
            }
        }

        // ---------- WALLHAVEN ----------
        Column {
            visible: body.mode === "wallhaven"
            width: parent.width
            spacing: 8

            Text {
                visible: body.searchableWallhaven
                width: parent.width
                text: wallhaven.query.length > 0
                      ? "SEARCH · " + wallhaven.query + "_"
                      : "TYPE TO SEARCH WALLHAVEN"
                color: body.root.inkDeep
                font.family: body.root.mono
                font.pixelSize: 10
                font.letterSpacing: 1.5
            }

            // Material toggle as the first focusable item in this mode.
            QuickButton {
                root: body.root
                glyph: wallhaven.material ? "" : ""
                label: wallhaven.material ? "MATERIAL · ON" : "MATERIAL · OFF"
                selected: body.kbdIndex === body._headerCount
                onClicked: wallhaven.material = !wallhaven.material
            }

            Grid {
                width: parent.width
                columns: 4
                rowSpacing: 8
                columnSpacing: 8
                Repeater {
                    model: body._wallhavenItems
                    delegate: SquircleRect {
                        required property var modelData
                        required property int index
                        readonly property bool kbdFocused: body.kbdIndex === (body._headerCount + 1 + index)
                        readonly property real cellW: (parent.width - 24) / 4
                        width: cellW
                        height: cellW * 0.62
                        root: body.root
                        color: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.05)
                        borderColor: kbdFocused || whMouse.containsMouse ? body.root.seal : body.root.sep
                        borderWidth: kbdFocused ? 2 : 1
                        clipContents: true
                        Behavior on borderColor { ColorAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                        Behavior on borderWidth { NumberAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }

                        Image {
                            anchors.fill: parent
                            anchors.margins: 1
                            source: wallhaven.thumbPathFor(modelData)
                                    ? "file://" + wallhaven.thumbPathFor(modelData)
                                    : (modelData.thumb || "")
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            sourceSize.width: 320
                            sourceSize.height: 200
                        }
                        MouseArea {
                            id: whMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: body._activateAt(body._headerCount + 1 + index)
                        }
                    }
                }
            }

            Text {
                visible: !wallhaven.loading && body._wallhavenItems.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "NO WALLPAPERS — TAP REFRESH (R)"
                color: body.root.inkDeep
                font.family: body.root.mono
                font.pixelSize: 10
                font.letterSpacing: 2
                opacity: 0.6
            }
        }

        // ---------- THEMES ----------
        Column {
            visible: body.mode === "themes"
            width: parent.width
            spacing: 6

            Repeater {
                model: body._themes
                delegate: SquircleRect {
                    required property var modelData
                    required property int index
                    readonly property bool kbdFocused: body.kbdIndex === (body._headerCount + index)
                    width: col.width
                    height: 36
                    root: body.root
                    color: modelData.isActive
                           ? body.root.rowSel
                           : kbdFocused ? body.root.rowSel
                                        : themeMouse.containsMouse ? body.root.rowHi : "transparent"
                    borderColor: kbdFocused || modelData.isActive ? body.root.seal : body.root.sep
                    borderWidth: kbdFocused ? 2 : 1
                    Behavior on color        { ColorAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                    Behavior on borderColor { ColorAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }
                    Behavior on borderWidth { NumberAnimation { duration: body.root.animationDuration; easing.type: Easing.InOutCubic } }

                    Row {
                        id: themeSwatchRow
                        anchors.left: parent.left
                        anchors.leftMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Repeater {
                            model: (modelData.swatches || []).slice(0, 8)
                            delegate: SquircleRect {
                                required property string modelData
                                width: 10; height: 10
                                root: body.root
                                color: modelData
                                borderColor: Qt.rgba(body.root.ink.r, body.root.ink.g, body.root.ink.b, 0.10)
                                borderWidth: 1
                            }
                        }
                    }
                    Text {
                        anchors.left: themeSwatchRow.right
                        anchors.right: activeTag.left
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.themeName || modelData.title
                        elide: Text.ElideRight
                        color: body.root.ink
                        font.family: body.root.mono
                        font.pixelSize: 11
                        font.weight: Font.Medium
                    }
                    Text {
                        id: activeTag
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.isActive ? "ACTIVE" : ""
                        color: body.root.seal
                        font.family: body.root.mono
                        font.pixelSize: 9
                        font.letterSpacing: 1.5
                        font.weight: Font.Medium
                    }
                    MouseArea {
                        id: themeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            body._activateAt(body._headerCount + index);
                        }
                    }
                }
            }

            Text {
                visible: themes.loaded && body._themes.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: "NO THEMES FOUND"
                color: body.root.inkDeep
                font.family: body.root.mono
                font.pixelSize: 10
                font.letterSpacing: 2
                opacity: 0.6
            }
        }
    }
}
