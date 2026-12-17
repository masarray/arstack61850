// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls

TextField {
    id: field
    property var theme
    property string monoFont: "Inter"
    property bool invalidInput: false
    property bool compact: false
    property string suffixText: ""

    selectByMouse: true
    hoverEnabled: true
    horizontalAlignment: Text.AlignRight
    verticalAlignment: TextInput.AlignVCenter
    color: invalidInput ? theme.red : (activeFocus ? theme.lcdText : theme.text)
    selectionColor: theme.accent
    selectedTextColor: theme.bg
    font.family: monoFont
    font.pixelSize: compact ? 12 : 13
    font.weight: Font.DemiBold
    leftPadding: 10
    rightPadding: suffixText.length > 0 ? 31 : 10
    implicitHeight: compact ? 34 : 36

    Label {
        visible: field.suffixText.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 9
        anchors.verticalCenter: parent.verticalCenter
        text: field.suffixText
        color: field.activeFocus ? field.theme.textSoft : field.theme.muted
        font.family: field.monoFont
        font.pixelSize: field.compact ? 9 : 9
        font.weight: Font.Medium
        Behavior on color { ColorAnimation { duration: 90 } }
    }

    background: Rectangle {
        radius: 6
        color: field.theme.lcdGlass
        gradient: Gradient {
            GradientStop { position: 0.0; color: field.activeFocus ? "#143b49" : field.hovered ? "#102c39" : field.theme.lcdTop }
            GradientStop { position: 1.0; color: field.theme.lcdGlass }
        }
        border.width: field.activeFocus ? 2 : 1
        border.color: field.invalidInput ? field.theme.red
            : field.activeFocus ? field.theme.accent
            : field.hovered ? field.theme.lcdRim : field.theme.lineSoft
        Behavior on border.color { ColorAnimation { duration: field.theme.microMotionMs } }
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            height: 1
            color: field.theme.lcdRim
            opacity: field.enabled ? 0.40 : 0.08
        }
    }
}
