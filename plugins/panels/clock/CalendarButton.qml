import QtQuick
import qs.Ui

// Ghost date-cell specialization. It is undecorated at rest, then uses the
// global selected, hover, keyboard cursor, focus, and active treatments.
Button {
    background: "transparent"
    bordered: lit
}
