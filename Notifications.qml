// Notifications.qml
// Owns the notification daemon, the sidebar's display model and the transient
// toast list.
//
// `display` is a single ListModel in display order (one row per notification,
// groups contiguous, newest first) updated incrementally, so the sidebar's
// ListView can run real add/remove/displaced transitions instead of rebuilding.
// `toasts` is a ListModel of keys driving the popups. ListModel can't hold
// QObjects in Qt6, so Notification objects live in `objectMap` keyed by int.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.Notifications

Singleton {
  id: root

  // Silent mode. Tracked notifications still reach the sidebar; only the
  // transient popups are suppressed. Persisted across reloads.
  PersistentProperties {
    id: persistent
    reloadableId: "notifications"
    property bool doNotDisturb: false
  }
  readonly property bool doNotDisturb: persistent.doNotDisturb

  function toggleDnd(): void {
    persistent.doNotDisturb = !persistent.doNotDisturb
  }

  readonly property NotificationServer server: NotificationServer {
    keepOnReload: true
    inlineReplySupported: true
    actionsSupported: true
    imageSupported: true

    onNotification: (notification) => {
      notification.tracked = true
      // Notifications carried over a reload are already in the sidebar; don't
      // re-toast them. Silent mode also skips the toast.
      if (!notification.lastGeneration && !root.doNotDisturb)
        root.pushToast(notification)
    }
  }

  // Sidebar model: roles header, key, nid, appName, appIcon, isStart,
  // groupSize, groupIndex. Each group with 2+ notifications gets a leading
  // header row that stays put when the group's first card is dismissed.
  readonly property alias display: displayModel
  ListModel { id: displayModel }

  // Toasts: role key, newest first.
  readonly property alias toasts: toastModel
  ListModel { id: toastModel }

  // Number of tracked notifications; kept in sync by reconcile().
  property int count: 0

  property var objectMap: ({})   // key -> Notification
  property var nidToKey: ({})    // appName+id -> key
  property int nextKey: 1

  // Which groups are expanded, keyed by app name. Reassigned on toggle so
  // bindings re-evaluate.
  property var expandedGroups: ({})

  function nidOf(notification): string {
    return (notification.appName || "") + "\u0000" + notification.id
  }

  // Stable key for a notification, shared by the display model and toasts.
  function keyOf(notification): int {
    const nid = root.nidOf(notification)
    let key = root.nidToKey[nid]
    if (key === undefined)
      key = root.nextKey++
    root.nidToKey[nid] = key
    const current = root.objectMap[key]
    // A new key is set in place: keyOf runs before the row/delegate that binds
    // objectFor() is created, so it needs no reassignment. A reused key with a
    // different object is reassigned so existing objectFor() bindings re-fire.
    if (current === undefined)
      root.objectMap[key] = notification
    else if (current !== notification) {
      const next = Object.assign({}, root.objectMap)
      next[key] = notification
      root.objectMap = next
    }
    return key
  }

  function objectFor(key): var {
    return root.objectMap[key] ?? null
  }

  // ---- Sidebar display model ----

  Component.onCompleted: root.reconcile()

  Connections {
    target: root.server.trackedNotifications
    function onValuesChanged() { root.reconcile() }
  }

  function rowIndexFor(nid): int {
    for (let i = 0; i < displayModel.count; i++)
      if (displayModel.get(i).nid === nid)
        return i
    return -1
  }

  // ponytail: full reconcile is O(notifications × display rows); fine to a few
  // hundred. Upgrade to an incremental nid→row map if the tracked list grows.
  function reconcile(): void {
    const live = root.server.trackedNotifications.values
    const liveNids = ({})
    const liveKeys = ({})
    for (let i = 0; i < live.length; i++) {
      const nid = root.nidOf(live[i])
      liveNids[nid] = true
      const key = root.nidToKey[nid]
      if (key !== undefined)
        liveKeys[key] = true
    }

    // Drop card rows whose notification is gone; header rows are synced by
    // refreshGroups.
    for (let i = displayModel.count - 1; i >= 0; i--) {
      const row = displayModel.get(i)
      if (!row.header && !liveNids[row.nid])
        displayModel.remove(i)
    }

    // Drop toasts whose notification is gone (action invoke, sidebar clear,
    // or remote close) so no empty card box stays mounted.
    for (let i = toastModel.count - 1; i >= 0; i--) {
      if (!liveKeys[toastModel.get(i).key])
        toastModel.remove(i)
    }

    // Insert rows for new notifications at the start of their group (newest
    // first).
    for (let i = 0; i < live.length; i++) {
      const n = live[i]
      if (root.rowIndexFor(root.nidOf(n)) !== -1)
        continue
      const app = n.appName || ""
      // First card of the app, after its header row if it has one (newest
      // first).
      let pos = displayModel.count
      for (let j = 0; j < displayModel.count; j++) {
        const row = displayModel.get(j)
        if (row.appName === app && !row.header) {
          pos = j
          break
        }
      }
      displayModel.insert(pos, {
        header: false,
        key: root.keyOf(n),
        nid: root.nidOf(n),
        appName: app,
        appIcon: n.appIcon || "",
        isStart: false,
        groupSize: 1,
        groupIndex: 0
      })
    }

    root.refreshGroups()
    root.count = live.length
    // Prune after the exit animations so departing cards keep their content.
    pruneTimer.restart()
  }

  // Drop key maps for notifications that are gone and have no live toast.
  function prune(): void {
    const live = root.server.trackedNotifications.values
    const liveNids = ({})
    for (let i = 0; i < live.length; i++)
      liveNids[root.nidOf(live[i])] = true

    const toastKeys = ({})
    for (let i = 0; i < toastModel.count; i++)
      toastKeys[toastModel.get(i).key] = true

    // Drop stale keys in place instead of rebuilding both maps.
    for (const nid in root.nidToKey) {
      const key = root.nidToKey[nid]
      if (!liveNids[nid] && !toastKeys[key]) {
        delete root.nidToKey[nid]
        delete root.objectMap[key]
      }
    }
  }

  Timer {
    id: pruneTimer
    interval: Math.max(IslandConfig.motionDuration, IslandConfig.animationDuration) + 100
    onTriggered: root.prune()
  }

  function setRowIf(index, role, value): void {
    if (displayModel.get(index)[role] !== value)
      displayModel.setProperty(index, role, value)
  }

  // Recompute card roles and keep exactly one header row at the start of every
  // group with two or more notifications.
  function refreshGroups(): void {
    let i = 0
    while (i < displayModel.count) {
      const app = displayModel.get(i).appName
      let end = i
      while (end < displayModel.count && displayModel.get(end).appName === app)
        end++

      let start = i
      const hasHeader = displayModel.get(start).header === true
      if (hasHeader)
        start++
      const size = end - start

      if (size > 1 && !hasHeader) {
        displayModel.insert(i, {
          header: true,
          key: -1,
          nid: "",
          appName: app,
          appIcon: displayModel.get(start).appIcon,
          isStart: false,
          groupSize: size,
          groupIndex: 0
        })
        end++
        start++
      } else if (size < 2 && hasHeader) {
        displayModel.remove(i)
        end--
        start--
      }

      const cards = end - start
      for (let j = start; j < end; j++) {
        root.setRowIf(j, "isStart", j === start)
        root.setRowIf(j, "groupSize", cards)
        root.setRowIf(j, "groupIndex", j - start)
      }
      if (start > i)
        root.setRowIf(i, "groupSize", cards)

      i = end
    }
  }

  // ---- Toasts ----

  function pushToast(notification): void {
    toastModel.insert(0, { key: root.keyOf(notification) })
    // Cap the stack so it can't grow without bound.
    while (toastModel.count > IslandConfig.notifToastMax)
      dropAt(toastModel.count - 1)
  }

  function dropAt(index): void {
    toastModel.remove(index)
  }

  function dropKey(key): void {
    for (let i = 0; i < toastModel.count; i++)
      if (toastModel.get(i).key === key) {
        dropAt(i)
        return
      }
  }

  // ---- Group expand/collapse ----

  function isExpanded(appName): bool {
    return root.expandedGroups[appName] === true
  }

  function toggleGroup(appName): void {
    const next = Object.assign({}, root.expandedGroups)
    next[appName] = !root.isExpanded(appName)
    root.expandedGroups = next
  }

  // ---- Dismissal ----

  // Dismissed one at a time so each row animates out individually. The array is
  // appended in place and drained with a head pointer; no per-call copy.
  property var dismissQueue: []
  property int dismissHead: 0

  // Reduced motion / no stagger drains the queue immediately; otherwise the
  // timer drains it one per tick. Dismissal always happens over the queue, never
  // while iterating `values` (which mutates on each dismissal).
  function flushDismiss(): void {
    if (IslandConfig.reduceMotion || IslandConfig.notifAnimStagger <= 0) {
      while (root.dismissHead < root.dismissQueue.length)
        root.dismissQueue[root.dismissHead++].dismiss()
      root.dismissQueue.length = 0
      root.dismissHead = 0
      return
    }
    if (!staggerTimer.running)
      staggerTimer.start()
  }

  function dismissGroup(appName): void {
    const live = root.server.trackedNotifications.values
    for (let i = 0; i < live.length; i++)
      if ((live[i].appName || "") === appName)
        root.dismissQueue.push(live[i])
    root.flushDismiss()
  }

  function clearAll(): void {
    const live = root.server.trackedNotifications.values
    for (let i = 0; i < live.length; i++)
      root.dismissQueue.push(live[i])
    root.flushDismiss()
    if (toastModel.count > 0)
      toastModel.clear()
  }

  Timer {
    id: staggerTimer
    interval: IslandConfig.notifAnimStagger
    repeat: true
    onTriggered: {
      if (root.dismissHead >= root.dismissQueue.length) {
        stop()
        root.dismissQueue.length = 0
        root.dismissHead = 0
        return
      }
      root.dismissQueue[root.dismissHead++].dismiss()
    }
  }
}
