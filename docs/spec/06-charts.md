# 06 — Charts

Later feature, delivered after the details pane ([details](04-details.md)). Curves of numeric topic values, gathered in a charts panel per connection. Tokens: [interface §2](01-interface.md).

## 1. Model

| Parameter | Values | Default |
|---|---|---|
| Topic | full path | required |
| Field | dotted JSON path (§2) | none = whole payload |
| Time window | duration (§6) | none = "All" |
| Y range | `from`, `to` (numbers, each optional) | automatic |
| Interpolation | "Smooth", "Linear", "Step" | "Smooth" |
| Width | "Auto", "Full", "Half", "Third" | "Auto" |
| Colour | a series colour (§7.4) | activity |

- Identity = (topic, field). Missing and empty field are the same (whole payload).
- The list is ordered; list order is display order.
- Every change (add, setting, move, delete) is saved with the connection's view state ([data §2](07-data.md)). Displaying a chart writes nothing.

## 2. Plottable values

Each message yields one point (x = local receipt time, y = number).

- The payload goes through the topic's decoder ([tree](03-tree.md)), then is read as text.
- With a field: text parsed as JSON; invalid JSON or missing field → no point. Path: segments split on `.`, `\.` for a literal dot, array indexes as digits (`sensors.0.temp`).
- Number conversion, in order:
  1. JSON number → as is; `NaN` and infinities → no point;
  2. JSON boolean → `true` 1, `false` 0, at a field or the root;
  3. decimal text, whitespace ignored (`"42"`, `" 3.5 "`, `"-1e3"`) → that number;
  4. decimal-comma text (`"3,5"`, `"-0,25"`) → number;
  5. exactly `on` / `off`, `true` / `false` (case-insensitive) → 1 / 0;
  6. otherwise → no point (`"0x1A"`, `""`, `null`, objects, arrays).
- Messages without a point stay in the buffer (§6) and draw nothing.
- Changing the decoder recomputes points immediately.

## 3. Adding a chart

Entry points, all with the "chart" icon (outlined, 16) and tooltip "Add to charts":

| Where | Condition | Adds |
|---|---|---|
| Value card header ([details](04-details.md)) | last value plottable | (topic, whole payload) |
| Gutter of a card JSON line | line literal plottable | (topic, literal path) |
| Palette: "Add to charts" | topic selected, value plottable | (topic, whole payload) |

- Hovering the gutter icon with at least 2 history messages: floating preview (300 px card, 150 px plot of the field), left of the icon, bottom edges aligned; closes when the pointer leaves the icon. Under 2 messages: icon in faint, tooltip "Add to charts · not enough data for a preview".
- Duplicate: notification "Already in charts", nothing else.
- Otherwise: appended, notification "Added to charts", panel opened if closed (§4).

## 4. Panel

- **Desktop and tablet (≥ 600 px):** bottom of the tree column, under the tree, resizable horizontal splitter ([interface §7](01-interface.md)). Background pane, line top border.
  - Opens at 250 px when the list goes from empty to non-empty; closes when it becomes empty.
  - Dragged under 30 px: closed. Height and open state saved ([data §2](07-data.md)).
  - Palette: "Toggle charts panel".
- **Phone (< 600 px):** "Charts" bottom tab ("chart" icon), full-screen panel.
- Follows the session: profile change → that profile's list; disconnect → panel emptied and closed.
- **Layout:** padding 12, flowing cards, gap 8, wrapping. Card width "Full" 100 %, "Half" 50 %, "Third" 33 % of usable width (minus gaps), minimum 280 px; "Auto" = Full for 1 chart, Half for 2–4, Third above.
- Card enter / exit: fade with the token enter and exit durations; off when animations are disabled.
- **Empty list:** centred "No charts" 15 / 600 ink, then muted 13 "Click the chart icon next to a numeric value to add it here."

## 5. Chart card

- Radius 10, line border, background pane, padding 12, no shadow.
- **Header** (one row):
  - title, two lines with ellipsis: with a field, field mono 12 ink then topic mono 11 muted; without, topic mono 12 ink alone;
  - last value right of the title, 13 / 600 tabular, series colour;
  - 28 px icon buttons, outlined 16 muted icons, hover background hover: "Pause chart" / "Resume chart" (pause / play), "Chart settings" (settings), "Remove chart" (close).
- **Plot:** 150 px high, full card width (§7).
- Deleting: immediate, no confirmation; notification "Chart removed" with "Undo" for 5 s.
- Topic not in the tree: "No data"; the card attaches as soon as the topic appears.

## 6. Data, pause, window

