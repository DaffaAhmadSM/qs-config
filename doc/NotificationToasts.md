# NotificationToasts

## 1. Component Overview

`NotificationToasts` is the transient stack of new notifications in the
top-right corner. It is backed by the `Notifications.toasts` `ListModel`, so
adding or removing one toast animates only that toast. Each toast auto-expires
after a fixed duration, unless the pointer is resting on it. It runs in its own
tightly-sized `PanelWindow` (`WlrLayershell.namespace:
IslandConfig.notifLayerNamespace`) so Hyprland's `no_screen_share` layer rule
protects notifications without blacking out the entire desktop.

A developer reaches for this component to change toast behaviour (stacking,
expiry, hover pause, unmap timing) or presentation.

## 2. Project Structure and Dependencies

- Instantiated by `Island.qml` per monitor.
- Imports `QtQuick`, `Quickshell` (`ShellScreen`, `PanelWindow`) and
  `Quickshell.Wayland` (`WlrLayershell`, `WlrLayer`).
- Uses the `Notifications` singleton and the `NotificationCard` and
  `IslandConfig` types.
- No build system; loaded directly by Quickshell.

## 3. Component Hierarchy and Role

Root is `PanelWindow` anchored top-right, with a two-stage close sequence
(`blankTimer` -> `unmapTimer`) so a 100% transparent frame is committed before
Wayland unmaps the layer surface (preventing compositor close-fade leaks).
Inside sits a `content` `Item` (hidden via `blanked` before unmap and faded by
`hidden`) containing a `ListView` bound to `Notifications.toasts` with
add/remove/displaced transitions, whose delegate is a `NotificationCard` wrapped
with an expiry `Timer` and a `HoverHandler`.

## 4. Properties

| Property | Type | Default | Required | Description |
|----------|------|---------|----------|-------------|
| `monitor` | `ShellScreen` | — | Yes | Target screen for the `PanelWindow`. |
| `monitorFocused` | bool | — | Yes | Whether this screen is currently focused; losing focus blanks and unmaps the surface. |
| `uiScale` | real | — | Yes | Screen scale applied to all metrics. |
| `hidden` | bool | `false` | No | Fades the whole stack out (used while the sidebar covers the toast corner). |
| `widthPx` | real | derived | No (readonly) | Scaled toast width (`notifToastWidth`). |
| `active` | bool | derived | No (readonly) | `monitorFocused && Notifications.toasts.count > 0 && !hidden`. |
| `keepMapped` | bool | `false` | No | Imperative window `visible` state; stays `true` until exit animations finish and a blank frame commits. |
| `blanked` | bool | `false` | No | Hides `content` just before unmapping so Wayland receives an empty transparent buffer. |
| `lastHeight` | real | `1` | No | Preserves non-zero window height while the exit/blank tail runs. |

## 5. Signals

None declared.

## 6. Methods

None.

## 7. Inter-Component Interactions

- `Island` sets `monitor`, `monitorFocused`, `uiScale` and `hidden`
  (`notificationsOpen`).
- The `ListView.model` is `Notifications.toasts`; each delegate carries a `key`
  role and sets `notification: Notifications.objectFor(key)`.
- A toast's `onClosed` calls `Notifications.dropKey(key)`; an expiry `Timer`
  (interval `notifToastDuration`) also calls it, and is stopped while hovered
  and restarted on unhover.
- Toast transitions (`add`/`remove`/`displaced`) use `IslandConfig.motionDuration`
  (and `animationDuration` for `remove` opacity fade) with `easeOut`.
- Reads `IslandConfig.notifLayerNamespace`, `notifToast*`, `notifToastWidth` and
  motion tokens.

## 8. Usage Example

```qml
NotificationToasts {
  id: notifToasts
  monitor: root.monitor
  monitorFocused: root.focused
  uiScale: root.uiScale
  hidden: root.notificationsOpen
}
```
