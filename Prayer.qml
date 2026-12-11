// Prayer.qml
// Cached Kemenag prayer times. Runs prayer.py on start and on date change,
// exposes today's rows plus the pre-adzan countdown, and owns the dismissal
// state so a dismissed alert stays quiet across reloads.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  SystemClock {
    id: clock
    precision: SystemClock.Seconds
  }

  readonly property bool enabled: IslandConfig.prayerEnabled
  readonly property string province: IslandConfig.prayerProvince
  readonly property string kabko: IslandConfig.prayerKabko

  // "YYYY-MM-DD:Name" of the alert the user dismissed.
  PersistentProperties {
    id: persistent
    reloadableId: "prayer"
    property string dismissedKey: ""
  }

  // Imsak plus the five prayers; the API also returns terbit/dhuha, unused.
  readonly property var prayerNames: ["Subuh", "Dzuhur", "Ashar", "Maghrib", "Isya"]

  property string location: ""
  property string date: ""
  property var times: []
  property string tomorrowSubuh: ""
  property bool loading: false
  property bool pendingRefresh: false
  property string error: ""
  property string warning: ""

  readonly property string dateKey: Qt.formatDateTime(clock.date, "yyyy-MM-dd")
  // Recomputed each second while the clock ticks.
  readonly property var next: root.findNext(clock.date)
  readonly property string nextName: root.next ? root.next.name : ""
  readonly property string nextTime: root.next ? root.next.time : ""
  readonly property int secondsToNext: root.next
    ? Math.ceil((root.next.at - clock.date) / 1000) : 0

  readonly property int alertSeconds: IslandConfig.prayerAlertMinutes * 60
  readonly property string alertKey: root.next ? root.dateKey + ":" + root.next.name : ""
  readonly property bool dismissed: root.alertKey !== "" && persistent.dismissedKey === root.alertKey
  readonly property bool alerting: root.enabled && root.next !== null
    && root.secondsToNext > 0 && root.secondsToNext <= root.alertSeconds && !root.dismissed
  readonly property string countdownText: root.mmss(root.secondsToNext)
  readonly property string alertText: root.nextName + " " + root.countdownText

  Process {
    id: process
    running: false
    command: [
      "/usr/bin/python3",
      Quickshell.shellPath("prayer.py"),
      "--prov", root.province,
      "--kabko", root.kabko
    ]

    stdout: StdioCollector {
      onStreamFinished: root.apply(text)
    }

    onExited: (exitCode) => {
      root.loading = false
      if (exitCode !== 0 && root.error === "")
        root.error = qsTr("prayer.py exited with code %1").arg(exitCode)
      if (root.pendingRefresh) {
        root.pendingRefresh = false
        Qt.callLater(root.refresh)
      }
    }
  }

  // Fatal errors retry; a stale cache keeps serving meanwhile.
  Timer {
    running: root.enabled && root.error !== "" && !root.loading
    interval: 15 * 60 * 1000
    repeat: true
    onTriggered: root.refresh()
  }

  function refresh(): void {
    if (!root.enabled || root.loading || process.running)
      return
    root.loading = true
    process.running = true
  }

  function reloadForLocation(): void {
    if (root.date !== "" || root.times.length > 0 || root.location !== "") {
      root.location = ""
      root.date = ""
      root.times = []
      root.tomorrowSubuh = ""
      root.error = ""
      root.warning = ""
    }
    if (!root.enabled)
      return
    if (root.loading || process.running) {
      root.pendingRefresh = true
      return
    }
    root.refresh()
  }

  function dismiss(): void {
    if (root.alertKey !== "")
      persistent.dismissedKey = root.alertKey
  }

  function apply(text): void {
    let payload
    try {
      payload = JSON.parse(text.trim())
    } catch (e) {
      root.error = qsTr("Invalid prayer data")
      return
    }
    root.warning = payload.warning ?? ""
    if (!payload.ok || !payload.today) {
      root.error = payload.error ?? qsTr("Prayer data unavailable")
      return
    }
    root.error = ""
    root.location = payload.location ?? ""
    root.date = payload.date ?? ""
    root.tomorrowSubuh = payload.tomorrowSubuh ?? ""
    const order = [
      ["Imsak", "imsak"],
      ["Subuh", "subuh"],
      ["Dzuhur", "dzuhur"],
      ["Ashar", "ashar"],
      ["Maghrib", "maghrib"],
      ["Isya", "isya"]
    ]
    root.times = order
      .filter(pair => payload.today[pair[1]])
      .map(pair => ({ name: pair[0], time: payload.today[pair[1]] }))
  }

  function timeOf(name): string {
    const row = root.times.find(entry => entry.name === name)
    return row ? row.time : ""
  }

  function toDate(dayKey, hhmm): var {
    const [year, month, day] = dayKey.split("-").map(Number)
    const [hour, minute] = hhmm.split(":").map(Number)
    const result = new Date(year, month - 1, day, hour, minute, 0, 0)
    return isNaN(result.getTime()) ? null : result
  }

  // First of the five prayers still ahead today, else tomorrow's Subuh.
  function findNext(now): var {
    const dayKey = Qt.formatDateTime(now, "yyyy-MM-dd")
    for (const name of root.prayerNames) {
      const time = root.timeOf(name)
      if (!time)
        continue
      const at = root.toDate(dayKey, time)
      if (at && at > now)
        return { name, time, at, tomorrow: false }
    }
    if (!root.tomorrowSubuh)
      return null
    const tomorrow = new Date(now.getFullYear(), now.getMonth(), now.getDate() + 1)
    const at = root.toDate(Qt.formatDateTime(tomorrow, "yyyy-MM-dd"), root.tomorrowSubuh)
    return at ? { name: "Subuh", time: root.tomorrowSubuh, at, tomorrow: true } : null
  }

  function mmss(seconds): string {
    const total = Math.max(0, Math.floor(seconds))
    return String(Math.floor(total / 60)).padStart(2, "0")
      + ":" + String(total % 60).padStart(2, "0")
  }

  onDateKeyChanged: {
    if (!root.loading && root.date !== root.dateKey)
      root.refresh()
  }

  onEnabledChanged: {
    if (root.enabled) {
      root.refresh()
    } else {
      root.pendingRefresh = false
      process.running = false
    }
  }

  onProvinceChanged: root.reloadForLocation()
  onKabkoChanged: root.reloadForLocation()

  Component.onCompleted: root.refresh()
}
