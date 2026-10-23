# PrayerView

## 1. Component Overview

`PrayerView` is the expanded-island view for the adzan widget. It shows the
current clock and date, the next-prayer countdown with a dismiss button while
an alert is active, today's Imsak and five prayer times, and the cached
location.

The next prayer is emphasized. When no alert is running the countdown row is
absent and the view is a plain schedule.

## 2. Project Structure and Dependencies

- Instantiated by `Island.qml` as the `PRAYER` registry entry (wrapped in a
  `Component` with `uiScale`), loaded by `ExpandedIsland`'s `Loader`.
- Imports `QtQuick` only.
- Uses the `Prayer` (schedule, countdown, dismiss) and `Time` (clock face)
  singletons plus `IslandConfig` for type sizes and spacing.
- No build system; loaded directly by Quickshell.

## 3. Component Hierarchy and Role

Root is a `Column` sized to the loader's width. Children in order:

1. current time (`Time.time`) and date (`Time.date`);
2. an alert `Item` (visible only while `Prayer.alerting`) holding the
   `"Name in mm:ss"` label and the Dismiss button;
3. a `Repeater` of prayer rows driven by `Prayer.times`;
4. the location line;
5. the error/warning line.

The column reports a natural `implicitHeight`, which `ExpandedIsland` forwards
so the island can size itself.

## 4. Properties

| Property | Type | Default | Required | Description |
|----------|------|---------|----------|-------------|
| `uiScale` | real | — | Yes | Screen scale applied to all metrics. |
| `viewWidth` | real | derived | No (readonly) | Width of the enclosing `Loader`, used for row alignment. |

## 5. Signals

None.

## 6. Methods

None.

## 7. Inter-Component Interactions

- Reads `Prayer.alerting`, `nextName`, `countdownText`, `times`, `location`,
  `error` and `warning`; all are binding-driven, so the view updates as the
  seconds clock ticks or a refresh lands.
- Calls `Prayer.dismiss()` from the Dismiss button.
- Reads `Time.time`/`Time.date` for the always-visible clock.
- Uses `IslandConfig.clockExpandedSize`, `dateSize`, `prayerRowSize`,
  `prayerRowSpacing`, `prayerCountdownSize` and spacing tokens for sizing.

## 8. Usage Example

Omitted: this is a registered expanded view, not a reusable component. `Island`
wraps it as `PrayerView { uiScale: root.uiScale }`.
