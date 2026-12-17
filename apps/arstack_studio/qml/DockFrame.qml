// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Rectangle {
    id: frame

    default property alias contentData: contentHost.data
    property var theme
    property string titleText: "View"
    property string statusText: ""
    property string uiFont: "Inter"
    property string monoFont: "Inter"
    property bool detachable: false
    property bool closable: true

    signal detachRequested()
    signal closeRequested()

    color: theme.surface
    gradient: Gradient {
        GradientStop { position: 0.0; color: frame.theme.metalTop }
        GradientStop { position: 0.05; color: frame.theme.surface }
        GradientStop { position: 1.0; color: frame.theme.metalBottom }
    }
    radius: theme.panelRadius
    border.width: 1
    border.color: theme.metalRim
    clip: true

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            color: theme.raised
            gradient: Gradient {
                GradientStop { position: 0; color: frame.theme.metalTop }
                GradientStop { position: 1; color: frame.theme.metalBottom }
            }

            MouseArea {
                anchors.fill: parent
                enabled: frame.detachable
                acceptedButtons: Qt.LeftButton
                cursorShape: frame.detachable ? Qt.SizeAllCursor : Qt.ArrowCursor
                onDoubleClicked: frame.detachRequested()
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 5
                spacing: 6

                Label {
                    Layout.fillWidth: true
                    text: frame.titleText
                    color: theme.textSoft
                    font.family: frame.uiFont
                    font.pixelSize: theme.labelSize
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }

                Label {
                    visible: frame.statusText.length > 0
                    text: frame.statusText
                    color: theme.muted
                    font.family: frame.monoFont
                    font.pixelSize: Math.max(7, theme.captionSize - 1)
                    font.weight: Font.Medium
                    verticalAlignment: Text.AlignVCenter
                }

                DarkToolButton {
                    visible: frame.detachable
                    iconSource: Qt.resolvedUrl("../assets/material/open_in_new.svg")
                    iconSize: 15
                    theme: frame.theme
                    uiFont: frame.uiFont
                    onClicked: frame.detachRequested()
                    ToolTip.visible: hovered
                    ToolTip.text: "Float view"
                }
                DarkToolButton {
                    visible: frame.closable
                    iconSource: Qt.resolvedUrl("../assets/material/close.svg")
                    iconSize: 16
                    theme: frame.theme
                    uiFont: frame.uiFont
                    onClicked: frame.closeRequested()
                    ToolTip.visible: hovered
                    ToolTip.text: "Hide view"
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: theme.metalRim
            }
        }

        Item {
            id: contentHost
            Layout.fillWidth: true
            Layout.fillHeight: true
        }
    }
}
