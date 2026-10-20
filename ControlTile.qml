// ControlTile.qml
// One tappable tile in the sidebar control centre: icon, label and state.
// Shared by the Wi-Fi/Bluetooth toggles and the audio device mute rows.
pragma ComponentBehavior: Bound

import QtQuick


Rectangle {
  id: root

  required property real uiScale
  property string iconSource: ""
  property string label: ""
  property string status: ""
  property bool active: false
  property bool available: true
  property bool interactive: true

  signal clicked()

  implicitHeight: Math.round(IslandConfig.controlRowHeight * root.uiScale)
  radius: Math.round(IslandConfig.notifCardRadius * root.uiScale)
  color: root.active ? IslandConfig.accent : IslandConfig.notifCardSurface
  border.width: root.activeFocus ? 2 : 1
  border.color: root.activeFocus ? IslandConfig.foreground
    : root.active ? IslandConfig.accent : IslandConfig.notifCardBorder
  opacity: root.available ? 1 : 0.45
  Behavior on color { ColorAnimation { duration: IslandConfig.hoverDuration } }
  Behavior on border.color { ColorAnimation { duration: IslandConfig.hoverDuration } }

  Accessible.role: root.interactive ? Accessible.Button : Accessible.StaticText
  Accessible.name: root.label + ", " + root.status
  Accessible.checkable: root.interactive
  Accessible.checked: root.active
  activeFocusOnTab: root.available && root.interactive

  Icon {
    id: icon
    anchors.left: parent.left
    anchors.leftMargin: Math.round(IslandConfig.spacingLg * root.uiScale)
    anchors.verticalCenter: parent.verticalCenter
    uiScale: root.uiScale
    source: root.iconSource
    size: IslandConfig.controlIconSize
    dimmed: !root.active
  }

  Column {
    anchors.left: icon.right
    anchors.leftMargin: Math.round(IslandConfig.spacingSm * root.uiScale)
    anchors.right: parent.right
    anchors.rightMargin: Math.round(IslandConfig.spacingLg * root.uiScale)
    anchors.verticalCenter: parent.verticalCenter

    Text {
      width: parent.width
      text: root.label
      color: IslandConfig.foreground
      elide: Text.ElideRight
      font.pixelSize: Math.round(IslandConfig.notifBodySize * root.uiScale)
    }

    Text {
      width: parent.width
      text: root.status
      color: IslandConfig.foreground
      opacity: 0.6
      elide: Text.ElideRight
      font.pixelSize: Math.round(IslandConfig.notifAppNameSize * root.uiScale)
    }
  }

  MouseArea {
    anchors.fill: parent
    // Always accept clicks so a disabled tile can't fall through to the
    // island's dismiss catcher and close the sidebar.
    cursorShape: root.available && root.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
    onClicked: if (root.available && root.interactive) root.clicked()
  }
}
