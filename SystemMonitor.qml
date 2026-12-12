// SystemMonitor.qml
// One top-right system monitor notch per monitor: mirrors Workspaces.qml on
// the opposite corner, displaying CPU %, RAM (GiB), and internet RX/TX rates.
// Clicking the notch launches IslandConfig.sysMonitorCmd (default: btop in
// ghostty). Sized from IslandConfig.
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import Quickshell

PanelWindow {
  id: root

  required property ShellScreen monitor
  required property real uiScale

  readonly property int pad: Math.round(IslandConfig.sysPaddingY * root.uiScale)
  readonly property int padX: Math.round(IslandConfig.sysPaddingX * root.uiScale)
  readonly property int itemH: Math.round(IslandConfig.sysItemHeight * root.uiScale)
  readonly property int fontPx: Math.round(IslandConfig.sysFontSize * root.uiScale)
  readonly property real notchTop: Math.round(IslandConfig.sysNotchTopRadius * root.uiScale)
  readonly property real notchBottom: Math.round(IslandConfig.sysNotchBottomRadius * root.uiScale)

  TextMetrics {
    id: cpuMetrics
    font.pixelSize: root.fontPx
    text: "100%"
  }

  TextMetrics {
    id: ramMetrics
    font.pixelSize: root.fontPx
    text: "99.9G"
  }

  TextMetrics {
    id: netMetrics
    font.pixelSize: root.fontPx
    text: "999K"
  }

  property bool hovered: false
  readonly property bool shown: IslandConfig.sysAlwaysShow || root.hovered

  // Keeps the panel up briefly after the pointer leaves in hover-drop mode.
  Timer {
    id: release
    interval: IslandConfig.bubbleHoverLatch
    onTriggered: root.hovered = false
  }

  screen: root.monitor
  visible: IslandConfig.sysEnabled
  color: "transparent"
  exclusionMode: ExclusionMode.Ignore
  aboveWindows: true
  focusable: false
  anchors.top: true
  anchors.right: true
  implicitWidth: Math.max(1, Math.round(contentRow.implicitWidth + 2 * root.padX))
  implicitHeight: Math.max(1, Math.round(2 * root.pad + root.itemH))

  // Hidden: only the top-right band accepts input. Shown: the whole panel does.
  mask: root.shown ? panelRegion : hoverRegion
  Region { id: hoverRegion; item: hoverBand }
  Region { id: panelRegion; item: panel }

  Item {
    id: hoverBand
    anchors.top: parent.top
    anchors.right: parent.right
    width: root.width
    height: Math.round(IslandConfig.sysHoverHeight * root.uiScale)
  }

  Item {
    id: panel

    width: parent.width
    height: root.implicitHeight
    y: root.shown ? 0 : -height
    Behavior on y {
      NumberAnimation {
        duration: IslandConfig.motionDuration
        easing.type: Easing.BezierSpline
        easing.bezierCurve: IslandConfig.easeOut
      }
    }

    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Open system monitor: CPU %1, RAM %2, Download %3, Upload %4")
      .arg(SystemStats.cpuText)
      .arg(SystemStats.memText)
      .arg(SystemStats.rxText)
      .arg(SystemStats.txText)

    // Bathtub notch: flat top flush to the screen edge, concave fillets that
    // pinch inward, straight sides, convex bottom corners, long flat base.
    Shape {
      anchors.fill: parent
      antialiasing: true
      preferredRendererType: Shape.CurveRenderer

      ShapePath {
        fillColor: IslandConfig.background
        strokeWidth: 0
        startX: 0
        startY: 0
        PathLine { x: panel.width; y: 0 }
        PathArc {
          x: panel.width - root.notchTop; y: root.notchTop
          radiusX: root.notchTop; radiusY: root.notchTop
          direction: PathArc.Counterclockwise
        }
        PathLine { x: panel.width - root.notchTop; y: panel.height - root.notchBottom }
        PathArc {
          x: panel.width - root.notchTop - root.notchBottom; y: panel.height
          radiusX: root.notchBottom; radiusY: root.notchBottom
        }
        PathLine { x: root.notchTop + root.notchBottom; y: panel.height }
        PathArc {
          x: root.notchTop; y: panel.height - root.notchBottom
          radiusX: root.notchBottom; radiusY: root.notchBottom
        }
        PathLine { x: root.notchTop; y: root.notchTop }
        PathArc {
          x: 0; y: 0
          radiusX: root.notchTop; radiusY: root.notchTop
          direction: PathArc.Counterclockwise
        }
      }
    }

    MouseArea {
      id: clickArea
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        if (IslandConfig.sysMonitorCmd && IslandConfig.sysMonitorCmd.length > 0)
          Quickshell.execDetached(IslandConfig.sysMonitorCmd)
      }
    }

    Row {
      id: contentRow

      y: root.pad
      height: root.itemH
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Math.round(IslandConfig.spacingLg * root.uiScale)
      opacity: clickArea.containsMouse ? 1 : 0.85
      scale: clickArea.pressed ? 0.98 : 1

      Behavior on opacity {
        NumberAnimation {
          duration: IslandConfig.hoverDuration
        }
      }
      Behavior on scale {
        NumberAnimation {
          duration: IslandConfig.pressDuration
          easing.type: Easing.BezierSpline
          easing.bezierCurve: IslandConfig.easeOut
        }
      }

      Row {
        spacing: Math.round(IslandConfig.spacingXs * root.uiScale)
        anchors.verticalCenter: parent.verticalCenter

        Icon {
          uiScale: root.uiScale
          source: "assets/cpu.svg"
          size: IslandConfig.sysIconSize
          color: IslandConfig.foreground
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          width: Math.ceil(cpuMetrics.width)
          horizontalAlignment: Text.AlignRight
          anchors.verticalCenter: parent.verticalCenter
          text: SystemStats.cpuText
          color: IslandConfig.foreground
          font.pixelSize: root.fontPx
          Accessible.ignored: true
        }
      }

      Row {
        spacing: Math.round(IslandConfig.spacingXs * root.uiScale)
        anchors.verticalCenter: parent.verticalCenter

        Icon {
          uiScale: root.uiScale
          source: "assets/ram.svg"
          size: IslandConfig.sysIconSize
          color: IslandConfig.foreground
          anchors.verticalCenter: parent.verticalCenter
        }

        Text {
          width: Math.ceil(ramMetrics.width)
          horizontalAlignment: Text.AlignRight
          anchors.verticalCenter: parent.verticalCenter
          text: SystemStats.memText
          color: IslandConfig.foreground
          font.pixelSize: root.fontPx
          Accessible.ignored: true
        }
      }

      Row {
        spacing: Math.round(IslandConfig.spacingSm * root.uiScale)
        anchors.verticalCenter: parent.verticalCenter

        Row {
          spacing: Math.round(IslandConfig.spacingXxs * root.uiScale)
          anchors.verticalCenter: parent.verticalCenter

          Text {
            text: "↓"
            color: IslandConfig.foreground
            opacity: 0.6
            font.pixelSize: root.fontPx
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true
          }

          Text {
            width: Math.ceil(netMetrics.width)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: SystemStats.rxText
            color: IslandConfig.foreground
            font.pixelSize: root.fontPx
            Accessible.ignored: true
          }
        }

        Row {
          spacing: Math.round(IslandConfig.spacingXxs * root.uiScale)
          anchors.verticalCenter: parent.verticalCenter

          Text {
            text: "↑"
            color: IslandConfig.foreground
            opacity: 0.6
            font.pixelSize: root.fontPx
            anchors.verticalCenter: parent.verticalCenter
            Accessible.ignored: true
          }

          Text {
            width: Math.ceil(netMetrics.width)
            horizontalAlignment: Text.AlignRight
            anchors.verticalCenter: parent.verticalCenter
            text: SystemStats.txText
            color: IslandConfig.foreground
            font.pixelSize: root.fontPx
            Accessible.ignored: true
          }
        }
      }
    }
  }

  // Hover catch, above everything. The mask bounds where it can trigger, so it
  // never sees the pointer outside the band / panel.
  Item {
    anchors.fill: parent

    HoverHandler {
      onHoveredChanged: {
        if (hovered) {
          release.stop()
          root.hovered = true
        } else {
          release.restart()
        }
      }
    }
  }
}
