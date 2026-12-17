// SPDX-License-Identifier: GPL-3.0-or-later
import QtQuick

QtObject {
    readonly property color bg: "#10151a"
    readonly property color chrome: "#303941"
    readonly property color surface: "#1b242c"
    readonly property color surface2: "#07141c"
    readonly property color panelAlt: "#12212b"
    readonly property color raised: "#293741"
    readonly property color raisedHover: "#354958"
    readonly property color line: "#465863"
    readonly property color lineSoft: "#2b414f"
    readonly property color text: "#eaf3f8"
    readonly property color textSoft: "#d2e3eb"
    readonly property color muted: "#96b0bc"
    readonly property color muted2: "#708b9b"
    readonly property color accent: "#66d8ff"
    readonly property color accentSoft: "#123749"
    readonly property color green: "#69f1bd"
    readonly property color greenSoft: "#153c31"
    readonly property color amber: "#ffd179"
    readonly property color amberSoft: "#43331d"
    readonly property color red: "#ff718d"
    readonly property color redSoft: "#492832"

    // One signal palette everywhere. Current and voltage deliberately share
    // the exact same phase colors; grouping is communicated by the view/lane,
    // never by making one electrical quantity dimmer or thinner than another.
    readonly property color phaseA: "#ff617c"
    readonly property color phaseB: "#ffe070"
    readonly property color phaseC: "#59c0ff"
    readonly property color phaseN: "#c39fff"
    readonly property color plotGrid: "#173543"
    readonly property color plotGridStrong: "#2a5364"
    readonly property color plotSurface: "#031017"

    // Hardware-inspired palette: cyan=link/info, mint=verified/run,
    // amber=pending, red=fault/STOP, A/B/C/N=electric phase.
    readonly property color metalLight: "#64727c"
    readonly property color metalTop: "#505c66"
    readonly property color metalBottom: "#17212a"
    readonly property color metalRim: "#697984"
    readonly property color lcdGlass: "#041219"
    readonly property color lcdTop: "#102d39"
    readonly property color lcdRim: "#3a6b80"
    readonly property color lcdText: "#b9fbff"
    readonly property int microMotionMs: 110

    // Premium demo density: compact enough to read as a desktop instrument,
    // while keeping engineering values comfortably legible at 100–150% DPI.
    readonly property int captionSize: 9
    readonly property int labelSize: 10
    readonly property int bodySize: 11
    readonly property int subtitleSize: 14
    readonly property int titleSize: 18
    readonly property int controlHeight: 34
    readonly property int panelRadius: 8
    readonly property int controlRadius: 7
    // Shared Material-inspired desktop surface/interaction tokens.
    readonly property color menuSurface: "#18222e"
    readonly property color menuHover: "#314a63"
    readonly property int menuRadius: 7
    readonly property int menuItemHeight: 33
    readonly property int spaceXs: 4
    readonly property int spaceSm: 8
    readonly property int spaceMd: 12
    readonly property int spaceLg: 16
    readonly property int tooltipDelay: 900
}
