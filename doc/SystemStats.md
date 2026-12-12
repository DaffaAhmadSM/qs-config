# SystemStats

## 1. Component Overview

`SystemStats` is the shared singleton that reads Linux kernel `/proc` files on
a single timer and exposes CPU percentage, RAM usage (in binary GiB/MiB), and
internet download/upload rates (in bytes/sec). Sharing one singleton means
multi-monitor setups only poll the kernel once per tick with zero subprocess
spawning.

## 2. Project Structure and Dependencies

- Declared with `pragma Singleton` and `pragma ComponentBehavior: Bound`.
- Imports `QtQuick`, `Quickshell`, and `Quickshell.Io` (`FileView`).
- Reads `IslandConfig` (`sysEnabled`, `sysPollInterval`, `sysNetInterface`).
- Consumed by `SystemMonitor.qml`.
- No build system; loaded directly by Quickshell.

## 3. Component Hierarchy and Role

Root is `Singleton`. It owns three `FileView` objects (`/proc/stat`,
`/proc/meminfo`, `/proc/net/dev`) with `preload: true` and
`watchChanges: false`, plus a repeating `Timer` that calls `reload()` on each
`FileView` every `Math.max(250, IslandConfig.sysPollInterval)` ms while
`enabled` is true.

## 4. Properties

| Property | Type | Default | Required | Description |
|----------|------|---------|----------|-------------|
| `enabled` | bool | `IslandConfig.sysEnabled` | No (readonly) | Gates the polling timer. |
| `netInterface` | string | `IslandConfig.sysNetInterface` | No (readonly) | Optional exact interface name override; empty auto-selects physical NICs. |
| `cpuPercent` | int | `0` | No | Aggregate CPU usage (`0`–`100`) computed from `/proc/stat` deltas. |
| `cpuText` | string | derived | No (readonly) | Formatted CPU percentage (`"<n>%"`). |
| `memUsedBytes` | real | `0` | No | Used RAM (`MemTotal - MemAvailable`, or `MemFree + Buffers + Cached` fallback) in bytes. |
| `memTotalBytes` | real | `0` | No | Total RAM (`MemTotal`) in bytes. |
| `memText` | string | derived | No (readonly) | Binary MiB/GiB string (e.g. `"25.4G"`, `"890M"`). |
| `rxBytesPerSec` | real | `0` | No | Receive rate across selected interfaces in bytes/sec. |
| `txBytesPerSec` | real | `0` | No | Transmit rate across selected interfaces in bytes/sec. |
| `rxText` | string | derived | No (readonly) | Compact download rate (`"0B"`, `"42K"`, `"1.2M"`). |
| `txText` | string | derived | No (readonly) | Compact upload rate (`"0B"`, `"42K"`, `"1.2M"`). |
| `prevCpuTotal` | real | `-1` | No | Previous total jiffies sample for CPU delta calculation. |
| `prevCpuIdle` | real | `-1` | No | Previous `idle + iowait` jiffies sample. |
| `prevRxBytes` | real | `-1` | No | Previous aggregate RX byte counter. |
| `prevTxBytes` | real | `-1` | No | Previous aggregate TX byte counter. |
| `prevNetMs` | real | `0` | No | Timestamp (`Date.now()`) of the previous network sample. |

## 5. Signals

None declared. Property bindings propagate updated readings to all `SystemMonitor`
windows.

## 6. Methods

#### poll() : void
Calls `.reload()` on all three `/proc` `FileView` objects.

#### parseCpu(raw) : void
Parses the aggregate `cpu ` row from `/proc/stat` and updates `cpuPercent` from
the delta against the previous sample.

#### parseMem(raw) : void
Parses `MemTotal`, `MemAvailable`, `MemFree`, `Buffers`, and `Cached` from
`/proc/meminfo` and updates `memTotalBytes` and `memUsedBytes`.

#### parseNet(raw) : void
Parses `/proc/net/dev` RX/TX byte counters, matching either `netInterface` or
all non-virtual interfaces (excluding `lo`, `tun*`, `tap*`, `wg*`, `docker*`,
`veth*`, `br-*`, `virbr*`, `proton*`, `tailscale*`, `zt*`, `podman*`, `cni*`,
`flannel*`, `cali*`, `vmnet*`, `vboxnet*`, `dummy*`), and computes rates over
elapsed wall-clock time.

#### formatMem(bytes) : string
Formats binary bytes as `<n>M` below 1 GiB or `<n.n>G` at/above 1 GiB.

#### formatRate(bps) : string
Formats bytes/sec compactly with `B`, `K`, `M`, or `G` suffix.

## 7. Inter-Component Interactions

- Reads `IslandConfig.sysEnabled`, `IslandConfig.sysPollInterval`, and
  `IslandConfig.sysNetInterface`.
- Read by `SystemMonitor.qml` (`cpuText`, `memText`, `rxText`, `txText`).

## 8. Usage Example

Omitted: singleton, accessed directly by name (`SystemStats.cpuText`,
`SystemStats.memText`, `SystemStats.rxText`, `SystemStats.txText`).
