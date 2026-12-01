// A slider row owns the interactive surface and its layout. The slider itself
// is supplied by the caller (currently a PanelSlider in the audio and monitor
// panels and the dev gallery) so different sliders can share the same row
// contract without duplicating their behaviour.

// `content` is an optional block above or below the slider. `leadingContent`
// and `trailingContent` cover the compact rows that place an action or value
// beside the slider. Content roots must publish an implicit size.
import QtQuick
import qs.Commons

InteractiveContainer {
    id: root

    property Component slider: null
    property Component content: null
    property Component leadingContent: null
    property Component trailingContent: null
    property string contentPosition: "above"
    property real contentSpacing: Style.space(4)
    readonly property var sliderItem: sliderLoader.item
    readonly property var contentItem: contentLoader.item
    readonly property var leadingContentItem: leadingLoader.item
    readonly property var trailingContentItem: trailingLoader.item
    readonly property bool hasContent: !!contentLoader.item
    readonly property bool hasLeadingContent: !!leadingLoader.item
    readonly property bool hasTrailingContent: !!trailingLoader.item
    readonly property bool hasVerticalContent: hasContent && (contentPosition === "above" || contentPosition === "below")
    readonly property bool hasHorizontalContent: hasLeadingContent || hasTrailingContent
    readonly property real sliderImplicitWidth: sliderItem ? Math.max(0, sliderItem.implicitWidth) : 0
    readonly property real sliderImplicitHeight: sliderItem ? Math.max(0, sliderItem.implicitHeight) : 0
    readonly property real contentImplicitWidth: contentItem ? Math.max(0, contentItem.implicitWidth) : 0
    readonly property real contentImplicitHeight: contentItem ? Math.max(0, contentItem.implicitHeight) : 0
    readonly property real leadingImplicitWidth: leadingContentItem ? Math.max(0, leadingContentItem.implicitWidth) : 0
    readonly property real leadingImplicitHeight: leadingContentItem ? Math.max(0, leadingContentItem.implicitHeight) : 0
    readonly property real trailingImplicitWidth: trailingContentItem ? Math.max(0, trailingContentItem.implicitWidth) : 0
    readonly property real trailingImplicitHeight: trailingContentItem ? Math.max(0, trailingContentItem.implicitHeight) : 0
    readonly property real horizontalGap: contentSpacing * ((hasLeadingContent ? 1 : 0) + (hasTrailingContent ? 1 : 0))
    readonly property real layoutImplicitWidth: hasHorizontalContent ? leadingImplicitWidth + sliderImplicitWidth + trailingImplicitWidth + horizontalGap : Math.max(sliderImplicitWidth, contentImplicitWidth)
    readonly property real layoutImplicitHeight: hasHorizontalContent ? Math.max(sliderImplicitHeight, leadingImplicitHeight, trailingImplicitHeight) : (hasVerticalContent ? contentImplicitHeight + sliderImplicitHeight + contentSpacing : sliderImplicitHeight)

    leftPadding: Style.space(8)
    rightPadding: Style.space(8)
    topPadding: hasVerticalContent && contentPosition === "above" ? Style.space(9) : Style.space(4)
    bottomPadding: hasVerticalContent && contentPosition === "below" ? Style.space(9) : Style.space(4)
    implicitWidth: layoutImplicitWidth + leftPadding + rightPadding
    implicitHeight: layoutImplicitHeight + topPadding + bottomPadding

    Item {
        id: layout

        x: root.leftPadding
        y: root.topPadding
        width: root.width > 0 ? Math.max(0, root.width - root.leftPadding - root.rightPadding) : implicitWidth
        height: root.height > 0 ? Math.max(0, root.height - root.topPadding - root.bottomPadding) : implicitHeight
        implicitWidth: root.layoutImplicitWidth
        implicitHeight: root.layoutImplicitHeight

        Loader {
            id: contentLoader

            sourceComponent: root.content
            x: 0
            y: root.hasVerticalContent && root.contentPosition === "above" ? 0 : (root.hasVerticalContent ? root.sliderImplicitHeight + root.contentSpacing : 0)
            width: root.hasVerticalContent ? layout.width : 0
            height: root.hasVerticalContent ? root.contentImplicitHeight : 0
        }

        Loader {
            id: leadingLoader

            sourceComponent: root.leadingContent
            x: 0
            y: root.hasHorizontalContent ? Math.max(0, (layout.height - root.leadingImplicitHeight) / 2) : 0
            width: root.hasLeadingContent ? root.leadingImplicitWidth : 0
            height: root.hasLeadingContent ? root.leadingImplicitHeight : 0
        }

        Loader {
            id: trailingLoader

            sourceComponent: root.trailingContent
            x: root.hasHorizontalContent ? Math.max(0, layout.width - root.trailingImplicitWidth) : 0
            y: root.hasHorizontalContent ? Math.max(0, (layout.height - root.trailingImplicitHeight) / 2) : 0
            width: root.hasTrailingContent ? root.trailingImplicitWidth : 0
            height: root.hasTrailingContent ? root.trailingImplicitHeight : 0
        }

        Loader {
            id: sliderLoader

            sourceComponent: root.slider
            x: root.hasHorizontalContent ? root.leadingImplicitWidth + (root.hasLeadingContent ? root.contentSpacing : 0) : 0
            y: root.hasHorizontalContent ? Math.max(0, (layout.height - root.sliderImplicitHeight) / 2) : (root.hasVerticalContent && root.contentPosition === "above" ? root.contentImplicitHeight + root.contentSpacing : 0)
            width: root.hasHorizontalContent ? Math.max(0, layout.width - root.leadingImplicitWidth - root.trailingImplicitWidth - root.horizontalGap) : layout.width
            height: root.sliderImplicitHeight
        }

    }

}
