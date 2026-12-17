// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

SurfacePanel {
    id: panel
    property var controller
    property var device
    property var profiles
    property var session
    property string uiFont: "Inter"
    property string monoFont: "Inter"
    property bool compact: false

    readonly property var profile: profiles.selectedProfile
    readonly property var issueItems: {
        var out = []
        if (profiles.fatalError && profiles.fatalError.length)
            out.push({ severity: "error", text: profiles.fatalError })
        var errors = profile.errors || []
        for (var i = 0; i < errors.length && out.length < 2; ++i)
            out.push({ severity: "error", text: errors[i] })
        var warnings = profile.warnings || []
        for (var j = 0; j < warnings.length && out.length < 2; ++j)
            out.push({ severity: "warning", text: warnings[j] })
        var documentWarnings = profiles.documentWarnings || []
        for (var k = 0; k < documentWarnings.length && out.length < 2; ++k)
            out.push({ severity: "warning", text: documentWarnings[k] })
        return out
    }

    function kicker(textValue) {
        return textValue
    }

    function openEngineeringFile() {
        panel.controller.openEngineeringFile()
    }

    // Switching SCL streams or recompiling the selected one must reload the
    // editor from that stream. Never silently apply another stream's VLAN.
    Connections {
        target: panel.profiles
        function onSelectedProfileChanged() {
            svIdField.text = panel.profile.svId || ""
            svMacField.text = panel.profile.destinationMac || ""
            svAppIdField.text = panel.profile.appIdHex || ""
            svVlanEnabled.checked = Boolean(panel.profile.vlanPresent)
            svVlanVid.text = String(panel.profile.vlanId === undefined ? 0 : panel.profile.vlanId)
            svVlanPcp.text = String(panel.profile.vlanPriority === undefined ? 4 : panel.profile.vlanPriority)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: panel.compact ? 11 : 14
        spacing: panel.compact ? 8 : 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2
            Label {
                text: "ENGINEERING SOURCE"
                color: panel.theme.muted
                font.family: panel.uiFont
                font.pixelSize: panel.theme.captionSize
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
            }
            RowLayout {
                Layout.fillWidth: true
                Label {
                    Layout.fillWidth: true
                    text: panel.profiles.hasProfiles ? (panel.profile.svId || "Compiled SCL") : "Development profile"
                    color: panel.theme.text
                    font.family: panel.uiFont
                    font.pixelSize: panel.compact ? 13 : 15
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Rectangle {
                    visible: panel.controller.profileDirty && panel.profiles.hasProfiles
                    implicitHeight: 20
                    implicitWidth: dirtyText.implicitWidth + 14
                    radius: 5
                    color: panel.theme.amberSoft
                    border.width: 1
                    border.color: "#705a31"
                    Label {
                        id: dirtyText
                        anchors.centerIn: parent
                        text: "DEPLOY"
                        color: panel.theme.amber
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize - 1
                        font.weight: Font.Bold
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                text: panel.profiles.sourceName.length ? panel.profiles.sourceName : "SCL / CID / SCD / IID"
                color: panel.theme.muted
                font.family: panel.uiFont
                font.pixelSize: panel.theme.labelSize
                elide: Text.ElideMiddle
            }
        }

        CalmButton {
            Layout.fillWidth: true
            theme: panel.theme
            uiFont: panel.uiFont
            text: "Open SCL / CID"
            enabled: panel.session && panel.session.engineeringEditable
            onClicked: panel.controller.openEngineeringFile()
        }

        ColumnLayout {
            visible: panel.profiles.hasProfiles
            Layout.fillWidth: true
            spacing: 6

            Label {
                text: "RESOLVED STREAM"
                color: panel.theme.muted
                font.family: panel.uiFont
                font.pixelSize: panel.theme.captionSize
                font.weight: Font.DemiBold
                font.letterSpacing: 1.0
            }

            StudioDarkComboBox {
                theme: panel.theme
                uiFont: panel.uiFont
                Layout.fillWidth: true
                model: panel.profiles
                textRole: "control"
                currentIndex: panel.profiles.selectedIndex
                enabled: panel.session && panel.session.engineeringEditable
                font.family: panel.uiFont
                font.pixelSize: panel.theme.labelSize
                onActivated: {
                    panel.profiles.selectStream(currentIndex)
                    panel.controller.profileDirty = true
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Rectangle {
                    implicitHeight: 21
                    implicitWidth: classText.implicitWidth + 14
                    radius: 5
                    color: panel.profile.compatibilityClass === "A" ? panel.theme.greenSoft :
                           panel.profile.compatibilityClass === "B" ? panel.theme.amberSoft : panel.theme.redSoft
                    border.width: 1
                    border.color: panel.profile.compatibilityClass === "A" ? "#2b674d" :
                                  panel.profile.compatibilityClass === "B" ? "#705a31" : "#78404a"
                    Label {
                        id: classText
                        anchors.centerIn: parent
                        text: "CLASS " + (panel.profile.compatibilityClass || "—")
                        color: panel.profile.compatibilityClass === "A" ? panel.theme.green :
                               panel.profile.compatibilityClass === "B" ? panel.theme.amber : panel.theme.red
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize - 1
                        font.weight: Font.Bold
                    }
                }
                Label {
                    Layout.fillWidth: true
                    text: String(panel.profile.deviceSupport || "—").toUpperCase()
                    color: panel.profile.deviceSupport === "ready" ? panel.theme.green : panel.theme.textSoft
                    font.family: panel.monoFont
                    font.pixelSize: panel.theme.captionSize
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: identityGrid.implicitHeight + 16
                radius: 6
                color: panel.theme.surface2
                border.width: 1
                border.color: panel.theme.lineSoft

                GridLayout {
                    id: identityGrid
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 9
                    anchors.rightMargin: 9
                    columns: 2
                    columnSpacing: 8
                    rowSpacing: 4

                    Label { text: "svID"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label { Layout.fillWidth: true; text: panel.profile.svId || "—"; color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; elide: Text.ElideMiddle }
                    Label { text: "DataSet"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label { Layout.fillWidth: true; text: panel.profile.dataSetReference || "—"; color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; elide: Text.ElideMiddle }
                    Label { text: "MAC / APPID"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label { Layout.fillWidth: true; text: (panel.profile.destinationMac || "—") + " · " + (panel.profile.appIdHex || "—"); color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; elide: Text.ElideRight }
                    Label { text: "Profile"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label {
                        Layout.fillWidth: true
                        text: (panel.profile.profileFamily || "unspecified") + " · " + (panel.profile.transportMode || "—")
                        color: panel.profile.profileFamilyResolution === "resolved" ? panel.theme.textSoft : panel.theme.amber
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: panel.profile.profileFamily === "iec61869-9"
                        text: "61869 variant"
                        color: panel.theme.muted
                        font.family: panel.uiFont
                        font.pixelSize: panel.theme.captionSize
                    }
                    Label {
                        visible: panel.profile.profileFamily === "iec61869-9"
                        Layout.fillWidth: true
                        text: panel.profile.iec61869Variant
                              ? panel.profile.iec61869Variant + " · " + (panel.profile.iec61869VariantClass || "resolved")
                              : "dataset resolved · timing incomplete"
                        color: panel.profile.iec61869Variant ? panel.theme.textSoft : panel.theme.amber
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: panel.profile.profileFamily === "iec61869-9"
                        text: "61869 scale"
                        color: panel.theme.muted
                        font.family: panel.uiFont
                        font.pixelSize: panel.theme.captionSize
                    }
                    Label {
                        visible: panel.profile.profileFamily === "iec61869-9"
                        Layout.fillWidth: true
                        text: "I " + (panel.profile.iec61869CurrentScale || "—") +
                              " · U " + (panel.profile.iec61869VoltageScale || "—")
                        color: panel.theme.textSoft
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                        elide: Text.ElideRight
                    }
                    Label { text: "Sampling"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label {
                        text: panel.profile.sampleRate
                              ? panel.profile.sampleRate + " · " + (panel.profile.sampleMode || "—")
                              : "—"
                        color: panel.theme.textSoft
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                    }
                    Label { text: "SV wire"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label {
                        text: panel.profile.includeSampleRate
                              ? "smpRate " + panel.profile.wireSmpRate + " · smpMod " + panel.profile.wireSmpMod
                              : "smpRate / smpMod omitted (optional)"
                        color: panel.theme.textSoft
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                    }
                    Label { text: "Frames"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label {
                        text: panel.profile.frameRateHz
                              ? panel.profile.frameRateHz + " fps · " + panel.profile.nofASDU + " ASDU/frame"
                              : "unresolved · " + (panel.profile.nofASDU || "—") + " ASDU/frame"
                        color: panel.profile.frameRateHz ? panel.theme.textSoft : panel.theme.amber
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                    }
                    Label { text: "VLAN"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label { text: panel.profile.vlanPresent ? "PCP " + panel.profile.vlanPriority + " · VID " + panel.profile.vlanId : "untagged"; color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize }
                    Label { text: "Payload"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize }
                    Label { text: panel.profile.payloadBytes ? panel.profile.payloadBytes + " B · " + panel.profile.channelLeafCount + " leaves" : "—"; color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize }
                }
            }

            // All edits are staged locally until Apply; one C++ transaction
            // validates fields, recompiles the canonical profile and marks
            // deployment dirty. A stream switch always reloads the editor.
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: "SV WIRE IDENTITY · MANUAL ENTRY"
                        color: panel.theme.accent
                        font.family: panel.uiFont
                        font.pixelSize: panel.theme.captionSize
                        font.weight: Font.DemiBold
                    }
                    Label {
                        text: panel.profile.wireIdentityManual ? "OVERRIDE" : "SCL"
                        color: panel.profile.wireIdentityManual ? panel.theme.amber : panel.theme.muted
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label { text: "svID"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 10; Layout.preferredWidth: 37 }
                    NumericField {
                        id: svIdField
                        Layout.fillWidth: true
                        compact: true
                        theme: panel.theme
                        monoFont: panel.monoFont
                        horizontalAlignment: TextInput.AlignLeft
                        text: panel.profile.svId || ""
                        maximumLength: 95
                        enabled: panel.session && panel.session.engineeringEditable
                    }
                    Label { text: "APPID"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 10 }
                    NumericField {
                        id: svAppIdField
                        Layout.preferredWidth: 82
                        compact: true
                        theme: panel.theme
                        monoFont: panel.monoFont
                        text: panel.profile.appIdHex || ""
                        maximumLength: 6
                        enabled: panel.session && panel.session.engineeringEditable
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    Label { text: "DST MAC"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 10; Layout.preferredWidth: 52 }
                    NumericField {
                        id: svMacField
                        Layout.fillWidth: true
                        compact: true
                        theme: panel.theme
                        monoFont: panel.monoFont
                        horizontalAlignment: TextInput.AlignLeft
                        text: panel.profile.destinationMac || ""
                        maximumLength: 17
                        enabled: panel.session && panel.session.engineeringEditable
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5
                    StudioDarkCheckBox {
                        id: svVlanEnabled
                        theme: panel.theme
                        uiFont: panel.uiFont
                        text: "802.1Q"
                        checked: Boolean(panel.profile.vlanPresent)
                        enabled: panel.session && panel.session.engineeringEditable
                    }
                    Label { text: "VID"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 10 }
                    NumericField {
                        id: svVlanVid
                        Layout.preferredWidth: 66
                        compact: true
                        theme: panel.theme
                        monoFont: panel.monoFont
                        text: String(panel.profile.vlanId === undefined ? 0 : panel.profile.vlanId)
                        validator: IntValidator { bottom: 0; top: 4094 }
                        enabled: svVlanEnabled.checked && panel.session && panel.session.engineeringEditable
                    }
                    Label { text: "PCP"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 10 }
                    NumericField {
                        id: svVlanPcp
                        Layout.preferredWidth: 45
                        compact: true
                        theme: panel.theme
                        monoFont: panel.monoFont
                        text: String(panel.profile.vlanPriority === undefined ? 4 : panel.profile.vlanPriority)
                        validator: IntValidator { bottom: 0; top: 7 }
                        enabled: svVlanEnabled.checked && panel.session && panel.session.engineeringEditable
                    }
                    Item { Layout.fillWidth: true }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6
                    CalmButton {
                        theme: panel.theme
                        uiFont: panel.uiFont
                        text: "Apply"
                        enabled: panel.session && panel.session.engineeringEditable
                        onClicked: {
                            if ((svVlanEnabled.checked &&
                                    (!svVlanVid.acceptableInput || !svVlanPcp.acceptableInput ||
                                     svVlanVid.text.length === 0 || svVlanPcp.text.length === 0)) ||
                                !panel.profiles.configureSelectedWireIdentity(
                                    svIdField.text, svMacField.text, svAppIdField.text,
                                    svVlanEnabled.checked,
                                    svVlanEnabled.checked ? Number(svVlanVid.text) : 0,
                                    svVlanEnabled.checked ? Number(svVlanPcp.text) : 0)) {
                                panel.controller.showMessage(
                                    "Invalid SV identity: svID ASCII 1-95, SV MAC, APPID 0x4000-0x7FFF, VID 0-4094, PCP 0-7.", true)
                                return
                            }
                            panel.controller.profileDirty = true
                            panel.controller.showMessage("SV wire identity updated. Deploy Profile before START.", false)
                        }
                    }
                    CalmButton {
                        theme: panel.theme
                        uiFont: panel.uiFont
                        text: "Restore SCL"
                        enabled: panel.profile.wireIdentityManual &&
                            panel.session && panel.session.engineeringEditable
                        onClicked: {
                            if (panel.profiles.resetSelectedWireIdentity()) {
                                panel.controller.profileDirty = true
                                panel.controller.showMessage("SCL wire identity restored. Deploy Profile before START.", false)
                            }
                        }
                    }
                    Item { Layout.fillWidth: true }
                }
                Label {
                    Layout.fillWidth: true
                    text: "APPID is hexadecimal; DST MAC is the Ethernet destination (not source). VID 0 is priority-tagged. All changes require Deploy Profile."
                    color: panel.theme.muted
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.captionSize
                    wrapMode: Text.WordWrap
                }
            }

            ColumnLayout {
                visible: panel.issueItems.length > 0
                Layout.fillWidth: true
                spacing: 3
                Repeater {
                    model: panel.issueItems
                    delegate: Label {
                        required property var modelData
                        Layout.fillWidth: true
                        text: (modelData.severity === "error" ? "×  " : "!  ") + modelData.text
                        color: modelData.severity === "error" ? panel.theme.red : panel.theme.amber
                        font.family: panel.uiFont
                        font.pixelSize: panel.theme.captionSize
                        wrapMode: Text.WordWrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }
                }
            }
        }

        ColumnLayout {
            visible: panel.profile.compatibilityClass === "B"
            Layout.fillWidth: true
            spacing: 7

            Label {
                text: "PROFILE CONTEXT"
                color: panel.theme.muted
                font.family: panel.uiFont
                font.pixelSize: panel.theme.captionSize
                font.weight: Font.DemiBold
                font.letterSpacing: 0.9
            }

            ColumnLayout {
                visible: !panel.profiles.referenceTemplateActive
                Layout.fillWidth: true
                spacing: 5

                Label {
                    Layout.fillWidth: true
                    text: "Profile family is explicit. ARStack never infers it from vendor, filename, svID, or DataSet shape."
                    color: panel.theme.muted
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.captionSize
                    wrapMode: Text.WordWrap
                }

                StudioDarkComboBox {
                    theme: panel.theme
                    uiFont: panel.uiFont
                    id: profileFamilySelector
                    Layout.fillWidth: true
                    enabled: panel.session && panel.session.engineeringEditable
                    model: ["Select family…", "IEC 61850-9-2", "Legacy 9-2LE", "IEC 61869-9"]
                    currentIndex: panel.profile.profileFamily === "iec61850-9-2" ? 1
                                  : panel.profile.profileFamily === "9-2le" ? 2
                                  : panel.profile.profileFamily === "iec61869-9" ? 3 : 0
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.labelSize
                    onActivated: {
                        var keys = ["unspecified", "iec61850-9-2", "9-2le", "iec61869-9"]
                        if (panel.profiles.selectProfileFamily(keys[currentIndex])) {
                            panel.controller.profileDirty = true
                            panel.controller.showMessage("SV profile family updated.", false)
                        }
                    }
                }
            }

            ColumnLayout {
                visible: panel.profile.profileFamilyResolution === "incomplete"
                Layout.fillWidth: true
                spacing: 5
                Label {
                    Layout.fillWidth: true
                    text: "IEC 61869-9 transport/address semantics are represented, but scaling and variant rules are not complete yet. Device deployment remains blocked."
                    color: panel.theme.amber
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.captionSize
                    wrapMode: Text.WordWrap
                }
            }

            ColumnLayout {
                visible: panel.profile.timingResolved === false
                         && panel.profile.sampleMode === "SmpPerPeriod"
                Layout.fillWidth: true
                spacing: 5
                Label {
                    Layout.fillWidth: true
                    text: "SmpPerPeriod needs the nominal system frequency before sample and frame cadence can be resolved."
                    color: panel.theme.muted
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.captionSize
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    Layout.fillWidth: true
                    NumericField {
                        id: timingFrequencyField
                        Layout.fillWidth: true
                        enabled: panel.session && panel.session.engineeringEditable
                        theme: panel.theme
                        monoFont: panel.monoFont
                        compact: true
                        text: panel.profile.nominalFrequencyMilliHz
                              ? String(Number(panel.profile.nominalFrequencyMilliHz) / 1000) : ""
                        validator: IntValidator { bottom: 1; top: 1000 }
                    }
                    Label {
                        text: "Hz"
                        color: panel.theme.muted
                        font.family: panel.monoFont
                        font.pixelSize: panel.theme.captionSize
                    }
                    CalmButton {
                        theme: panel.theme
                        uiFont: panel.uiFont
                        text: "Apply"
                        enabled: panel.session && panel.session.engineeringEditable
                        onClicked: {
                            if (timingFrequencyField.acceptableInput
                                    && panel.profiles.confirmNominalFrequencyHz(parseInt(timingFrequencyField.text))) {
                                panel.controller.profileDirty = true
                                panel.controller.showMessage("Nominal system frequency applied.", false)
                            }
                        }
                    }
                }
            }

            ColumnLayout {
                visible: panel.profile.counterPolicy !== "explicit"
                Layout.fillWidth: true
                spacing: 5
                Label {
                    text: "COUNTER POLICY"
                    color: panel.theme.muted
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.captionSize
                    font.weight: Font.DemiBold
                }
                Label {
                    Layout.fillWidth: true
                    text: "Confirm the evidenced smpCnt modulus before deployment."
                    color: panel.theme.muted
                    font.family: panel.uiFont
                    font.pixelSize: panel.theme.captionSize
                    wrapMode: Text.WordWrap
                }
                RowLayout {
                    Layout.fillWidth: true
                    NumericField {
                        id: counterField
                        Layout.fillWidth: true
                        enabled: panel.session && panel.session.engineeringEditable
                        theme: panel.theme
                        monoFont: panel.monoFont
                        compact: true
                        text: panel.profile.counterModulus || ""
                        validator: IntValidator { bottom: 1; top: 65535 }
                    }
                    CalmButton {
                        theme: panel.theme
                        uiFont: panel.uiFont
                        text: "Confirm"
                        enabled: panel.session && panel.session.engineeringEditable
                        onClicked: {
                            if (counterField.acceptableInput && panel.profiles.confirmCounterModulus(parseInt(counterField.text))) {
                                panel.controller.profileDirty = true
                                panel.controller.showMessage("Sample-counter modulus confirmed.", false)
                            }
                        }
                    }
                }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: panel.theme.lineSoft }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5
            Label { text: "ENGINEERING SCALING"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize; font.weight: Font.DemiBold; font.letterSpacing: 0.9 }

            RowLayout {
                Layout.fillWidth: true
                Label { text: "I"; Layout.preferredWidth: 16; color: panel.theme.muted; font.family: panel.monoFont; font.pixelSize: 9 }
                NumericField {
                    Layout.fillWidth: true
                    theme: panel.theme
                    monoFont: panel.monoFont
                    compact: true
                    text: panel.controller.currentScale.toString()
                    validator: DoubleValidator { bottom: 0.000001; top: 2147483647; decimals: 6 }
                    onActiveFocusChanged: if (activeFocus) selectAll()
                    onEditingFinished: {
                        var value = panel.controller.parseOperatorNumber(text)
                        if (acceptableInput && isFinite(value) && value > 0) {
                            panel.controller.currentScale = value
                            if (panel.session && panel.session.liveControlReady)
                                panel.controller.applyGroupSignals(0)
                        } else {
                            text = panel.controller.currentScale.toString()
                        }
                    }
                }
                Label { text: "ct/A"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 8 }
            }

            RowLayout {
                Layout.fillWidth: true
                Label { text: "U"; Layout.preferredWidth: 16; color: panel.theme.muted; font.family: panel.monoFont; font.pixelSize: 9 }
                NumericField {
                    Layout.fillWidth: true
                    theme: panel.theme
                    monoFont: panel.monoFont
                    compact: true
                    text: panel.controller.voltageScale.toString()
                    validator: DoubleValidator { bottom: 0.000001; top: 2147483647; decimals: 6 }
                    onActiveFocusChanged: if (activeFocus) selectAll()
                    onEditingFinished: {
                        var value = panel.controller.parseOperatorNumber(text)
                        if (acceptableInput && isFinite(value) && value > 0) {
                            panel.controller.voltageScale = value
                            if (panel.session && panel.session.liveControlReady)
                                panel.controller.applyGroupSignals(1)
                        } else {
                            text = panel.controller.voltageScale.toString()
                        }
                    }
                }
                Label { text: "ct/V"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 8 }
            }
        }

        Rectangle { Layout.fillWidth: true; height: 1; color: panel.theme.lineSoft }

        Label { text: "QUICK SETUP"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize; font.weight: Font.DemiBold; font.letterSpacing: 0.9 }
        RowLayout {
            Layout.fillWidth: true
            CalmButton { Layout.fillWidth: true; theme: panel.theme; uiFont: panel.uiFont; text: "Balanced"; onClicked: panel.controller.balanced() }
            CalmButton { Layout.fillWidth: true; theme: panel.theme; uiFont: panel.uiFont; text: "Zero"; onClicked: panel.controller.zeroAll() }
        }

        Item { Layout.fillHeight: true }

        Label { text: "RUNTIME"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: panel.theme.captionSize; font.weight: Font.DemiBold; font.letterSpacing: 0.9 }
        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 3
            Label { text: "Rate"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 8 }
            Label { text: panel.device.fps; color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; Layout.alignment: Qt.AlignRight }
            Label { text: "Missed"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 8 }
            Label { text: panel.device.missed; color: Number(panel.device.missed) > 0 ? panel.theme.amber : panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; Layout.alignment: Qt.AlignRight }
            Label { text: "TX fail"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 8 }
            Label { text: panel.device.txFailures; color: Number(panel.device.txFailures) > 0 ? panel.theme.red : panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; Layout.alignment: Qt.AlignRight }
            Label { text: "Generation"; color: panel.theme.muted; font.family: panel.uiFont; font.pixelSize: 8 }
            Label { text: panel.device.signalGeneration; color: panel.theme.textSoft; font.family: panel.monoFont; font.pixelSize: panel.theme.captionSize; Layout.alignment: Qt.AlignRight }
        }
    }
}
