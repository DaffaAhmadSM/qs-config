// NotificationSidebar.qml
// Full-height panel that slides in from the right edge: a control centre
// (do-not-disturb, Wi-Fi, Bluetooth, audio output/microphone, volume and media)
// above the tracked notifications, grouped by app. Backed by
// Notifications.display, a stable ListModel, so rows animate in/out instead of
// the view rebuilding. Groups collapse into a card pile; expanding fans the
// members downward.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls.Basic
import Quickshell
import Quickshell.Wayland
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Services.Pipewire

PanelWindow {
  id: root

  required property ShellScreen monitor
  required property bool monitorFocused
  required property real uiScale
  required property bool open
  required property var player // MprisPlayer or null

  signal closeRequested()

  readonly property real widthPx: Math.round(IslandConfig.notifSidebarWidth * root.uiScale)
  readonly property real pad: Math.round(IslandConfig.notifSidebarPadding * root.uiScale)
  readonly property real gap: Math.round(IslandConfig.notifCardSpacing * root.uiScale)
  readonly property real controlGap: Math.round(IslandConfig.spacingSm * root.uiScale)

  readonly property var sink: Pipewire.defaultAudioSink
  readonly property var source: Pipewire.defaultAudioSource
  readonly property var btAdapter: Bluetooth.defaultAdapter
  readonly property var wiredDevice: {
    const devices = Networking.devices.values
    for (let i = 0; i < devices.length; i++)
      if (devices[i].type === DeviceType.Wired)
        return devices[i]
    return null
  }
  readonly property bool lanActive: root.wiredDevice !== null && root.wiredDevice.connected
  readonly property bool volumeMuted: root.sink !== null && root.sink.audio !== null
    && root.sink.audio.muted

  // Audio properties are only valid once the node is bound.
  PwObjectTracker {
    objects: [root.sink, root.source]
  }

  function connectivityLabel(): string {
    if (!Networking.wifiEnabled)
      return qsTr("Off")
    switch (Networking.connectivity) {
    case NetworkConnectivity.Full:
      return qsTr("Connected")
    case NetworkConnectivity.Limited:
      return qsTr("Limited")
    case NetworkConnectivity.Portal:
      return qsTr("Portal")
    case NetworkConnectivity.None:
      return qsTr("Offline")
    default:
      return qsTr("Unknown")
    }
  }

  function bluetoothLabel(): string {
    if (!root.btAdapter)
      return qsTr("No adapter")
    switch (root.btAdapter.state) {
    case BluetoothAdapterState.Enabled:
      return qsTr("On")
    case BluetoothAdapterState.Enabling:
      return qsTr("Enabling")
    case BluetoothAdapterState.Disabling:
      return qsTr("Disabling")
    case BluetoothAdapterState.Blocked:
      return qsTr("Blocked")
    default:
      return qsTr("Off")
    }
  }

  screen: root.monitor
  visible: root.keepMapped
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  focusable: root.open
  WlrLayershell.namespace: IslandConfig.notifLayerNamespace
  WlrLayershell.layer: WlrLayer.Overlay

  anchors {
    top: true
    bottom: true
    right: true
  }
  implicitWidth: root.widthPx

  Shortcut {
    sequence: "Escape"
    enabled: root.open
    onActivated: root.closeRequested()
  }

  // Deferred open state so the panel slides in after the PanelWindow maps.
  property bool slideOpen: false
  readonly property bool active: root.open && root.monitorFocused
  property bool keepMapped: false
  property bool blanked: false

  Rectangle {
    id: panel

    visible: !root.blanked
    anchors.top: parent.top
    anchors.bottom: parent.bottom
    width: root.widthPx
    x: root.slideOpen ? 0 : root.widthPx
    Behavior on x {
      NumberAnimation {
        duration: IslandConfig.motionDuration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: IslandConfig.easeDrawer
      }
    }

    color: IslandConfig.background
    radius: 0
    topLeftRadius: Math.round(IslandConfig.notifSidebarRadius * root.uiScale)
    bottomLeftRadius: Math.round(IslandConfig.notifSidebarRadius * root.uiScale)

    // Swallow clicks on the panel background so they can't reach the island's
    // dismiss catcher and close the sidebar.
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      onClicked: {}
    }

    Loader {
      anchors.fill: parent
      active: root.keepMapped && !root.blanked
      sourceComponent: sidebarBody
    }
  }

  Component.onCompleted: {
    if (root.active) {
      root.keepMapped = true
      Qt.callLater(() => { if (root.active) root.slideOpen = true })
    }
  }

  // Keep the body and window alive while sliding out, then commit a blank
  // transparent frame before unmapping the layer surface.
  onActiveChanged: {
    if (root.active) {
      blankTimer.stop()
      unmapTimer.stop()
      root.blanked = false
      root.keepMapped = true
      Qt.callLater(() => { if (root.active) root.slideOpen = true })
    } else if (root.keepMapped) {
      root.slideOpen = false
      if (!root.monitorFocused) {
        blankTimer.stop()
        root.blanked = true
        unmapTimer.restart()
      } else {
        blankTimer.restart()
      }
    }
  }

  Timer {
    id: blankTimer
    interval: IslandConfig.motionDuration + 20
    onTriggered: {
      root.blanked = true
      unmapTimer.restart()
    }
  }

  Timer {
    id: unmapTimer
    interval: 60
    onTriggered: root.keepMapped = false
  }

  Component {
    id: sidebarBody

    Item {
      anchors.fill: parent

      Column {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: root.pad
        spacing: Math.round(IslandConfig.spacingSm * root.uiScale)

        Item {
          id: headerRow
          width: parent.width
          readonly property real dndSize: Math.round(IslandConfig.controlIconSize * 1.6 * root.uiScale)
          height: Math.max(titleText.implicitHeight, dndSize)

          Text {
            id: titleText
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, parent.width - clearBtn.width - headerRow.dndSize
              - 2 * Math.round(IslandConfig.spacingSm * root.uiScale))
            text: qsTr("Notifications")
            color: IslandConfig.foreground
            font.bold: true
            font.pixelSize: Math.round(IslandConfig.notifTitleSize * root.uiScale)
          }

          Text {
            id: clearBtn
            anchors.right: dndBtn.left
            anchors.rightMargin: Math.round(IslandConfig.spacingSm * root.uiScale)
            anchors.verticalCenter: parent.verticalCenter
            text: qsTr("Clear all")
            color: IslandConfig.foreground
            opacity: clearHover.containsMouse ? 1 : 0.6
            font.pixelSize: Math.round(IslandConfig.notifBodySize * root.uiScale)
            visible: Notifications.count > 0

            Accessible.role: Accessible.Button
            Accessible.name: qsTr("Clear all notifications")

            MouseArea {
              id: clearHover
              anchors.fill: parent
              anchors.margins: -Math.round(IslandConfig.spacingXs * root.uiScale)
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: Notifications.clearAll()
            }
          }

          Item {
            id: dndBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: headerRow.dndSize
            height: headerRow.dndSize

            Accessible.role: Accessible.Button
            Accessible.name: Notifications.doNotDisturb
              ? qsTr("Do not disturb on") : qsTr("Do not disturb off")
            Accessible.checkable: true
            Accessible.checked: Notifications.doNotDisturb
            activeFocusOnTab: true

            Icon {
              anchors.centerIn: parent
              uiScale: root.uiScale
              size: IslandConfig.controlIconSize
              source: Notifications.doNotDisturb
                ? IslandConfig.notifChipIconMuted : IslandConfig.notifChipIcon
              color: Notifications.doNotDisturb
                ? IslandConfig.foreground : IslandConfig.darkerForeground
            }

            Rectangle {
              anchors.fill: parent
              radius: Math.round(IslandConfig.notifCardRadius * root.uiScale / 2)
              color: "transparent"
              border.width: 2
              border.color: IslandConfig.foreground
              visible: dndBtn.activeFocus
              Accessible.ignored: true
            }

            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: Notifications.toggleDnd()
            }
          }
        }
      }

      // Control centre: connectivity, audio, volume and media.
      Column {
        id: controls
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.leftMargin: root.pad
        anchors.rightMargin: root.pad
        anchors.topMargin: root.controlGap
        spacing: root.controlGap

        Row {
          width: parent.width
          spacing: root.controlGap

          ControlTile {
            width: (parent.width - parent.spacing) / 2
            visible: !root.lanActive
            uiScale: root.uiScale
            iconSource: "assets/wifi.svg"
            label: qsTr("Wi-Fi")
            status: root.connectivityLabel()
            active: Networking.wifiEnabled
            available: Networking.wifiHardwareEnabled
            onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
          }

          ControlTile {
            width: (parent.width - parent.spacing) / 2
            visible: root.lanActive
            uiScale: root.uiScale
            iconSource: "assets/lan.svg"
            label: qsTr("LAN")
            status: qsTr("Connected")
            active: root.lanActive
            interactive: false
          }

          ControlTile {
            width: (parent.width - parent.spacing) / 2
            uiScale: root.uiScale
            iconSource: "assets/bluetooth.svg"
            label: qsTr("Bluetooth")
            status: root.bluetoothLabel()
            active: root.btAdapter ? root.btAdapter.enabled : false
            available: root.btAdapter !== null
            onClicked: if (root.btAdapter) root.btAdapter.enabled = !root.btAdapter.enabled
          }
        }

        ControlTile {
          width: parent.width
          uiScale: root.uiScale
          iconSource: "assets/volume.svg"
          label: root.sink && root.sink.description ? root.sink.description : qsTr("Output")
          status: root.sink && root.sink.audio && root.sink.audio.muted ? qsTr("Muted") : qsTr("Active")
          active: root.sink !== null && root.sink.audio && !root.sink.audio.muted
          available: root.sink !== null
          onClicked: if (root.sink && root.sink.audio) root.sink.audio.muted = !root.sink.audio.muted
        }

        ControlTile {
          width: parent.width
          uiScale: root.uiScale
          iconSource: "assets/mic.svg"
          label: root.source && root.source.description ? root.source.description : qsTr("Microphone")
          status: root.source && root.source.audio && root.source.audio.muted ? qsTr("Muted") : qsTr("Active")
          active: root.source !== null && root.source.audio && !root.source.audio.muted
          available: root.source !== null
          onClicked: if (root.source && root.source.audio) root.source.audio.muted = !root.source.audio.muted
        }

        // Output volume.
        Item {
          width: parent.width
          height: Math.round(IslandConfig.controlRowHeight * root.uiScale)

          Icon {
            id: volumeIcon
            anchors.left: parent.left
            anchors.leftMargin: Math.round(IslandConfig.spacingLg * root.uiScale)
            anchors.verticalCenter: parent.verticalCenter
            uiScale: root.uiScale
            source: "assets/volume.svg"
            size: IslandConfig.controlIconSize
            dimmed: !root.sink || !root.sink.audio || root.sink.audio.muted
          }

          Text {
            id: volumePct
            anchors.right: parent.right
            anchors.rightMargin: Math.round(IslandConfig.spacingLg * root.uiScale)
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(volumeSlider.value * 100) + "%"
            color: IslandConfig.foreground
            opacity: root.volumeMuted ? 0.35 : 0.6
            font.pixelSize: Math.round(IslandConfig.notifAppNameSize * root.uiScale)
          }

          Slider {
            id: volumeSlider
            anchors.left: volumeIcon.right
            anchors.leftMargin: Math.round(IslandConfig.spacingLg * root.uiScale)
            anchors.right: volumePct.left
            anchors.rightMargin: Math.round(IslandConfig.spacingLg * root.uiScale)
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            from: 0
            to: 1
            enabled: root.sink !== null && root.sink.audio !== null
            value: root.sink && root.sink.audio ? root.sink.audio.volume : 0
            onMoved: if (root.sink && root.sink.audio) root.sink.audio.volume = value

            Accessible.role: Accessible.Slider
            Accessible.name: qsTr("Output volume")

            background: Rectangle {
              x: volumeSlider.leftPadding
              y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
              width: volumeSlider.availableWidth
              height: Math.round(IslandConfig.volumeTrackHeight * root.uiScale)
              radius: height / 2
              color: IslandConfig.darkerForeground
              opacity: volumeSlider.enabled ? 0.6 : 0.25

              Rectangle {
                width: volumeSlider.visualPosition * parent.width
                height: parent.height
                radius: parent.radius
                color: IslandConfig.foreground
              }
            }

            handle: Rectangle {
              x: volumeSlider.leftPadding + volumeSlider.visualPosition
                * (volumeSlider.availableWidth - width)
              y: volumeSlider.topPadding + volumeSlider.availableHeight / 2 - height / 2
              width: Math.round(IslandConfig.spacingMd * 1.4 * root.uiScale)
              height: width
              radius: width / 2
              color: IslandConfig.foreground
              opacity: volumeSlider.enabled ? 1 : 0.4
            }
          }
        }

        MediaView {
          width: parent.width
          uiScale: root.uiScale
          player: root.player
          visible: root.player !== null
        }

        Rectangle {
          width: parent.width
          height: 1
          color: IslandConfig.notifCardBorder
          Accessible.ignored: true
        }
      }

      ListView {
        id: list
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: controls.bottom
        anchors.bottom: parent.bottom
        anchors.margins: root.pad
        anchors.topMargin: root.controlGap
        clip: true
        spacing: 0
        model: Notifications.display
        boundsBehavior: Flickable.StopAtBounds

        add: Transition {
          NumberAnimation {
            property: "x"; from: list.width; to: 0
            duration: IslandConfig.motionDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: IslandConfig.easeOut
          }
        }

        remove: Transition {
          // Keep the departing row above the one that replaces it.
          PropertyAction { property: "z"; value: 1 }
          NumberAnimation {
            property: "x"; to: list.width
            duration: IslandConfig.motionDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: IslandConfig.easeOut
          }
          NumberAnimation {
            property: "opacity"; to: 0
            duration: IslandConfig.animationDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: IslandConfig.easeOut
          }
        }

        displaced: Transition {
          NumberAnimation {
            property: "y"
            duration: IslandConfig.motionDuration
            easing.type: Easing.BezierSpline
            easing.bezierCurve: IslandConfig.easeOut
          }
        }

        delegate: Item {
          id: row

          required property int key
          required property string appName
          required property string appIcon
          required property bool header
          required property bool isStart
          required property int groupSize
          required property int groupIndex
          required property int index

          readonly property var notification: row.header ? null : Notifications.objectFor(key)
          readonly property bool multi: row.groupSize > 1
          readonly property bool expanded: Notifications.isExpanded(row.appName)
          // Members of a collapsed group are tucked away; fanning them out is
          // the expand transition below. Header rows never tuck.
          readonly property bool tucked: !row.header && row.multi && !row.isStart && !row.expanded
          // Explicit per-row gap replaces ListView.spacing, so a group header
          // hugs its first card instead of paying two gaps at every boundary.
          readonly property real topGap: row.header
            ? (row.index === 0 ? 0 : root.gap)
            : (row.isStart && row.multi
              ? Math.round(IslandConfig.notifGroupGap * root.uiScale)
              : (row.index === 0 ? 0 : root.gap))

          width: list.width
          clip: true
          height: content.implicitHeight + row.topGap
          opacity: 1

          states: State {
            name: "tucked"
            when: row.tucked
            PropertyChanges { row.height: 0; row.opacity: 0 }
          }

          // Collapsing is instant (no per-row animation); expanding fans the
          // members out one by one.
          transitions: [
            Transition {
              from: "tucked"; to: ""
              // A member promoted to group head by a dismissal must appear
              // instantly; only a real expand fans it out.
              enabled: row.expanded
              NumberAnimation {
                property: "height"
                duration: IslandConfig.motionDuration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: IslandConfig.easeInOut
              }
              SequentialAnimation {
                PauseAnimation {
                  duration: IslandConfig.reduceMotion
                    ? 0 : Math.min(row.groupIndex, 5) * IslandConfig.notifAnimStagger
                }
                NumberAnimation {
                  property: "opacity"
                  duration: IslandConfig.animationDuration
                  easing.type: Easing.BezierSpline
                  easing.bezierCurve: IslandConfig.easeInOut
                }
              }
            }
          ]

          Item {
            id: content

            width: row.width
            y: row.topGap
            implicitHeight: row.header ? headerItem.height : body.implicitHeight

            // Group header row; it is its own model row so it never moves when
            // the group's first card is dismissed.
            Item {
              id: headerItem

              width: row.width
              height: Math.max(iconSlot.height, chevron.height, groupClear.height, groupToggle.height)
              visible: row.header

              Text {
                id: chevron
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: Math.round(IslandConfig.spacingLg * root.uiScale)
                // text: "▸"
                rotation: row.expanded ? 90 : 0
                Behavior on rotation {
                  NumberAnimation {
                    duration: IslandConfig.motionDuration
                    easing.type: Easing.BezierSpline
                    easing.bezierCurve: IslandConfig.easeOut
                  }
                }
                color: IslandConfig.foreground
                opacity: 0.6
                font.pixelSize: Math.round(IslandConfig.notifAppNameSize * root.uiScale)
                Accessible.ignored: true
              }

              // Leading slot mirrors the card thumbnail column; it only takes
              // space when the app actually has an icon.
              Item {
                id: iconSlot
                anchors.left: chevron.right
                anchors.verticalCenter: parent.verticalCenter
                width: row.appIcon !== ""
                  ? Math.round(IslandConfig.notifThumbSize * root.uiScale) : 0
                height: width

                Image {
                  id: groupIcon
                  anchors.fill: parent
                  source: row.appIcon
                  sourceSize: Qt.size(width, height)
                  asynchronous: true
                  fillMode: Image.PreserveAspectFit
                  visible: source !== ""
                  Accessible.ignored: true
                }
              }

              Text {
                anchors.left: iconSlot.right
                anchors.leftMargin: iconSlot.width > 0
                  ? Math.round(IslandConfig.notifCardSpacing * root.uiScale) : 0
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - groupCount.width - groupClear.width
                  - (row.expanded ? groupToggle.width + Math.round(IslandConfig.spacingSm * root.uiScale) : 0)
                  - 2 * Math.round(IslandConfig.spacingSm * root.uiScale)
                  - Math.round(IslandConfig.notifCardPadding * root.uiScale)
                elide: Text.ElideRight
                text: row.appName
                color: IslandConfig.foreground
                opacity: 0.7
                font.pixelSize: Math.round(IslandConfig.notifAppNameSize * root.uiScale)
              }

              Text {
                id: groupCount
                anchors.right: row.expanded ? groupToggle.left : groupClear.left
                anchors.rightMargin: Math.round(IslandConfig.spacingSm * root.uiScale)
                anchors.verticalCenter: parent.verticalCenter
                text: row.groupSize
                color: IslandConfig.foreground
                opacity: 0.5
                font.pixelSize: Math.round(IslandConfig.notifAppNameSize * root.uiScale)
              }

              Text {
                id: groupToggle
                anchors.right: groupClear.left
                anchors.rightMargin: Math.round(IslandConfig.spacingSm * root.uiScale)
                anchors.verticalCenter: parent.verticalCenter
                visible: row.expanded
                text: qsTr("Group")
                color: IslandConfig.foreground
                opacity: groupToggleHover.containsMouse ? 1 : 0.6
                font.pixelSize: Math.round(IslandConfig.notifBodySize * root.uiScale)

                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Group notifications")

                MouseArea {
                  id: groupToggleHover
                  anchors.fill: parent
                  anchors.margins: -Math.round(IslandConfig.spacingXs * root.uiScale)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: Notifications.toggleGroup(row.appName)
                }
              }

              Text {
                id: groupClear
                anchors.right: parent.right
                anchors.rightMargin: Math.round(IslandConfig.notifCardPadding * root.uiScale)
                anchors.verticalCenter: parent.verticalCenter
                text: qsTr("Clear")
                color: IslandConfig.foreground
                opacity: groupClearHover.containsMouse ? 1 : 0.6
                font.pixelSize: Math.round(IslandConfig.notifBodySize * root.uiScale)

                Accessible.role: Accessible.Button
                Accessible.name: qsTr("Clear group")

                MouseArea {
                  id: groupClearHover
                  anchors.fill: parent
                  anchors.margins: -Math.round(IslandConfig.spacingXs * root.uiScale)
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: Notifications.dismissGroup(row.appName)
                }
              }
            }

            // Card body; the group's first card also shows the pile's back
            // cards while collapsed.
            Item {
              id: body

              visible: !row.header
              width: row.width
              readonly property bool shellsVisible: row.multi && row.isStart && !row.expanded
              readonly property int shown: Math.min(row.groupSize, IslandConfig.notifPileMax)
              readonly property real peek: Math.round(IslandConfig.notifPilePeek * root.uiScale)
              readonly property real inset: Math.round(IslandConfig.notifPileInset * root.uiScale)
              implicitHeight: frontCard.implicitHeight
                + (shellsVisible ? (shown - 1) * peek : 0)
              Behavior on implicitHeight {
                // Only a real expand/collapse may grow the pile; a front card
                // promoted by a dismissal appears at its final size.
                enabled: row.expanded
                NumberAnimation {
                  duration: IslandConfig.motionDuration
                  easing.type: Easing.BezierSpline
                  easing.bezierCurve: IslandConfig.easeOut
                }
              }

              Repeater {
                model: (row.multi && row.isStart) ? Math.min(row.groupSize, IslandConfig.notifPileMax) - 1 : 0

                delegate: Rectangle {
                  required property int index

                  z: -index - 1
                  y: (index + 1) * body.peek
                  x: (index + 1) * body.inset
                  width: body.width - 2 * (index + 1) * body.inset
                  height: frontCard.implicitHeight
                  radius: Math.round(IslandConfig.notifCardRadius * root.uiScale)
                  color: IslandConfig.notifCardSurface
                  border.color: IslandConfig.notifCardBorder
                  border.width: 1
                  opacity: body.shellsVisible ? 1 : 0
                  visible: opacity > 0
                  Behavior on opacity {
                    NumberAnimation {
                      duration: IslandConfig.animationDuration
                      easing.type: Easing.BezierSpline
                      easing.bezierCurve: IslandConfig.easeOut
                    }
                  }
                }
              }

              NotificationCard {
                id: frontCard

                width: body.width
                uiScale: root.uiScale
                showAppName: !row.multi
                showClose: !row.multi || row.expanded
                collapsed: row.multi && !row.expanded
                notification: row.notification
                onExpandRequested: Notifications.toggleGroup(row.appName)
              }
            }
          }
        }
      }

      Text {
        anchors.left: list.left
        anchors.right: list.right
        anchors.top: list.top
        anchors.bottom: list.bottom
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        text: qsTr("No notifications")
        color: IslandConfig.foreground
        opacity: 0.5
        font.pixelSize: Math.round(IslandConfig.notifBodySize * root.uiScale)
        visible: Notifications.count === 0
      }
    }
  }
}
