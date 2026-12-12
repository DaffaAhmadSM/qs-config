# DESIGN

Design guideline for this Quickshell configuration. It documents the design
system as built, so future changes stay consistent with it. It is not a
redesign brief.

The shell is a Quickshell dynamic island for the Hyprland Wayland compositor.
One island exists per monitor, shown on the focused monitor, plus a top-left
workspace notch, a top-right system monitor notch, and a notification overlay.
All visuals derive from `IslandConfig.qml`; no component hardcodes its own
colours or sizes.

## 1. Identity

- **Theme:** Kanagawa, dark-only. Colours come from `IslandConfig`.
- **Surface:** a top-of-screen island. Default is a flush "bathtub" notch whose
  flat top meets the screen edge; an optional floating pill sits slightly below
  the edge.
- **Focus model:** the island is only visible on the focused monitor. Without
  Hyprland focus information it is shown on every monitor.
- **Scaling:** `uiScale` is `screen.height / 1080`. Every metric token is
  multiplied by `uiScale` inside components, so the same values render
  consistently on 1080p, 1440p and 4K.
- **Restraint:** one compact surface, a single active content node, and motion
  only where it communicates state.

## 2. Structural rule

Exactly one island content node exists at a time:

- **Collapsed:** `CollapsedBar`.
- **Expanded:** `ExpandedIsland`.

`Island` holds a single `Loader` that instantiates one or the other; it never
instantiates both. A new feature is added by extending one of these two states
or by adding a view to the `views` registry, not by adding a parallel surface.

## 3. Tokens

`IslandConfig.qml` is the single source of truth. Values are base pixels at
1080p and are multiplied by `uiScale`.

### Sizes

| Token | Value | Use |
|-------|------:|-----|
| `widthCollapsed` | 290 | Collapsed island width |
| `widthExpanded` | 400 | Expanded island width |
| `heightCollapsed` | 32 | Collapsed height |
| `heightExpanded` | 200 | Minimum expanded height (grows to the view) |
| `radiusCollapsed` | 16 | Collapsed corner radius |
| `radiusExpanded` | 26 | Expanded corner radius |
| `topMargin` | 2 | Gap above the pill in non-notch mode |

### Spacing scale

| Token | Value |
|-------|------:|
| `spacingXxs` | 2 |
| `spacingXs` | 4 |
| `spacingSm` | 6 |
| `spacingMd` | 8 |
| `spacingLg` | 10 |
| `spacingXl` | 16 |

Components use `Math.round(IslandConfig.spacing* * uiScale)`; there are no
ad-hoc spacing literals.

### Notch

| Token | Value | Meaning |
|-------|------:|---------|
| `islandNotch` | true | Use the flush bathtub silhouette |
| `islandNotchTopRadius` | 22 | Concave fillet pinching off the top edge |
| `islandNotchBottomRadius` | 18 | Convex bottom corners |
| `expandedPaddingY` | 14 | Inner vertical padding of expanded content |

### Colours (Kanagawa)

| Token | Hex | Role |
|-------|-----|------|
| `background` | `#1F1F28` | Default surface (`sumiInk1`) |
| `darkBackground` | `#16161D` | Darkest surface (`sumiInk0`) |
| `lighterBackground1` | `#2A2A37` | Raised surface (`sumiInk2`) |
| `lighterBackground2` | `#363646` | Hover surface (`sumiInk3`) |
| `darkForeground` | `#C8C093` | Dim foreground (`oldWhite`) |
| `foreground` | `#DCD7BA` | Primary text/icons (`fujiWhite`) |
| `darkerForeground` | `#54546D` | Borders, muted text (`sumiInk4`) |
| `accent` | `#223249` | Selection/highlight (`waveBlue1`) |

Rules:

- Components reference tokens only. Raw hex belongs in `IslandConfig` alone.
- `foreground` is for content; `darkerForeground` for borders and secondary
  text; `accent` for selection, never for decoration that is not interactive.
- Card surfaces: `notifCardSurface` = `darkBackground`, border
  `darkerForeground`, hover surface `lighterBackground2`.
- Opacity is used for emphasis (muted labels 0.4–0.8), not as a colour.

## 4. Geometry and layout

### Collapsed bar

The bar splits into `[clock][chips]` on hover. `split` animates 0→1.

| Token | Value | Meaning |
|-------|------:|---------|
| `hoverPillFraction` | 0.6 | Share of width the clock keeps; chips split the rest |
| `bubbleIconSize` | 18 | Chip icon size |
| `bubbleRadius` | 16 | Chip corner radius |
| `bubbleSegmentGap` | 6 | Space between split segments |
| `bubbleHoverMargin` | 8 | Inset of split content from the bar edges |
| `bubbleHoverPadding` | 8 | Hover tolerance around the bar |
| `bubbleHoverLatch` | 240 ms | Hover kept after the cursor leaves |

