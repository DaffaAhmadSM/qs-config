# Prayer

## 1. Component Overview

`Prayer` is the singleton behind the adzan/prayer widget. It runs
`prayer.py` to keep a small SQLite cache of this month's and next month's
Kemenag schedule, then exposes today's row (Imsak plus the five prayers) and
the pre-adzan countdown.

The countdown starts `IslandConfig.prayerAlertMinutes` minutes before each of
the five prayers. It can be dismissed, and a dismissal is remembered per prayer
so it survives a shell reload. `prayer.py` prints one JSON line; this singleton
parses it and never talks to the network itself.

## 2. Project Structure and Dependencies

- Declared with `pragma Singleton`; read by name (`Prayer.alerting`,
  `Prayer.times`, `Prayer.dismiss()`).
- Imports `QtQuick`, `Quickshell` (for `Singleton`, `SystemClock`,
  `PersistentProperties`) and `Quickshell.Io` (for `Process`,
  `StdioCollector`).
- Runs `/usr/bin/python3` with `Quickshell.shellPath("prayer.py")`, passing
  `--prov` (`IslandConfig.prayerProvince`) and `--kabko`
  (`IslandConfig.prayerKabko`). The script uses only the Python standard
  library to query the Kemenag SIHAT endpoints (`/api/sihat/provinsi`,
  `/api/sihat/kabko`, `/api/sihat/jadwal`) when a sync is needed and stores its
  cache at `$XDG_CACHE_HOME/quickshell/prayer.db` (usually
  `~/.cache/quickshell/prayer.db`). The cache records which province and
  kabupaten/kota names produced it and is wiped immediately when those names
  change, so a different location never reuses stale times.
- Read by `CollapsedBar.qml` (countdown face, prayer chip),
  `PrayerView.qml` (rows and dismiss button) and `Island.qml` (view registry,
  auto-select on expand). `IslandConfig` gates it with `prayerEnabled`.
- No build system or registration; Quickshell loads the files directly.

## 3. Component Hierarchy and Role

Root is `Singleton`. It owns a `Seconds`-precision `SystemClock`, a `Process`
for the sync script, a retry `Timer`, and a `PersistentProperties` block for the
dismissed key. Everything else is derived from the script payload plus the
clock.

The script refreshes the cache when today's row is missing, when the database
is empty (current + next month), and from the 15th of the month when next
month's rows are still missing. The widget refreshes once per day on date
change, not continuously.

## 4. Properties

| Property | Type | Default | Required | Description |
|----------|------|---------|----------|-------------|
| `enabled` | bool | `IslandConfig.prayerEnabled` | No (readonly) | Master switch; when false the process does not run and no alert is raised. |
| `province` | string | `IslandConfig.prayerProvince` | No (readonly) | Configured province name passed to `prayer.py --prov`. |
| `kabko` | string | `IslandConfig.prayerKabko` | No (readonly) | Configured kabupaten/kota name passed to `prayer.py --kabko`. |
| `prayerNames` | var | `["Subuh","Dzuhur","Ashar","Maghrib","Isya"]` | No (readonly) | The five prayers that participate in the countdown, in order. |
| `location` | string | `""` | No | `kabko, prov` from the last successful API response. |
| `date` | string | `""` | No | Date (`YYYY-MM-DD`) the loaded row belongs to. |
| `times` | var | `[]` | No | Today's visible rows as `{ name, time }`, Imsak first then the five prayers. `time` is `HH:MM`. |
| `tomorrowSubuh` | string | `""` | No | Tomorrow's Subuh time, used for the countdown after Isya. |
| `loading` | bool | `false` | No | True while `prayer.py` is running. |
| `pendingRefresh` | bool | `false` | No | Queues a follow-up `refresh()` when location config changes while a run is already in flight. |
| `error` | string | `""` | No | Fatal problem (no usable cached row). Retries every 15 minutes while set. |
| `warning` | string | `""` | No | Non-fatal sync problem, e.g. next month's API call failed while today's row came from cache. |
| `dateKey` | string | derived | No (readonly) | Current local date as `YYYY-MM-DD`. Changing it triggers a refresh. |
| `next` | var | derived | No (readonly) | Next prayer as `{ name, time, at, tomorrow }`, or `null` before any data is loaded. |
| `nextName` | string | derived | No (readonly) | Name of the next prayer (empty when `next` is null). |
| `nextTime` | string | derived | No (readonly) | `HH:MM` of the next prayer. |
| `secondsToNext` | int | derived | No (readonly) | Whole seconds until the next prayer; counted from the seconds clock. |
| `alertSeconds` | int | derived | No (readonly) | `prayerAlertMinutes * 60`; the alert window length. |
| `alertKey` | string | derived | No (readonly) | Stable identity of the current alert, `YYYY-MM-DD:Name`. |
| `dismissed` | bool | derived | No (readonly) | True when the current `alertKey` was dismissed by the user. |
| `alerting` | bool | derived | No (readonly) | True inside the alert window (`0 < secondsToNext <= alertSeconds`), not dismissed, and enabled. |
| `countdownText` | string | derived | No (readonly) | `secondsToNext` formatted as `mm:ss`. |
| `alertText` | string | derived | No (readonly) | `"Name mm:ss"`, the collapsed-bar countdown label. |

