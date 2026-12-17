// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Button {
    id: control
    property var theme
    property string uiFont: "Inter"
    property string tone: "neutral"
    property url iconSource
    property bool large: true
    property bool iconOnly: false
    property string toolTipText: ""
    readonly property string hoverPath: iconSource.toString().replace("/assets/material/", "/assets/material_dark/")
    implicitWidth: iconOnly ? 60 : Math.max(67, caption.implicitWidth + 20)
    implicitHeight: 65
    scale: down ? 0.96 : 1.0
    Behavior on scale { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }
    hoverEnabled: true
    activeFocusOnTab: true
    font.family: uiFont
    font.pixelSize: 10
    font.weight: Font.DemiBold
    // Functional status colors are retained on hover; no misleading white flash.
    readonly property color fillColor: !enabled ? "#19232c"
        : tone === "success" ? (hovered ? "#245e49" : "#164a39")
        : tone === "danger" ? (hovered ? "#693043" : "#482631")
        : tone === "accent" || checked ? (hovered ? "#245c78" : "#163f56")
        : tone === "warning" ? "#4f3c21"
        : hovered ? "#344653" : "#283640"
    readonly property color edgeColor: !enabled ? theme.lineSoft
        : tone === "success" ? theme.green
        : tone === "danger" ? theme.red
        : tone === "accent" || checked ? theme.accent
        : tone === "warning" ? theme.amber
        : hovered ? theme.metalRim : theme.line
    readonly property color textColor: !enabled ? theme.muted2
        : tone === "success" ? "#d8ffed"
        : tone === "warning" ? "#ffe7b7"
        : tone === "danger" ? "#ffe0e9"
        : tone === "accent" || checked ? "#e1f7ff" : theme.textSoft
    contentItem: ColumnLayout {
        spacing: 4
        // Qt Quick Controls sizes the content rectangle; equal stretchers
        // center the icon and caption vertically without anchor conflicts.
        Item { Layout.fillHeight: true }
        Image {
            visible: control.iconSource.toString().length > 0
            source: control.hovered && control.enabled ? control.hoverPath : control.iconSource
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            sourceSize.width: 48
            sourceSize.height: 48
            opacity: control.enabled ? 1 : 0.3
        }
        Text {
            id: caption
            visible: !control.iconOnly
            text: control.text
            color: control.textColor
            font: control.font
            Layout.alignment: Qt.AlignHCenter | Qt.AlignVCenter
            Layout.fillWidth: true
            Layout.preferredHeight: 18
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
        }
        Item { Layout.fillHeight: true }
    }
    background: Rectangle {
        radius: 9
        color: control.fillColor
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(control.fillColor, 1.33) }
            GradientStop { position: 0.45; color: control.fillColor }
            GradientStop { position: 1; color: Qt.darker(control.fillColor, 1.27) }
        }
        border.width: 1
        border.color: control.edgeColor
        Behavior on border.color { ColorAnimation { duration: control.theme.microMotionMs } }
        Rectangle {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: 5; anchors.rightMargin: 5; height: 1
            color: "#d1f4ff"; opacity: control.enabled ? 0.24 : 0.08
        }
    }
    ToolTip.visible: hovered && toolTipText.length > 0
    ToolTip.text: toolTipText
    ToolTip.delay: theme.tooltipDelay
}
