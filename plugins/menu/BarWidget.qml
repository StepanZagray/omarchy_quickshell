import QtQuick
import qs.Ui
import qs.Commons

BarWidget {
  id: root
  moduleName: "omarchy.menu"

  // Room reserved after the button for the divider that closes this widget.
  // The whole reserve sits to the LEFT of the line: the workspaces module that
  // follows already carries its own side margin plus the inset of its first
  // pill, so any margin on the right of the line makes the gaps read uneven —
  // the line hugging the menu glyph and drifting away from the workspaces.
  readonly property int dividerReserve: Style.space(6)

  implicitWidth: button.implicitWidth + dividerReserve
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.left: parent.left
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: implicitWidth
    bar: root.bar
    text: "\ue900"
    fontFamily: "omarchy"
    fontSize: Style.space(14)
    textRenderType: Text.QtRendering
    labelVisible: false
    fixedWidth: vertical ? -1 : barSize - contentTopPadding - contentBottomPadding
    foreground: root.bar ? root.bar.urgent : Color.accent
    horizontalMargin: 7
    tooltipText: "Menu"
    onPressed: function(button) {
      if (!root.bar) return
      if (button === Qt.RightButton) root.bar.run("xdg-terminal-exec")
      else root.bar.run("omarchy-shell shell toggle omarchy.menu '{\"menu\":\"root\"}'")
    }

    OpticalGlyph {
      anchors.fill: button.contentItem
      text: button.text
      fontFamily: button.fontFamily
      fontSize: button.fontSize
      color: button.foreground
      renderType: button.textRenderType
      centerPaintedVertically: true
    }
  }

  Rectangle {
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    width: 1
    height: Style.space(16)
    color: root.bar && root.bar.shell
      ? root.bar.shell.chromeTheme.sep
      : Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.18)
  }
}
