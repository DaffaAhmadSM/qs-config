// PrayerView.qml
// Expanded island view: today's prayer times, the active adzan countdown and
// its dismiss control, plus the cached location. Height is natural so the
// island can size itself.
pragma ComponentBehavior: Bound

import QtQuick

Column {
  id: root

  required property real uiScale

  readonly property real viewWidth: root.parent ? root.parent.width : 0

  width: root.viewWidth
  spacing: Math.round(IslandConfig.prayerRowSpacing * root.uiScale)

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    text: Time.time
    color: IslandConfig.foreground
    font.bold: true
    font.pixelSize: Math.round(IslandConfig.clockExpandedSize * root.uiScale)
  }

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    text: Time.date
    color: IslandConfig.foreground
    opacity: 0.7
    font.pixelSize: Math.round(IslandConfig.dateSize * root.uiScale)
  }

  Item {
    visible: Prayer.alerting
    width: root.viewWidth
    height: visible ? countdown.implicitHeight + 2 * Math.round(IslandConfig.spacingXs * root.uiScale) : 0

    Text {
      id: countdown
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      text: qsTr("%1 in %2").arg(Prayer.nextName).arg(Prayer.countdownText)
      color: IslandConfig.darkForeground
      font.bold: true
      font.pixelSize: Math.round(IslandConfig.prayerCountdownSize * root.uiScale)
    }

    Rectangle {
      id: dismissButton
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      width: dismissLabel.implicitWidth + 2 * Math.round(IslandConfig.spacingMd * root.uiScale)
      height: dismissLabel.implicitHeight + 2 * Math.round(IslandConfig.spacingXs * root.uiScale)
      radius: Math.round(IslandConfig.tooltipRadius * root.uiScale)
      color: dismissArea.containsMouse ? IslandConfig.lighterBackground2 : "transparent"
      border.width: 1
      border.color: IslandConfig.darkerForeground

      Accessible.role: Accessible.Button
      Accessible.name: qsTr("Dismiss prayer countdown")

      Text {
        id: dismissLabel
        anchors.centerIn: parent
        text: qsTr("Dismiss")
        color: IslandConfig.foreground
        font.pixelSize: Math.round(IslandConfig.dateSize * root.uiScale)
        Accessible.ignored: true
      }

      MouseArea {
        id: dismissArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Prayer.dismiss()
      }
    }
  }

  Repeater {
    model: Prayer.times

    delegate: Item {
      id: row

      required property var modelData
      readonly property bool current: modelData.name === Prayer.nextName

      width: root.viewWidth
      height: Math.round(IslandConfig.prayerRowSize * 1.6 * root.uiScale)

      Text {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        text: row.modelData.name
        color: IslandConfig.foreground
        opacity: row.current ? 1 : 0.65
        font.bold: row.current
        font.pixelSize: Math.round(IslandConfig.prayerRowSize * root.uiScale)
      }

      Text {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: row.modelData.time
        color: IslandConfig.foreground
        opacity: row.current ? 1 : 0.65
        font.bold: row.current
        font.pixelSize: Math.round(IslandConfig.prayerRowSize * root.uiScale)
      }
    }
  }

  Text {
    anchors.horizontalCenter: parent.horizontalCenter
    width: root.viewWidth
    horizontalAlignment: Text.AlignHCenter
    text: Prayer.location
    visible: Prayer.location !== ""
    color: IslandConfig.foreground
    opacity: 0.5
    font.pixelSize: Math.round(IslandConfig.dateSize * root.uiScale)
    elide: Text.ElideRight
  }

  Text {
    width: root.viewWidth
    horizontalAlignment: Text.AlignHCenter
    visible: Prayer.error !== "" || Prayer.warning !== ""
    text: Prayer.error !== ""
      ? qsTr("Offline · %1").arg(Prayer.error)
      : Prayer.warning
    color: IslandConfig.darkerForeground
    font.pixelSize: Math.round(IslandConfig.dateSize * root.uiScale)
    wrapMode: Text.WordWrap
  }
}
