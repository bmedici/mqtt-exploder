# Interface

Overall look and layout. Area contents: [connections](02-connections.md), [tree](03-tree.md), [details](04-details.md), [publish](05-publish.md).

---

## 1. Principles

- **Slightly tinted neutral surfaces.** Teal is an **accent**, reserved for selection, focus, the primary button and links.
- **Sentence case everywhere**: "Connect", "Details", "Messages (12)". Acronyms stay in capitals (TLS, QoS, JSON, URL, MQTT).
- **1 px borders and layered surfaces**, no shadows; only menus and the palette carry a soft shadow. Radii: [§2.2](#22-shapes-sizes-text).
- **Material outlined icons** (rounded as fallback), size 16, bundled with Flutter. No icon package.
- **One connection pill**, in the toolbar; it holds the only "Disconnect" button.
- **Every state = a dot and a word.** Colour never carries information alone.
- **Outside a session, the connection home fills the window** in place of the tree and details.
- **The publish composer is docked under the details**: the value stays visible while publishing.

---

## 2. Tokens

Every screen reads colours, sizes and durations from these tokens; nothing is hard-coded. Colours are hand-set per theme; no tint is derived from a seed colour.

### 2.1 Colours

| Role | Light | Dark | Use |
|---|---|---|---|
| window | `#F8F9F9` | `#0E1416` | Window background |
| pane | `#FFFFFF` | `#141B1E` | Panes (tree, details), cards, fake search field |
| sunken | `#F3F5F5` | `#10171A` | Toolbar, status bar, profile column, composer, filter bar, field backgrounds |
| line | `#E2E7E8` | `#233034` | Borders, separators, indent guides |
| ink | `#132022` | `#E4ECEE` | Primary text |
| muted | `#5F6F73` | `#93A4A8` | Secondary text |
| faint | `#95A3A6` | `#64767A` | Tertiary text, chevrons, counters, shortcuts |
| accent | `#335C67` | `#8FC3CF` | Selection, focus, primary button, links |
| onAccent | `#FFFFFF` | `#0E1416` | Text on accent |
| accentSoft | `#E3EEF0` | `#8FC3CF` at 14 % | Selection and highlight background |
| activity | `#3D8797` | `#7FC4D4` | Tree activity dot, curves |
| hover | ink at 5 % | ink at 5 % | Row hover |
| ok | `#1F9D63` | `#4CC38A` | Connected, send succeeded |
| warn | `#C77A0A` | `#F0B050` | Connecting, warnings, binary, refusals |
| error | `#D14343` | `#F07171` | Failure, errors, "Disconnect" |
| valueNumber | `#2563C9` | `#7AB0FF` | Numeric value |
| valueString | `#A2501B` | `#E8A070` | String |
| valueBool | `#8A3FC4` | `#C9A0FF` | Boolean |
| valueJson | = muted | = muted | JSON object or array, null |

### 2.2 Shapes, sizes, text

- **Radii**: 6 (buttons, fields, selected rows, tooltips); 10 (cards, sheets, dialogs); 12 (menus, palette, windows); pill (chips, connection pill).
- **Heights**: toolbar 44, status bar 26, filter bar 38.
- **Tree**: row 26 (Default), 22 (Compact), 44 (Touch); indent 16; chevron column 18.
- **macOS**: 76 px left inset in the toolbar for the traffic lights.
- **Type scale**: 11 / 12 / 13 / 15 / 20. Body 13 on desktop, 15 on touch. Weights 400 / 500 / 600.
- **Fonts**: system font for the UI (SF Pro on macOS, Segoe UI on Windows). Mono (Menlo, fallback SF Mono, Consolas, monospace) only for values, typed topics and code.
- **Tabular figures** for anything counted: rates, counters, times, sizes.
- **Numbers**: thin space (U+2009) as thousands separator, e.g. "53 210".
- **Durations**: hover 150 ms, enter 225 ms, exit 195 ms, node expand 300 ms; activity dot fade 3 s; autosave 500 ms after the last change.
- **Animations** (activity dot, chevron, pane opening) off when the system asks for reduced motion.

### 2.3 Components

| Component | Rule |
|---|---|
| Density | Compact on desktop, touch on touch devices. |
| Cards, dialogs | Zero elevation, 1 px line border, radius 10. |
| Menus, palette | 1 px line border, radius 12, soft shadow. |
| Primary button | Filled, accent background, onAccent text, 13 / 500. One per area. |
| Secondary button | Text or outlined, ink or accent text, 13 / 500. |
| Destructive button | Label in error. |
| Icon button | Icon 16, tooltip required. |
| Field | Dense, sunken background, line border, accent border on focus, radius 6. |
| Segmented control | Radius 6, active segment accentSoft with accent text. |
| Chip | Pill, 11 or 12 px; warn or error for a state, line otherwise. |
| Tabs | Sentence case 13 / 500, 2 px accent indicator. |
| Tooltip | 12 px, radius 6. |
| Resizable divider | 1 px line, 8 px hit area, resize cursor on hover. |
| Keyboard focus | Always visible, in accent, in every list (profiles, palette, tree). |

---

## 3. Window and platforms

- **Size**: 1024 × 720 on first launch, centred; minimum 800 × 500. Size and position remembered and restored.
- **Title**: "MQTT Exploder", "MQTT Exploder — <profile>" during a session. Shown in the Dock, the window switcher and, outside macOS, the native title bar.
- **macOS**: hidden title bar, traffic lights kept; the toolbar fills the title bar area, leaving 76 px on the left; any empty toolbar space drags the window, controls excepted.
- **Windows and Linux**: native title bar and buttons. Shortcuts use Ctrl ([§10](#10-keyboard-shortcuts)).
- **Minimum width**: every bar fits at 800 px; secondary items hide ([§4](#4-toolbar), [§5](#5-status-bar)).
- **Lifecycle**: closing the window ends the session and quits the app, macOS included.
- **Startup**: no splash screen; the window shows once settings and profiles are read.
- **Icon**: app icon in the Dock, taskbar and "About" box; no Dock badge or menu.
- **Auto-update** (phase 5 on macOS, phase 6 on Windows): checked at launch through the platform's native mechanism (Sparkle, WinSparkle); no in-window UI.
- **Telemetry**: none. No crash reports sent.

---

## 4. Toolbar

Height 44, sunken background, line bottom border. Left to right:

1. **macOS inset**, 76 px (drags the window).
2. **Connection pill** (pill, pane background, line border), shown **only during a session**, i.e. when the connection home does not fill the window.
   - Content: 8 px status dot (ok connected, warn connecting or reconnecting, error failed); profile name 13 / 600; host in muted, hidden below 760 px width; chevron.
   - Status label when not connected: "Connecting…", "Reconnecting · try 3"; on mobile, "Paused in background".
   - **Menu** (radius 12, soft shadow): one item per profile (click connects; a check marks the current one); separator; "Edit connections…" (⇧⌘O); "Disconnect" in error (⇧⌘D), the app's only disconnect button, no confirmation; it reads "Cancel" during an attempt.
3. **Pause**: outlined "Live" / "Paused" button, pause / play icon. Disabled with tooltip "Pause — coming soon" until pause ships (phase 2).
4. **Flexible space**, drags the window.
5. **Search / commands**: 240 px fake field, pane background, line border, radius 6; magnifier, "Search or run a command" in muted, "⌘K" key ("Ctrl K" outside macOS). Click opens the palette ([§6](#6-command-palette)). Below 900 px width: icon only, with tooltip.

No title, menu button or separate status indicator in the bar.

---

## 5. Status bar

Telemetry only. Height 26, sunken background, line top border, 12 muted text, tabular figures.

- **Left, always**: status dot and phase label ("Not connected", "Connecting…", "Connected", "Connection lost, reconnecting (attempt N)…", "Connection failed"); error message in error, if any. No URL: it is in the pill.
- **During a session**, items 16 px apart:
  - "2 subscriptions", then a warn chip "1 refused" if any are refused; the chip tooltip lists the refused topics;
  - 48 × 14 px sparkline of the last 60 s of throughput (one sample per second, activity stroke), then "1 240 msg/s";
  - "53 210 messages";
  - warn chip "Coalescing", tooltip "Showing the latest value per topic while traffic is high", while per-topic coalescing is active.
- **Right**: "Debug" button (terminal icon) toggles the debug panel ([§8](#8-debug-panel)). Error badge: errors logged since the panel was last opened; hidden at 0 or while the panel is open.
- **Narrow**: below 1000 px "messages" hides; below 860 px the sparkline hides. Phase label and "Debug" always stay.

---

## 6. Command palette

Opened by ⌘K, the toolbar fake field, and "Command palette…" in the View menu.

- **Window**: 440 px wide, 80 px from the top, radius 12, line border, soft shadow. Focused "Search or run a command" field, then a list in two groups, "Actions" and "Topics", headings 11 / 600 muted.
- **Actions**, filtered by label substring, shortcut on the right in faint:
  - "Connect to <profile>", one per profile;
  - "Disconnect" (⇧⌘D), during a session only;
  - "Edit connections…" (⇧⌘O);
  - "Copy topic path" (⇧⌘C) and "Copy value" (⌘C), when a topic is selected;
  - "Toggle side panel" (⌥⌘S), "Toggle debug log" (⇧⌘L);
  - "Preferences…" (⌘,);
  - "Filter topics: <text>", always offered when the field is not empty: closes the palette and applies the tree filter.
- **Topics**: from 2 characters, up to 30 nodes whose path contains the text, case-insensitive; the match is bold. Enter expands the ancestors, selects the node and scrolls it into view.
- **Keyboard**: ↑ / ↓ move the highlight (accentSoft background), Enter runs, Esc closes. Arrows drive the list even while the field has focus.
- **Phone**: full-screen search ([§12](#12-tablet-and-phone)).

---

## 7. Layout and panes

```
┌──────────────────────────────────────────────────────────────────────────┐
│ ●●●  (● Home broker  broker.local ⌄)  [Live]        [Search or run… ⌘K]  │ toolbar 44
├───────────────────────────────────────────┬┬─────────────────────────────┤
│ [Filter topics                          ] ││ Details                     │
│ ▾ home                                    ││                             │
│   ▸ livingroom              53 · 146      ││                             │
│   ▾ kitchen                               │├─────────────────────────────┤
│       temperature                  21.4 ● ││ Composer                    │
├───────────────────────────────────────────┴┴─────────────────────────────┤
│ Debug panel (collapsed by default)                                       │
├──────────────────────────────────────────────────────────────────────────┤
│ ● Connected · 2 subscriptions · ∿ 1 240 msg/s · 53 210 messages   Debug │ status bar 26
└──────────────────────────────────────────────────────────────────────────┘
```

- **Areas**: toolbar on top, status bar at the bottom. Between them: filter bar and tree on the left, side panel on the right; the debug panel below both when open.
- **Outside a session** (none, failed, or first attempt not yet through): the connection home takes the place of the tree and side panel; toolbar and status bar stay ([connections](02-connections.md)).
- **Tree | side panel divider**: sets the side panel width, default 40 % of the available width, minimum 250 px when open. Released below 30 px, the panel closes and keeps its last width, restored on reopen (⌥⌘S).
- **Side panel**: one column, no tabs; details on top ([details](04-details.md)), composer below ([publish](05-publish.md)), split by a horizontal divider; the composer collapses to one line.
- **Debug panel divider**: height 200 by default, minimum 80.
- **Remembered across launches** (autosaved, [§2.2](#22-shapes-sizes-text)): side panel width and open state, debug panel height and open state, composer height and collapsed state, window size and position.

---

## 8. Debug panel

Toggled by the status bar "Debug" button, ⇧⌘L and "Toggle debug log". It unfolds above the status bar.

- **Header**, 32 px: tabs "Messages (N)" and "Activity log (N)", 12 / 600; on the right, icon buttons "Copy" (whole tab as text) and "Clear".
- **Messages**: raw received messages, newest at the bottom, 2 000 max. One mono 12 line: time in muted, topic in 600, flags (QoS, retain) in muted, payload preview (500 characters max, hex for binary). Empty: "No message received".
- **Activity log**: 1 000 events max, in memory only. One mono 12 line: time `HH:mm:ss.SSS` in muted, coloured level (info muted, warning warn, error error), message, detail in muted. Empty: "No activity".
- **Scrolling**: virtualised list; follows new lines unless the user has scrolled up.
- **Logged events**: connection steps (request, transport open, TLS handshake, broker reply), subscriptions accepted or refused, disconnect, connection loss and reconnects, cancellation, timeouts, coalescing entered and left, profiles created, saved or deleted, certificates loaded or rejected, every error. Never one line per received message.

---

## 9. Menus, preferences and dialogs

### 9.1 Menu bar (macOS)

| Menu | Items |
|---|---|
| MQTT Exploder | "About MQTT Exploder" · "Preferences…" (⌘,) · "Hide MQTT Exploder" (⌘H) · "Quit MQTT Exploder" (⌘Q) |
| Edit | "Undo" (⌘Z) · "Redo" (⇧⌘Z) · "Cut" (⌘X) · "Copy" (⌘C) · "Paste" (⌘V) · "Select all" (⌘A), acting on the focused field |
| View | "Command palette…" (⌘K) · "Toggle side panel" (⌥⌘S) · "Toggle debug log" (⇧⌘L) |
| Connection | "Edit connections…" (⇧⌘O) · "Disconnect" (⇧⌘D), enabled during a session only |
| Window | "Minimize" (⌘M) · "Zoom" |

Windows and Linux have no native menu bar: the same commands go through the palette and shortcuts ([§10](#10-keyboard-shortcuts)).

### 9.2 Preferences

Opened by "Preferences…" (⌘,, menu or palette). Dialog 680 px wide, radius 10, title "Preferences". Every change applies and saves immediately; no "Save" button. "Close" or Esc close it.

| Section | Settings |
|---|---|
| "Appearance" | "Theme": "System" (default), "Light", "Dark" (phase 5) |
| "Topic tree" | "Open automatically down to": "Level 0 (root)", "Level 1", "Level 2" · "Row density": "Compact", "Default", "Touch" ([tree](03-tree.md)) |
| "Message history" | "Remove messages older than" … "then keep at most" … ([data](07-data.md)) |
| "Payload decoding" | Regex rules on the last topic segment, checkbox "Detect gzip, bzip2 and xz by their signature when no rule matches", buttons "Add rule" and "Reset to defaults" ([tree](03-tree.md)) |

Section headings 12 / 600 muted; help text 12 muted.

### 9.3 About box

Opened by "About MQTT Exploder". Dialog, radius 10: app icon; "MQTT Exploder" in 15 / 600; "Version <x.y.z>" in muted; "MIT License" and "© BM Conseil" in muted; "Close" button. Esc closes.

### 9.4 Confirmation

Dialog, radius 10: title, text, then "Cancel" and the action button on the right. Destructive action: button label in error. Esc or a backdrop click cancels.

| Title | Text | Button |
|---|---|---|
| "Delete connection" | "Delete the connection "<name>"? This cannot be undone." | "Delete" |
| "Delete retained" (phase 3) | empty retained message published on the topic ([details](04-details.md)) | "Delete" |
| "Delete subtree" (phase 2) | empty retained message published on the topic and all its subtopics ([tree](03-tree.md)) | "Delete" |

### 9.5 Feedback and errors

- **No transient banners.** Feedback shows where the action happens: sending in the composer, session errors in the connection home and status bar, everything else in the activity log and the "Debug" badge.
- **Render error** (phase 5): the failing view shows an error box "This view failed to render" with "Copy details" in its place; the rest of the window keeps working and the error is logged. No data is cleared.

---

## 10. Keyboard shortcuts

On macOS the menu bar carries the shortcuts; on Windows and Linux they are declared at window level (phase 6). Displayed labels (menus, palette, fake field) use symbols on macOS and "Ctrl" elsewhere.

| Action | macOS | Windows / Linux |
|---|---|---|
| Command palette | ⌘K | Ctrl+K |
| Edit connections | ⇧⌘O | Ctrl+Shift+O |
| Disconnect / cancel attempt | ⇧⌘D | Ctrl+Shift+D |
| Side panel | ⌥⌘S | Ctrl+Alt+S |
| Debug panel | ⇧⌘L | Ctrl+Shift+L |
| Preferences | ⌘, | Ctrl+, |
| Quit | ⌘Q | Ctrl+Q |
| Filter the tree | ⌘F | Ctrl+F |
| Copy value / path (tree) | ⌘C / ⇧⌘C | Ctrl+C / Ctrl+Shift+C |
| Expand / collapse all (tree) | Space | Space |
| Publish (composer) | ⌘↩ | Ctrl+Enter |
| Close palette, sheet, dialog | Esc | Esc |

Area-specific shortcuts (tree, connection home, composer) are in their files.

---

## 11. Accessibility

- Dot-and-word states ([§1](#1-principles)), reduced motion ([§2.2](#22-shapes-sizes-text)), visible focus ([§2.3](#23-components)).
- Abbreviated items (counters, chips, icon-only buttons) have a tooltip with the full words.
- Contrast: ink and muted on pane and sunken reach at least 4.5:1; faint is for secondary information only.
- Everything is keyboard-reachable; every icon button has a screen-reader label.

---

## 12. Tablet and phone

(phase 7) Window width picks the layout; tree, details and composer are the same components everywhere.

| Width | Layout |
|---|---|
| ≥ 1024 px | Desktop: toolbar, tree, details and composer, status bar. Also iPad in landscape. |
| 600–1023 px | Tree and details side by side, fixed 45 / 55 ratio, no resizable divider. Composer as a bottom sheet. Status bar reduced to throughput and "Debug". |
| < 600 px | Phone: level-by-level navigation, topic page, bottom tabs. |

**Phone** (< 600 px):

- **Level navigation**: one page per tree level, headed by a clickable breadcrumb "Home broker / home / livingroom". 52 px rows: name, value always visible below or on the right, child count and chevron.
- **Topic page**: the details ([details](04-details.md)), with a "Publish" button that opens the composer as a bottom sheet over the visible page.
- **Bottom tabs**: "Topics", "Publish", "Activity", "Brokers". "Brokers" opens the connection home full page; "Activity" opens the activity log.
- **Search**: the palette becomes a full-screen search screen, field on top.

**Touch rules**, on any touch device:

- targets at least 44 px, body 15–16, screen safe areas respected;
- hover actions become swipes ("Copy", "Publish here") and long-press menus;
- resizable dividers become fixed layouts;
- connection editing and publishing open as bottom sheets;
- density follows the input device: an iPad with a trackpad can use Default.

**Background**: the system suspends network connections. The pill and status bar show "Paused in background — reconnecting"; the session reconnects on return to the foreground.
