import QtQuick

// Masks a layer texture to a squircle silhouette. Used by SquircleClipHost to
// clip children (album art, thumbnails) to the shell's corner family.
ShaderEffect {
    id: fx

    property var source
    property real corner: 0
    property real cornerPower: 4
    property vector2d uSize: Qt.vector2d(width, height)
    property real uCorner: fx.corner
    property real uCornerPower: fx.cornerPower

    fragmentShader: Qt.resolvedUrl("shaders/squircleClip.frag.qsb")
}
