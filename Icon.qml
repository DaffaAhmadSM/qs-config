// Icon.qml
// Reusable colorized SVG icon: tints `source` to `color`, dims when disabled.
// One place for the Image + MultiEffect pair so callers don't duplicate it.
import QtQuick
import QtQuick.Effects


Item {
  id: root

  required property real uiScale
  property string source: ""
  property real size: 18
  property color color: IslandConfig.foreground
  property bool dimmed: false

  implicitWidth: Math.round(root.size * root.uiScale)
  implicitHeight: implicitWidth
  Accessible.ignored: true

  Image {
    id: img
    anchors.fill: parent
    source: root.source
    sourceSize: Qt.size(Math.round(root.size * root.uiScale), Math.round(root.size * root.uiScale))
    asynchronous: true
    fillMode: Image.PreserveAspectFit
    visible: false
  }

  MultiEffect {
    anchors.fill: img
    source: img
    visible: root.source !== ""
    opacity: root.dimmed ? 0.45 : 1
    colorizationColor: root.color
    colorization: 1.0
  }
}