Chips are ordered outwards from the clock. Sides are configurable per chip
(`notifBubbleSide`, `trayBubbleSide`, `powerBubbleSide`) and default to
notification right, tray right, power left.

### Expanded island

A title header (`headerHeight 16`, `headerSize 12`) sits above the active view.
Side navigation strips are `navTargetWidth 80` wide; the view gets the middle
`widthExpanded − 2 × navTargetWidth`. The island height grows to
`header + spacing + view height + 2 × expandedPaddingY`.

### Workspaces notch

Top-left panel, one per monitor, dropped by a `wsHoverHeight 24` hover band.

| Token | Value |
|-------|------:|
| `wsNotchTopRadius` / `wsNotchBottomRadius` | 19 / 19 |
| `wsPaddingY` / `wsPaddingX` | 6 / 30 |
| `wsItemSize` / `wsItemSpacing` | 20 / 9 |
| `wsFontSize` / `wsRadius` | 12 / 8 |

Slots are 1–10. The active slot carries a sliding `accent` highlight. Empty and
off-monitor slots remain clickable.

### System monitor notch

Top-right panel, one per monitor, mirroring the workspace notch (`sysHoverHeight
24`, `sysNotchTopRadius / sysNotchBottomRadius 19 / 19`, `sysPaddingY /
sysPaddingX 6 / 30`, `sysItemHeight 20`, `sysIconSize 14`, `sysFontSize 12`).
Displays CPU %, binary RAM (GiB/MiB), and internet RX/TX rates (bytes/sec) in
fixed-width slots, and launches `sysMonitorCmd` on click.

### Notification sidebar

| Token | Value |
|-------|------:|
| `notifSidebarWidth` | 340 |
| `notifSidebarPadding` | 12 |
| `notifSidebarRadius` | 20 |
| `notifPilePeek` / `notifPileInset` | 6 / 6 |
| `notifPileMax` | 3 |
| `notifAnimStagger` | 0 (staggered exit disabled; set >0 to stagger) |

Groups with two or more notifications collapse into a card pile; expanding fans
the members downward with a per-row stagger.

### Notification cards and toasts

| Token | Value |
|-------|------:|
| `notifCardPadding` / `notifCardSpacing` / `notifCardRadius` | 10 / 8 / 14 |
| `notifThumbSize` | 44 |
| `notifBodyMaxLines` | 6 |
| `notifToastWidth` | 320 |
| `notifToastGap` | 8 |
| `notifToastTopMargin` / `notifToastRightMargin` | 48 / 12 |
| `notifToastMax` | 5 |
| `notifToastDuration` | 3100 ms |

### Tray and power popups

Tray: `trayPopupPadding 6`, `trayPopupRadius 14`, `trayItemSize 24`,
`trayItemSpacing 6`, `trayPopupMaxHeight 260`. Power: `powerPopupWidth 160`,
`powerRowHeight 30`, `powerRowSpacing 2`, icon 16, label 12,
`powerConfirmWidth 72` per confirmation button. Both anchor to the collapsed
bar and centre on the chip that opened them.

## 5. Typography

All sizes are tokens scaled by `uiScale`. There is no separate type-scale
singleton; the token names encode the role.

| Role | Token | Size |
|------|-------|-----:|
| Collapsed clock/workspace | `clockCollapsedSize` | 14 |
| Expanded clock | `clockExpandedSize` | 30 |
| Date | `dateSize` | 12 |
| View header | `headerSize` | 12 |
| Nav arrow | `arrowSize` | 22 |
| Notification title | `notifTitleSize` | 16 |
| Notification app name | `notifAppNameSize` | 11 |
| Notification summary | `notifSummarySize` | 13 |
| Notification body | `notifBodySize` | 12 |
| Notification close | `notifCloseSize` | 13 |
| Media title | `mediaTitleSize` | 14 |
| Media artist | `mediaArtistSize` | 11 |
| Media control | `mediaControlSize` | 16 |
| Power label | `powerLabelSize` | 12 |
| Workspace number | `wsFontSize` | 12 |
| System monitor | `sysFontSize` | 12 |

Hierarchy is expressed through size, weight and opacity: titles are bold, labels
muted, metadata 0.5–0.7 opacity. Long body text wraps and is clamped to
`notifBodyMaxLines` with an ellipsis.

## 6. Motion

Motion communicates state, never decoration.

