// SystemStats.qml
// Shared /proc poller for CPU usage, RAM usage, and network transfer rates.
// Reads /proc/stat, /proc/meminfo, and /proc/net/dev via FileView on a single
// timer so multi-monitor setups only poll the kernel once per tick.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
  id: root

  readonly property bool enabled: IslandConfig.sysEnabled
  readonly property string netInterface: IslandConfig.sysNetInterface

  property int cpuPercent: 0
  readonly property string cpuText: root.cpuPercent + "%"

  property real memUsedBytes: 0
  property real memTotalBytes: 0
  readonly property string memText: root.formatMem(root.memUsedBytes)

  property real rxBytesPerSec: 0
  property real txBytesPerSec: 0
  readonly property string rxText: root.formatRate(root.rxBytesPerSec)
  readonly property string txText: root.formatRate(root.txBytesPerSec)

  property real prevCpuTotal: -1
  property real prevCpuIdle: -1
  property real prevRxBytes: -1
  property real prevTxBytes: -1
  property real prevNetMs: 0

  FileView {
    id: statFile
    path: "/proc/stat"
    preload: true
    watchChanges: false
    onLoaded: root.parseCpu(statFile.text())
  }

  FileView {
    id: memFile
    path: "/proc/meminfo"
    preload: true
    watchChanges: false
    onLoaded: root.parseMem(memFile.text())
  }

  FileView {
    id: netFile
    path: "/proc/net/dev"
    preload: true
    watchChanges: false
    onLoaded: root.parseNet(netFile.text())
  }

  Timer {
    id: pollTimer
    interval: Math.max(250, IslandConfig.sysPollInterval)
    running: root.enabled
    repeat: true
    onTriggered: root.poll()
  }

  function poll(): void {
    statFile.reload()
    memFile.reload()
    netFile.reload()
  }

  onEnabledChanged: {
    if (!root.enabled)
      return
    root.prevCpuTotal = -1
    root.prevCpuIdle = -1
    root.prevRxBytes = -1
    root.prevTxBytes = -1
    root.prevNetMs = 0
    root.poll()
  }

  onNetInterfaceChanged: {
    root.prevRxBytes = -1
    root.prevTxBytes = -1
    root.prevNetMs = 0
    root.rxBytesPerSec = 0
    root.txBytesPerSec = 0
    if (root.enabled)
      netFile.reload()
  }

  function parseCpu(raw): void {
    const lines = (raw || "").split("\n")
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim()
      if (!line.startsWith("cpu "))
        continue
      const cols = line.split(/\s+/)
      if (cols.length < 5)
        return
      let total = 0
      const limit = Math.min(cols.length, 9)
      for (let j = 1; j < limit; j++)
        total += Number(cols[j]) || 0
      const idleAll = (Number(cols[4]) || 0) + (cols.length > 5 ? (Number(cols[5]) || 0) : 0)
      if (root.prevCpuTotal >= 0) {
        const dt = total - root.prevCpuTotal
        const di = idleAll - root.prevCpuIdle
        if (dt > 0)
          root.cpuPercent = Math.max(0, Math.min(100, Math.round((dt - di) / dt * 100)))
      }
      root.prevCpuTotal = total
      root.prevCpuIdle = idleAll
      return
    }
  }

  function parseMem(raw): void {
    const lines = (raw || "").split("\n")
    let totalKb = 0
    let memAvailKb = 0
    let hasAvail = false
    let memFreeKb = 0
    let buffersKb = 0
    let cachedKb = 0

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i]
      if (line.startsWith("MemTotal:"))
        totalKb = Number(line.split(/\s+/)[1]) || 0
      else if (line.startsWith("MemAvailable:")) {
        memAvailKb = Number(line.split(/\s+/)[1]) || 0
        hasAvail = true
      } else if (line.startsWith("MemFree:"))
        memFreeKb = Number(line.split(/\s+/)[1]) || 0
      else if (line.startsWith("Buffers:"))
        buffersKb = Number(line.split(/\s+/)[1]) || 0
      else if (line.startsWith("Cached:"))
        cachedKb = Number(line.split(/\s+/)[1]) || 0
    }

    if (totalKb > 0) {
      const availKb = hasAvail ? memAvailKb : (memFreeKb + buffersKb + cachedKb)
      root.memTotalBytes = totalKb * 1024
      root.memUsedBytes = Math.max(0, (totalKb - availKb) * 1024)
    }
  }

  function parseNet(raw): void {
    const lines = (raw || "").split("\n")
    let rx = 0
    let tx = 0
    const virtualPattern = /^(lo|tun|tap|wg|docker|veth|br-|virbr|proton|tailscale|zt|podman|cni|flannel|cali|vmnet|vboxnet|dummy)/

    for (let i = 2; i < lines.length; i++) {
      const line = lines[i]
      const colon = line.indexOf(":")
      if (colon === -1)
        continue
      const iface = line.slice(0, colon).trim()
      if (!iface)
        continue
      if (root.netInterface !== "") {
        if (iface !== root.netInterface)
          continue
      } else if (virtualPattern.test(iface)) {
        continue
      }
      const cols = line.slice(colon + 1).trim().split(/\s+/)
      if (cols.length < 9)
        continue
      rx += Number(cols[0]) || 0
      tx += Number(cols[8]) || 0
    }

    const now = Date.now()
    if (root.prevNetMs > 0 && root.prevRxBytes >= 0) {
      const dt = (now - root.prevNetMs) / 1000
      if (dt > 0.1) {
        root.rxBytesPerSec = rx >= root.prevRxBytes ? (rx - root.prevRxBytes) / dt : 0
        root.txBytesPerSec = tx >= root.prevTxBytes ? (tx - root.prevTxBytes) / dt : 0
      }
    }
    root.prevRxBytes = rx
    root.prevTxBytes = tx
    root.prevNetMs = now
  }

  function formatMem(bytes): string {
    if (bytes <= 0)
      return "0.0G"
    if (bytes < 1073741824)
      return Math.round(bytes / 1048576) + "M"
    return (bytes / 1073741824).toFixed(1) + "G"
  }

  function formatRate(bps): string {
    const v = Math.max(0, bps || 0)
    if (v < 1024)
      return Math.round(v) + "B"
    if (v < 10 * 1024)
      return (v / 1024).toFixed(1) + "K"
    if (v < 1048576)
      return Math.round(v / 1024) + "K"
    if (v < 10 * 1048576)
      return (v / 1048576).toFixed(1) + "M"
    if (v < 1073741824)
      return Math.round(v / 1048576) + "M"
    return (v / 1073741824).toFixed(1) + "G"
  }
}