The dismissed key lives in `PersistentProperties` under `reloadableId:
"prayer"` and is not exposed directly.

## 5. Signals

None declared. Property changes from the parsed payload and the clock drive the
widgets through bindings.

## 6. Methods

#### refresh() : void
Starts `prayer.py` if the widget is enabled and no run is already in flight.
Called on completion, on date change, and by the retry timer. No-op otherwise.

#### reloadForLocation() : void
Clears loaded schedule state (`location`, `date`, `times`, `tomorrowSubuh`,
`error`, `warning`) when `province` or `kabko` changes, then triggers
`refresh()` (or sets `pendingRefresh` if a sync is already running).

#### dismiss() : void
Stores the current `alertKey` as dismissed. The countdown hides until the next
prayer's alert key differs.

#### apply(string text) : void
Parses the script's JSON line and updates `location`, `date`, `times`,
`tomorrowSubuh`, `error` and `warning`. Invalid JSON or a failed payload leaves
the previous rows in place and sets `error`.

#### timeOf(string name) : string
Returns today's `HH:MM` for a prayer name, or an empty string.

#### toDate(string dayKey, string hhmm) : var
Builds a local `Date` from `YYYY-MM-DD` plus `HH:MM`; returns `null` for invalid
input.

#### findNext(date now) : var
Returns the first of the five prayers still ahead of `now`, else tomorrow's
Subuh. Used by the `next` binding.

#### mmss(int seconds) : string
Formats whole seconds as zero-padded `mm:ss`.

## 7. Inter-Component Interactions

- `IslandConfig.prayerEnabled` gates the process, the chip, the expanded view
  and the countdown. `prayerProvince` and `prayerKabko` set the target
  location; `prayerAlertMinutes` sets the window length.
- `CollapsedBar` binds its countdown face to `alerting`/`alertText` and adds a
  prayer chip when the feature and chip flags are on.
- `Island` appends the `PRAYER` view when enabled, opens it from the prayer
  chip, and selects it automatically when expanding during an active alert.
- `PrayerView` reads `times`, `location`, `nextName`, `countdownText`, `error`
  and `warning`, and calls `dismiss()`.
- The `SystemClock` is independent of `Time`'s minutes clock so only the
  countdown re-evaluates each second.

## 8. Usage Example

Omitted: singleton, not instantiated by callers. Typical reads:

- `Prayer.alerting`
- `Prayer.alertText`
- `Prayer.times`
- `Prayer.dismiss()`
