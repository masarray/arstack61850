// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

Rectangle {
    id: housing
    property var theme
    property bool machined: true
    color: theme ? theme.surface : "#1b242c"
    gradient: machined ? metalGradient : null
    Gradient {
        id: metalGradient
        GradientStop { position: 0.0; color: housing.theme ? housing.theme.metalTop : "#505c66" }
        GradientStop { position: 0.075; color: housing.theme ? housing.theme.surface : "#1b242c" }
        GradientStop { position: 1.0; color: housing.theme ? housing.theme.metalBottom : "#17212a" }
    }
    radius: theme ? theme.panelRadius : 8
    border.width: 1
    border.color: theme ? theme.metalRim : "#697984"
    // Static 1px directional light; no shader, timer or texture allocation.
    Rectangle {
        visible: housing.machined
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: 3
        anchors.rightMargin: 3
        height: 1
        color: "#a8c5d5"
        opacity: 0.35
    }
}
