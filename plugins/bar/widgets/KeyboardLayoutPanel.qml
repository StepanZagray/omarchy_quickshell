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
  readonly property color foreground: bar ? bar.barForeground : Color.foreground
  readonly property color accent1: bar && bar.shell ? bar.shell.chromeTheme.accent1 : Color.accent1
  readonly property color accent2: bar && bar.shell ? bar.shell.chromeTheme.accent2 : Color.accent2
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property real rowGlowSpill: Style.borderGlow.spill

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
    const row = panelColumn.itemAt(cursorIndex)
    if (!row) return

    const rowGlowSpill = root.rowGlowSpill
    const rowPosition = row.mapToItem(panelFlick.contentItem, 0, 0)
    const rowTop = rowPosition.y - rowGlowSpill
    const rowBottom = rowPosition.y + row.height + rowGlowSpill
    const maxContentY = Math.max(0, panelFlick.contentHeight - panelFlick.height)
    if (rowTop < panelFlick.contentY)
      panelFlick.contentY = Math.max(0, rowTop)
    else if (rowBottom > panelFlick.contentY + panelFlick.height)
      panelFlick.contentY = Math.min(maxContentY, rowBottom - panelFlick.height)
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
  onCursorActiveChanged: if (cursorActive) Qt.callLater(scrollCursorIntoView)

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
          id: panelScrollBar

          policy: panelFlick.contentHeight > panelFlick.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }

        KeyboardLanguageContent {
          id: panelColumn

          width: panelFlick.width
          options: root.options
          activeIndex: root.activeIndex
          cursorIndex: root.cursorIndex
          cursorActive: root.cursorActive
          foreground: root.foreground
          accent1: root.accent1
          accent2: root.accent2
          fontFamily: root.fontFamily
          rowGlowSpill: root.rowGlowSpill
          scrollBarWidth: panelScrollBar.width
          onCursorRequested: function(index) {
            root.cursorIndex = index
            root.cursorActive = true
          }
          onSelectionRequested: function(index) { root.activateIndex(index) }
        }
      }
    }
  }
}
