import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Ui

// Compact language picker for the keyboard-layout bar widget. KeyboardPanel's
// default top-bar placement attaches this card to the frame's upper-right
// corner, matching the other right-side toolbar panels.
Panel {
  id: root

  property var anchorItem: null
  property var hostWidget: null
  property int cursorIndex: 0
  property bool cursorActive: false

  readonly property var barIdentity: hostWidget || root
  readonly property var options: hostWidget ? hostWidget.layoutOptions : []
  readonly property int activeIndex: hostWidget ? hostWidget.activeLayoutIndex : 0
  readonly property string activeLabel: hostWidget ? hostWidget.layoutLabel : ""
  readonly property color foreground: bar ? bar.barForeground : Color.foreground
  readonly property color accent: bar && bar.shell ? bar.shell.chromeTheme.accent2 : Color.accent2
  readonly property color dim: Qt.darker(foreground, 1.4)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  moduleName: "omarchy.keyboard-layout"
  ipcTarget: "omarchy.keyboard-layout"
  manageIpc: false

  function normalizedIndex(index) {
    if (options.length === 0) return 0
    return Math.max(0, Math.min(Math.round(Number(index) || 0), options.length - 1))
  }

  function resetCursor() {
    cursorIndex = normalizedIndex(activeIndex)
    cursorActive = false
  }

  function moveCursor(delta) {
    if (options.length === 0) return
    if (!cursorActive) {
      cursorIndex = normalizedIndex(activeIndex)
      cursorActive = true
      return
    }

    cursorIndex = (cursorIndex + delta + options.length) % options.length
  }

  function activateIndex(index) {
    if (!hostWidget || index < 0 || index >= options.length) return
    hostWidget.selectLayout(index)
  }

  function activateCursor() {
    if (cursorActive) activateIndex(cursorIndex)
  }

  function switchToAdjacentPanel(direction) {
    if (bar && hostWidget && typeof bar.switchPanelFrom === "function")
      bar.switchPanelFrom(hostWidget, direction)
  }

  function scrollCursorIntoView() {
    if (!cursorActive) return
    const row = layoutRepeater.itemAt(cursorIndex)
    if (!row) return

    const rowTop = layoutList.y + row.y
    const rowBottom = rowTop + row.height
    if (rowTop < panelFlick.contentY)
      panelFlick.contentY = rowTop
    else if (rowBottom > panelFlick.contentY + panelFlick.height)
      panelFlick.contentY = Math.min(panelFlick.contentHeight - panelFlick.height, rowBottom - panelFlick.height)
  }

  function open() {
    if (hostWidget) hostWidget.refresh()
    resetCursor()
    controller.show()
  }

  function close() {
    controller.hide()
  }

  function toggle() {
    opened ? close() : open()
  }

  onActiveIndexChanged: if (!cursorActive) cursorIndex = normalizedIndex(activeIndex)
  onOptionsChanged: cursorIndex = normalizedIndex(cursorIndex)
  onCursorIndexChanged: Qt.callLater(scrollCursorIntoView)

  KeyboardPanel {
    id: panel

    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(panelColumn.implicitHeight, Style.space(480))

    PanelKeyCatcher {
      id: keyCatcher

      anchors.fill: parent
      onMoveRequested: function(dx, dy) { root.moveCursor(dy !== 0 ? dy : dx) }
      onActivateRequested: root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchToAdjacentPanel(direction) }

      Flickable {
        id: panelFlick

        anchors.fill: parent
        contentWidth: width
        contentHeight: panelColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar {
          policy: panelFlick.contentHeight > panelFlick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }

        Column {
          id: panelColumn

          width: panelFlick.width
          spacing: Style.space(14)

          PanelHero {
            width: parent.width
            title: "Keyboard language"
            meta: "Select input language"
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: Component {
              BorderSurface {
                implicitWidth: Style.space(42)
                implicitHeight: Style.space(42)
                radius: root.bar && root.bar.shell ? root.bar.shell.contentCornerRadius : Style.cornerRadius
                color: Util.alpha(root.accent, 0.14)
                borderSpec: Border.flat(Util.alpha(root.accent, 0.55), 1)

                Text {
                  anchors.centerIn: parent
                  text: root.activeLabel || "—"
                  color: root.accent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.title
                  font.bold: true
                }
              }
            }
          }

          PanelSeparator {
            foreground: root.foreground
          }

          Column {
            id: layoutList

            width: parent.width
            spacing: Style.spacing.md

            PanelSectionHeader {
              width: parent.width
              text: "LAYOUTS"
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            Repeater {
              id: layoutRepeater

              model: root.options

              Button {
                required property var modelData
                required property int index

                width: layoutList.width
                text: modelData.description
                iconText: modelData.label
                selected: index === root.activeIndex
                hasCursor: root.cursorActive && index === root.cursorIndex
                foreground: root.foreground
                accent: root.accent
                fontFamily: root.fontFamily
                fontSize: Style.font.body
                iconSize: Style.font.bodySmall
                leftAlign: true
                focusable: false
                verticalPadding: Style.space(8)
                onClicked: root.activateIndex(index)
              }
            }

            Text {
              visible: root.options.length === 0
              width: parent.width
              text: "Configured keyboard layouts are unavailable."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              horizontalAlignment: Text.AlignHCenter
              wrapMode: Text.WordWrap
              topPadding: Style.space(10)
              bottomPadding: Style.space(10)
            }
          }

        }
      }
    }
  }
}
