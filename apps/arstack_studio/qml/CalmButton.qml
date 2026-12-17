// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls

Button {
    id: control
    property var theme
    property string uiFont: "Inter"
    property string tone: "neutral"
    property url iconSource
    property real iconSize: 16
    property string toolTipText: ""
    readonly property string hoverPath: iconSource.toString().replace("/assets/material/", "/assets/material_dark/")

    implicitHeight: theme ? theme.controlHeight : 36
    implicitWidth: Math.max(64, contentItem.implicitWidth + 20)
    font.family: uiFont
    font.pixelSize: theme ? theme.labelSize : 11
    font.weight: Font.DemiBold
    activeFocusOnTab: true
    hoverEnabled: true
    scale: down ? 0.975 : 1.0
    Behavior on scale { NumberAnimation { duration: 85; easing.type: Easing.OutCubic } }

    readonly property color activeFill: !enabled ? "#121b22"
        : tone === "success" ? (hovered ? "#205e49" : "#164837")
        : tone === "danger" ? (hovered ? "#613040" : "#3d2430")
        : tone === "accent" ? (hovered ? "#195b77" : "#143f56")
        : (down ? "#192b39" : hovered ? theme.raisedHover : "#25323c")
    readonly property color activeEdge: !enabled ? theme.lineSoft
        : tone === "success" ? theme.green
        : tone === "danger" ? theme.red
        : tone === "accent" ? theme.accent
        : (activeFocus ? theme.accent : hovered ? theme.metalRim : theme.line)
    readonly property color activeText: !enabled ? theme.muted2
        : tone === "success" ? "#d5ffed"
        : tone === "danger" ? "#ffe4ec"
        : tone === "accent" ? "#dcf9ff" : theme.textSoft

    contentItem: Item {
        implicitWidth: centeredContent.implicitWidth
        implicitHeight: centeredContent.implicitHeight
        Row {
            id: centeredContent
            anchors.centerIn: parent
            spacing: control.iconSource.toString().length > 0 ? 7 : 0
        Image {
            visible: control.iconSource.toString().length > 0
            width: control.iconSize
            height: control.iconSize
            anchors.verticalCenter: parent.verticalCenter
            source: control.hovered && control.enabled ? control.hoverPath : control.iconSource
            sourceSize.width: control.iconSize * 2
            sourceSize.height: control.iconSize * 2
            opacity: control.enabled ? 0.94 : 0.30
        }
        Text {
            text: control.text
            color: control.activeText
            font: control.font
            anchors.verticalCenter: parent.verticalCenter
            Behavior on color { ColorAnimation { duration: 90 } }
        }
        }
    }

    ToolTip.visible: hovered && toolTipText.length > 0
    ToolTip.text: toolTipText
    ToolTip.delay: theme.tooltipDelay

    background: Rectangle {
        radius: control.theme ? control.theme.controlRadius : 7
        color: control.activeFill
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.lighter(control.activeFill, 1.32) }
            GradientStop { position: 0.35; color: control.activeFill }
            GradientStop { position: 1; color: Qt.darker(control.activeFill, 1.27) }
        }
        border.width: 1
        border.color: control.activeEdge
        Behavior on border.color { ColorAnimation { duration: control.theme.microMotionMs } }
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            height: 1
            color: "#d1f5ff"
            opacity: control.down ? 0.04 : control.enabled ? 0.25 : 0.08
        }
    }
}