- **Buffer:** 500 messages per chart, FIFO. Seeded from the topic history ([details](04-details.md)), then fed by each message. Nothing saved: after relaunch or reconnect, the plot restarts from the in-memory history.
- **Rendering:** at most one refresh per 300 ms per card; the last message of a burst is always drawn.
- **Pause:** the plot freezes on a buffer copy; the buffer keeps filling. Resume returns to the live buffer. Play icon and "Paused" (muted 11) in the header while paused. Not saved.
- **Time window:** only points received since T − duration are drawn (T = current time). X runs from T − duration to T and slides with the clock (refreshed every second, even without messages). No window: first to last point.
- **Durations:** summed `number unit` sequences (`1h30m`); units `ms`, `s`, `m`, `h`, `d`, `w`; a bare number = seconds. Zero or unparsable → error border and "Invalid duration", nothing applied.
- The window never holds more than the buffer: "Limited to the last 500 messages" in the settings.

## 7. Plot

### 7.1 Axes

- Margins: top 8, right 8, bottom 22, left 44.
- **X:** local time, about 4 ticks, round steps (1 s, 5 s, 15 s, 30 s, 1 min, 5 min…). Labels `HH:mm:ss` 24 h; `HH:mm:ss.SSS` if the span is under 5 s; short date added to the first label if the span exceeds 24 h.
- **Y:** linear, about 5 ticks, steps 1 / 2 / 5 × 10ⁿ. Labels at most 3 significant digits: `950`, `1.2k`, `3.5M`, `2G`, `1T`; small numbers rounded to step precision (`0.3`, not `0.30000000000000004`).
- Automatic Y domain: `[min, max]` padded 5 % each side, then rounded to ticks; constant c → `[c − 1, c + 1]` if c = 0, else `[c − |c|·0.1, c + |c|·0.1]`; only 0 / 1 values → `[0, 1]`.
- Manual bounds: each overrides its computed bound. `from ≥ to` → error border on both fields, "From must be lower than To", bounds not applied.
- Labels 11 faint, tabular, Y right-aligned. No axis titles, no legend.
- **Grid:** horizontal 1 px line rules on each Y tick, no vertical rules. Axis strokes 1 px line.

### 7.2 Curve

- 1.5 px stroke, round caps, series colour; area fill at 8 % of the same colour.
- "Smooth" = monotone curve through every point; "Linear" = segments; "Step" = steps, value held until the next point.
- Point dots radius 2.5 px, drawn only if mean point spacing exceeds 6 px. Single point: centred dot.
- No curve animation.

### 7.3 Hover and tooltip

- The pointer picks the nearest point **in X**: 1 px line vertical marker and 4 px radius dot in the series colour with a 1.5 px pane ring.
- Tooltip beside the point (right, left near the edge): radius 6, background pane, line border, padding 6 / 8, 12 px. Three rows, label muted, value ink tabular:
  - "Time": time with milliseconds, then short date, per the time format setting ([data §3](07-data.md));
  - "Value": number in locale format, at most 3 decimals, thin-space thousands;
  - "Raw": received value, mono.
- Pointer outside the plot: marker and tooltip hidden.
- Keyboard: plot focused (accent ring), ← / → step between points with the same tooltip.

### 7.4 Series colours

Token roles, light and dark variants automatic: activity (default), valueNumber, valueString, valueBool, ok, warn, error, muted. No free colours.

### 7.5 States

| State | Rendering |
|---|---|
| No point | unlabelled axes, grid, centred "No data" 13 muted |
| One point | centred dot, constant-value Y domain |
| Paused | frozen plot, "Paused" |
| Topic pending | "No data", attaches when the topic appears |

## 8. Chart settings

"Chart settings" opens a menu anchored under the button: radius 12, line border, soft shadow, width 300, padding 12. One surface in sections, titles 11 / 600 muted; each change applies and saves at once; Esc or outside click closes.

| Section | Control |
|---|---|
| "Time window" | chips "All", "10s", "30s", "1m", "5m", "15m", "1h", "6h", "1d" (active: accentSoft, accent text); "Custom" field (`2h30m`); "Limited to the last 500 messages" in faint 11 |
| "Y axis" | "From" and "To" fields side by side, "Auto" placeholder; empty = automatic |
| "Curve" | segmented "Smooth · Linear · Step" |
| "Width" | segmented "Auto · Full · Half · Third" |
| "Color" | 8 round 18 px swatches (§7.4), active one with a 2 px accent ring, colour name in tooltip |
| Actions | "Clear data" (empties the buffer), "Move up", "Move down" (disabled at the ends), separator, "Remove chart" in error |

Keyboard: Tab through controls, Enter commits a field, arrows in segmented controls.

## 9. Accessibility

- Colour never carries information alone: the title names the series, the last value is written.
- Each icon button has a tooltip and an accessibility label; the card announces "Chart of <field> on <topic>, last value <value>".
- All animations off when the user disables them.
