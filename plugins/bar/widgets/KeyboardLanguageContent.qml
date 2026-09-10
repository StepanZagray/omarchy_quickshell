// Production content for the keyboard-language panel. The panel controller
// owns cursor/selection behavior; this component owns the command-list
// hierarchy and the shell-wide ListItem row contract.
import QtQuick
import qs.Commons
import qs.Ui

Column {
  id: root

  property var options: []
  property int activeIndex: 0
  property int cursorIndex: 0
  property bool cursorActive: false
  property color foreground: Color.panels.text
  property color accent1: Color.accent1
  property color accent2: Color.accent2
  property string fontFamily: Style.font.family
  property real rowGlowSpill: Style.borderGlow.spill
  property real scrollBarWidth: 0

  signal cursorRequested(int index)
  signal selectionRequested(int index)

  function itemAt(index) {
    return layoutRepeater.itemAt(index)
  }

  spacing: Style.spacing.panelGap

  Column {
    width: parent.width
    spacing: Style.spacing.xxs

    Text {
      width: parent.width
      text: "Switch input language"
      color: root.foreground
      elide: Text.ElideRight
      font.family: root.fontFamily
      font.pixelSize: Style.font.title
      font.bold: true
    }

    Text {
      width: parent.width
      text: "J/K MOVE  ·  ENTER SELECT"
      color: root.foreground
      opacity: 0.52
      elide: Text.ElideRight
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
      font.letterSpacing: Style.spaceReal(0.8)
    }
  }

  PanelSeparator {
    foreground: root.foreground
  }

  Column {
    id: layoutList

    // Match the other panel lists: no container padding around the rows.
    // Only the scrollbar consumes horizontal space when it is present.
    x: 0
    width: Math.max(0, parent.width - root.scrollBarWidth)
    height: implicitHeight
    spacing: Style.spacing.md

    PanelSectionHeader {
      width: parent.width
      text: "CHOOSE A LAYOUT"
      foreground: root.foreground
      fontFamily: root.fontFamily
    }

    Repeater {
      id: layoutRepeater

      model: root.options

      ListItem {
        id: layoutRow

        required property var modelData
        required property int index

        width: layoutList.width
        size: "compact"
        current: index === root.activeIndex
        hasCursor: root.cursorActive && index === root.cursorIndex
        foreground: root.foreground
        accent1: root.accent1
        accent2: root.accent2

        icon: Text {
          anchors.centerIn: parent
          text: layoutRow.modelData.label
          color: layoutRow.contentColor
          font.family: root.fontFamily
          font.pixelSize: layoutRow.detailFontSize
          font.bold: true
          font.letterSpacing: Style.spaceReal(0.5)
        }

        content: Text {
          width: parent.width
          anchors.verticalCenter: parent.verticalCenter
          text: layoutRow.modelData.description
          color: layoutRow.contentColor
          elide: Text.ElideRight
          font.family: root.fontFamily
          font.pixelSize: layoutRow.labelFontSize
        }

        endIconVisible: layoutRow.current
        endIcon: Text {
          width: Style.space(42)
          anchors.verticalCenter: parent.verticalCenter
          text: "ACTIVE"
          color: layoutRow.contentColor
          opacity: 0.72
          horizontalAlignment: Text.AlignHCenter
          font.family: root.fontFamily
          font.pixelSize: layoutRow.detailFontSize
          font.bold: true
          font.letterSpacing: Style.spaceReal(0.6)
        }

        MouseArea {
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onContainsMouseChanged: if (containsMouse) root.cursorRequested(layoutRow.index)
          onClicked: root.selectionRequested(layoutRow.index)
        }
      }
    }

    Text {
      visible: root.options.length === 0
      width: parent.width
      text: "Configured keyboard layouts are unavailable."
      color: root.foreground
      opacity: 0.52
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.WordWrap
      topPadding: Style.spacing.xl
      bottomPadding: Style.spacing.xl
    }
  }

}
