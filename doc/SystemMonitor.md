# SystemMonitor

## 1. Component Overview

`SystemMonitor` draws a top-right bathtub notch on every monitor, mirroring
`Workspaces` on the opposite corner. It displays live CPU usage (`%`), RAM
usage (`G`/`M`), and internet download/upload speeds (`↓`/`↑` in bytes/sec),
and launches a system monitor (default `ghostty -e btop`) when clicked.

## 2. Project Structure and Dependencies

- Instantiated by `shell.qml`, once per screen.
- Imports `QtQuick`, `QtQuick.Shapes`, and `Quickshell`.
- Reads the `IslandConfig` and `SystemStats` singletons and uses `Icon`
  (`assets/cpu.svg`, `assets/ram.svg`).
- No build system; loaded directly by Quickshell.

## 3. Component Hierarchy and Role

Root is `PanelWindow` anchored top-right (`aboveWindows: true`,
`ExclusionMode.Ignore`). It matches `Workspaces`'s hover show/hide state machine
with an input `mask`, bathtub `Shape`, clickable `MouseArea`, and a `Row` of
fixed-width `Text` slots measured via `TextMetrics` so numbers never jitter
horizontally.

## 4. Properties

| Property | Type | Default | Required | Description |
|----------|------|---------|----------|-------------|
| `monitor` | `ShellScreen` | — | Yes | The screen this panel belongs to. |
| `uiScale` | real | — | Yes | Screen scale applied to all metrics. |
| `pad` | int | derived | No (readonly) | Scaled vertical padding (`sysPaddingY`). |
| `padX` | int | derived | No (readonly) | Scaled horizontal padding (`sysPaddingX`). |
| `itemH` | int | derived | No (readonly) | Scaled content row height (`sysItemHeight`). |
| `fontPx` | int | derived | No (readonly) | Scaled metric font size (`sysFontSize`). |
| `notchTop` | real | derived | No (readonly) | Scaled top fillet radius (`sysNotchTopRadius`). |
| `notchBottom` | real | derived | No (readonly) | Scaled bottom corner radius (`sysNotchBottomRadius`). |
| `hovered` | bool | `false` | No | Whether the pointer is over the hover band/panel. |
| `shown` | bool | derived | No (readonly) | `IslandConfig.sysAlwaysShow || hovered`. |

## 5. Signals

None declared.

## 6. Methods

None declared. Clicking the panel runs `Quickshell.execDetached(IslandConfig.sysMonitorCmd)`.

## 7. Inter-Component Interactions

- `shell.qml` sets `monitor` and `uiScale`.
- Binds `SystemStats.cpuText`, `SystemStats.memText`, `SystemStats.rxText`, and
  `SystemStats.txText`.
- Uses `IslandConfig.sys*` tokens, `bubbleHoverLatch`, `hoverDuration`,
  `pressDuration`, `motionDuration`, and `easeOut`.
- `NotificationToasts` sits below this notch (`notifToastTopMargin: 48`);
  `NotificationSidebar` runs on `WlrLayer.Overlay` above it.

## 8. Usage Example

Omitted: this is a top-level `PanelWindow`, not an embeddable component.
