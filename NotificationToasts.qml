// NotificationToasts.qml
// Transient stack of new notifications in the top-right corner. Backed by a
// ListModel so adding or removing one toast animates only that toast. Each
// auto-expires after the notification's own timeout (unless it never expires or
// the pointer is resting on it). Runs in its own tightly-sized PanelWindow so
// Hyprland's no_screen_share rule can protect notifications without blacking
// out the entire desktop.
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
  id: root

  required property ShellScreen monitor
  required property bool monitorFocused
  required property real uiScale

  // Faded out while the sidebar covers the toast corner, so toasts never
  // teleport in or out.
  property bool hidden: false

  readonly property real widthPx: Math.round(IslandConfig.notifToastWidth * root.uiScale)
  readonly property bool active: root.monitorFocused && Notifications.toasts.count > 0 && !root.hidden
  // Imperatively controlled (never bound to `active`) so the layer surface
  // stays mapped while toasts animate out and a blank frame commits.
  property bool keepMapped: false
  property bool blanked: false
  property real lastHeight: 1

  screen: root.monitor
  visible: root.keepMapped
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  focusable: false
  WlrLayershell.namespace: IslandConfig.notifLayerNamespace
  WlrLayershell.layer: WlrLayer.Overlay

  anchors {
    top: true
    right: true
  }
  margins.top: Math.round(IslandConfig.notifToastTopMargin * root.uiScale)
  margins.right: Math.round(IslandConfig.notifToastRightMargin * root.uiScale)
  implicitWidth: root.widthPx
  implicitHeight: Math.max(
    Math.ceil(list.contentHeight > 0
      ? list.contentHeight
      : ((blankTimer.running || unmapTimer.running) ? root.lastHeight : 0)),
    1
  )

  Component.onCompleted: {
    if (root.active)
      root.keepMapped = true
  }

  onActiveChanged: {
    if (root.active) {
      blankTimer.stop()
      unmapTimer.stop()
      root.blanked = false
      root.keepMapped = true
    } else if (root.keepMapped) {
      if (!root.monitorFocused) {
        blankTimer.stop()
        root.blanked = true
        unmapTimer.restart()
      } else {
        blankTimer.restart()
      }
    }
  }

  // Wait for the QML slide/fade to finish, then blank the surface so Qt
  // commits a 100% transparent buffer before unmapping.
  Timer {
    id: blankTimer
    interval: Math.max(IslandConfig.motionDuration, IslandConfig.animationDuration) + 20
    onTriggered: {
      root.blanked = true
      unmapTimer.restart()
    }
  }

  // Hold briefly after blanking so the transparent frame commits before
  // Wayland unmaps the layer surface (prevents compositor close-fade leaks).
  Timer {
    id: unmapTimer
    interval: 60
    onTriggered: {
      root.keepMapped = false
      root.lastHeight = 1
    }
  }

  Item {
    id: content
    anchors.fill: parent
    visible: !root.blanked
    opacity: root.hidden ? 0 : 1
    Behavior on opacity {
      NumberAnimation {
        duration: IslandConfig.animationDuration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: IslandConfig.easeOut
      }
    }

    Accessible.role: Accessible.Grouping
    Accessible.name: qsTr("Notifications")

    ListView {
      id: list
      anchors.fill: parent
      spacing: Math.round(IslandConfig.notifToastGap * root.uiScale)
      model: Notifications.toasts
      interactive: false
      boundsBehavior: Flickable.StopAtBounds
      onContentHeightChanged: if (contentHeight > 0) root.lastHeight = contentHeight

      add: Transition {
        NumberAnimation {
          property: "x"; from: list.width; to: 0
          duration: IslandConfig.motionDuration
          easing.type: Easing.BezierSpline
          easing.bezierCurve: IslandConfig.easeOut
        }
      }

      remove: Transition {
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

      delegate: NotificationCard {
        id: toastCard
        required property int key
        width: list.width
        uiScale: root.uiScale
        allowReply: false
        notification: Notifications.objectFor(key)

        onClosed: Notifications.dropKey(toastCard.key)

        // Fixed short timeout, paused while hovered and restarted from 0 on
        // unhover. Only hides the toast; the notification stays in the sidebar
        // until dismissed.
        Timer {
          id: expireTimer
          running: true
          interval: IslandConfig.notifToastDuration
          onTriggered: Notifications.dropKey(toastCard.key)
        }

        HoverHandler {
          id: toastHover
          onHoveredChanged: toastHover.hovered ? expireTimer.stop() : expireTimer.restart()
        }
      }
    }
  }
}