| Token | Value | Use |
|-------|------:|-----|
| `animationDuration` | 240 ms | Movement, height, cross-fades |
| `hoverDuration` | 160 ms | Colour/opacity hover fades |
| `pressDuration` | 160 ms (0 under reduced motion) | Press feedback |
| `motionDuration` | 240 ms or 0 | Movement, gated by reduced motion |
| `reduceMotion` | false | When true, movement collapses to instant |
| `easeOut` | `[0.23, 1, 0.32, 1, 1, 1]` | Enter/exit, drawer, most transitions |
| `easeInOut` | `[0.77, 0, 0.175, 1, 1, 1]` | On-screen movement |
| `easeDrawer` | `[0.32, 0.72, 0, 1, 1, 1]` | Panel slide |

Rules:

- Movement animations use `motionDuration`; opacity and colour keep
  `animationDuration`/`hoverDuration` even under reduced motion.
- The collapsed split, view cross-fade, drawer slide, pile fan-out and row
  add/remove all use these tokens.
- Press feedback is a small scale-down (≈0.98) with `pressDuration`.
- Do not animate the whole island's width/height as a decorative effect; the
  existing open/close morph is the only layout animation of the surface.

## 7. Components

| Component | Role | States |
|-----------|------|--------|
| `CollapsedBar` | Clock/workspace face + chip strip | split 0/1, hover, workspace swap |
| `BubbleChip` | One clickable chip | hidden, hover, pressed, disabled |
| `ExpandedIsland` | Title + active view + nav | view cross-fade, hover arrows |
| `ClockView` | Time and date | static |
| `MediaView` | MPRIS art/title/artist/controls | available/disabled controls |
| `Workspaces` | Top-left workspace notch | hidden, shown, active slot |
| `SystemMonitor` | Top-right system stats notch | hidden, shown, hover, pressed |
| `TrayPopup` | System-tray icon column | open/closed, item hover |
| `PowerPopup` | Session actions | list, inline confirm |
| `NotificationCard` | One notification | hover, pressed, collapsed |
| `NotificationSidebar` | Grouped notification panel | open/closed, group expanded/tucked |
| `NotificationToasts` | Transient popup stack | visible, hidden, hover-paused expiry |

Cards and chips are clickable surfaces with a 1 px border and colour-only hover
feedback; text dims rather than changing colour.

## 8. Interaction and input

- **Expand:** click the collapsed bar.
- **Dismiss:** click outside or press `Escape` (closes sidebar, then tray, then
  power, then the island).
- **Navigate views:** `←`/`→` or mouse wheel; the side strips are clickable.
- **Hover split:** hovering the collapsed bar reveals the chips after the
  `bubbleHoverLatch` debounce.
- **Chips:** left click opens tray/power/notification sidebar; right-clicking
  the notification chip toggles do-not-disturb.
- **Workspaces:** reach the top-left band to drop the panel; click a slot to
  focus its workspace (creating it on this monitor if absent).
- **System monitor:** reach the top-right band to drop the panel (when
  `sysAlwaysShow` is off); click the notch to launch `sysMonitorCmd`.
- **Notifications:** click a card to fire its default action; right-click a
  card to dismiss it; the body and action buttons are explicit; toasts pause
  expiry while hovered.
- **Groups:** click a collapsed pile to expand; use the header to collapse or
  clear the group.
- **Reduced motion:** all movement becomes instant; nothing relies on animation
  to be understandable.

## 9. Accessibility

- Custom controls set `Accessible.role` and `Accessible.name`; decorative icons
  and glyphs set `Accessible.ignored: true`.
- State is never carried by colour alone: labels, icons and text accompany
  muted/accent states.
- `reduceMotion` is the project's reduced-motion switch (Qt has no built-in
  prefers-reduced-motion query).
- Known gap: interactive items are pointer-driven; they do not set
  `activeFocusOnTab` or `KeyNavigation`. Global shortcuts cover Escape and
  arrow navigation for the island itself.

## 10. Do / Don't

| Do | Don't |
|----|-------|
| Read sizes, colours and motion from `IslandConfig` | Hardcode hex values or pixel sizes in components |
| Keep one island content node at a time | Instantiate collapsed and expanded together |
| Add a view as `<Name>View.qml` with `required property real uiScale` and a natural `implicitHeight`, then register it in `views` | Add a parallel surface or a second loader path |
| Gate movement on `motionDuration`/`reduceMotion` | Animate movement when reduced motion is on |
| Wrap user-visible strings in `qsTr()` | Bake text into images or leave it untranslated |
| Use `foreground`/`darkerForeground`/`accent` by role | Reuse accent decoratively on non-interactive elements |
| Use the spacing scale | Introduce new one-off spacing literals |
