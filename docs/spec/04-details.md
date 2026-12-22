# 04 — Details pane (phase 3)

Shows the topic selected in the tree: path, last message, history, counters. Colours, radii, type scale: [interface §2](01-interface.md). Pane width and position: [interface §7](01-interface.md).

---

## 1. Layout

- The side pane is one column, **no tabs**: details on top (all remaining height, vertical scroll only), the docked composer at the bottom ([publish](05-publish.md)), a draggable horizontal splitter between them (1 px line handle, 6 px hit zone, vertical resize cursor).
- The value stays visible while typing a message: a reply shows in the card as soon as it arrives.
- Detail order: header (§2), value card (§3), history (§5), counters line (§6). Padding 16 px, 12 px between blocks. Background pane, minimum content width 250 px.
- **No selection:** centred "Select a topic to view details", 13 muted.
- **Root (broker) selected:** no breadcrumb; valueless-node view (§7) over its direct children.
- **Topic tracking:** the pane follows the topic by path. A topic that does not exist yet appears as soon as a message creates it; a topic that leaves the tree returns the pane to "Select a topic to view details".
- **Refresh:** on each message for the topic, at most one redraw per 300 ms; the value is not animated.

---

## 2. Header

### 2.1 Breadcrumb

- Full path, mono 13, wraps if needed; one segment per level, "/" separator in faint, not selectable.
- Segments ink, weight 400, clickable (click selects that node in the tree; hover underlines, hand cursor). Last segment weight 600, not clickable.
- An empty segment (`a//b`, `/a`) shows as "∅" in faint, so the read path matches the copied path.

### 2.2 Actions (right side, never shrink)

| Control | Icon | Effect |
|---|---|---|
| "Copy path" | copy (outlined, 16) | Copies the path (§9) |
| "⋯" menu | three dots (outlined, 16) | Opens the menu below (radius 12, soft shadow) |

| Menu entry | Enabled when | Effect |
|---|---|---|
| "Copy value" | topic has a value | Copies the value (§9) |
| "Delete retained" | current message retained, session open | Confirmation (§2.4) |
| "Delete subtree" (phase 2) | subtree holds at least one message, session open | Confirmation (§2.4) |

### 2.3 Metadata line

One line under the breadcrumb, 12 muted, tabular figures, items joined by "·", may wrap:

| Item | Rule |
|---|---|
| "Retained" chip | warn pill (dot **and** word); only if the current message is retained |
| "QoS 1" | QoS of the current message, always shown |
| Size | payload bytes: "4 B", "1.2 kB", "3.4 MB" (base 1000, one decimal from 1 kB) |
| "updated 8 s ago" | time since local receipt, ticks every second without redrawing the rest; tooltip = exact date and time with milliseconds in the locale format (`26/01/2026 19:53:48.768`) |
| "every ~30 s" | observed period = median interval of the history (§5); from 3 messages |

- Times are always **local receipt** times, never broker timestamps.
- Relative units: "s", "min", "h", "d"; "just now" under 1 s.

### 2.4 Deletions

- No publish without an open session: the entries are disabled.
- **"Delete retained"** — dialog (radius 10):
  - title "Delete retained message";
  - text "Publish an empty retained message to "<path>"? The broker will stop sending its current value to new subscribers.";
  - buttons "Cancel" (default focus) and "Delete" (error);
  - on confirm: publish an empty payload, retain, QoS 0, to the topic; selection moves to the next visible topic.
- **"Delete subtree"** (phase 2) — dialog:
  - title "Confirm delete";
  - text "Do you want to clear "<path>"<suffix>?\n\nThis function will send an empty payload (QoS 0, retain) to this and every subtopic, clearing retained topics in the process. Only use this function if you know what you are doing."; `<suffix>` is " and 1 child topic" / " and N child topics" (N = message-bearing topics in the subtree, excluding the topic itself), nothing if N = 0;
  - buttons "Cancel" and "Delete" (error);
  - on confirm: selection moves to the next visible topic, then an empty payload, retain, QoS 0, goes to the topic and each message-bearing descendant with a non-empty path, one publish every 20 ms.

---

## 3. Value card

- Radius 10, 1 px line border, background pane, no shadow.
- Shown if the topic has a value (last message with a non-empty payload); otherwise the valueless-node view (§7).

### 3.1 Card header

Left to right, 32 px high, line bottom border:

1. Format segmented control "Auto · JSON · Raw · Hex", plus "Sparkplug" (later phase); see §4.
2. Spacer.
3. "Value / Diff" toggle: Value shows the displayed message, Diff compares it with the previous one (§5.3).
4. Copy button (copy icon 16, tooltip "Copy value"); check mark for 1,500 ms after success.

- The format applies per topic for the session; it resets to "Auto" on reconnect.
- Value / Diff is global and saved in settings; default "Value".

### 3.2 Body by content

| Content (decoded) | Rendering |
|---|---|
| **Number** (numeric JSON scalar, or text that parses as a number) | Large figure 28 / 600 tabular, valueNumber. Below: delta "+0.3 since 14:00" in muted, sign and number ok if positive, error if negative, muted if zero (base = oldest numeric message in the history, at its time). Below: 100 % × 48 px sparkline of the numeric history, 1.5 px activity stroke, no axes or legend. Delta and sparkline need 2 values. |
| **Boolean** (`true` / `false`) | Word, 28 / 600, valueBool. |
| **JSON** (object or array) | Mono 12, 2-space indent, coloured by type: numbers valueNumber, strings valueString, booleans valueBool, keys ink, punctuation and `null` muted. |
| **Text** | Mono 12, line breaks kept, long lines wrap at card width. |
| **Binary** | Hex view (§4.3). |

- A scalar JSON string (`"abc"`) renders as text in valueString.
- Visible body height capped at 20 lines, then internal scroll. Data is never truncated: everything is decoded, coloured and reachable.
- Body text is selectable; ⌘A (Ctrl+A) in the focused body selects the value only.
- History message shown (§5.2): accentSoft banner atop the body, "Showing message from 14:01:39", link "Back to latest".

### 3.3 Decoding failure

- Warn banner atop the body: warning icon, then the error, 12 ink. The raw value follows (UTF-8 text, or hex view if the payload is not text).
- Messages: forced JSON on non-JSON "Not valid JSON: <reason>"; Sparkplug "Failed to decode Sparkplug B payload".

---

## 4. Formats and decoding

### 4.1 Formats

| Format | Effect |
|---|---|
| "Auto" | Automatic choice (§4.2). |
| "JSON" | Forced JSON parse, 2-space indent; failure → banner (§3.3). |
| "Raw" | Payload decoded as UTF-8 as received, no reindent or colouring; invalid bytes → U+FFFD. |
| "Hex" | Hex view (§4.3) for any payload. |
| "Sparkplug" (later phase) | Sparkplug B protobuf decode (`spBv1.0`), then coloured JSON. |

### 4.2 Automatic choice

In order, once per message:

1. **Sparkplug B** (later phase) if the topic path matches `^spBv1\.0\/[^/]+\/[ND](DATA|CMD|DEATH|BIRTH)\/[^/]+(\/[^/]+)?$`; detected once per topic; label "Decoded Sparkplug B" above the body, 11 faint.
2. **JSON** if the payload is valid UTF-8 and valid JSON (scalars `23.5`, `true`, `null` count).
3. **Text** if valid UTF-8 with no control character other than tab, CR, LF.
4. **Binary** otherwise: hex view.

Same rule as the tree value preview ([tree](03-tree.md)).

### 4.3 Hex view

- Mono 12, tabular, 16 bytes per line.
- Columns: 8-digit hex offset (faint); 16 uppercase bytes, space-separated, as 8 + double space + 8; ASCII column (0x20–0x7E as is, "." otherwise, muted).
- Example: `00000000  7B 22 73 74 61 74 65 22  3A 22 6F 6E 22 7D        {"state":"on"}`.
- Copy in Hex mode copies the view text as shown.

### 4.4 Typed decoders (later phase)

`int8`, `int16`, `int32`, `int64`, `uint8`, `uint16`, `uint32`, `uint64`, `float`, `double`, little-endian; a single value or a list. Payload size not a multiple of the type size: banner "Data type does not align with message".

---

## 5. History and diff

### 5.1 Per-topic buffer

- Each topic keeps its **last N messages** in an in-memory ring buffer, N = 120; the 121st evicts the oldest.
- Entry: payload bytes, local receipt time, QoS, retain, message id (QoS > 0).
- Feeds the sparkline and delta (§3.2), observed period (§2.3), diff (§5.3), list (§5.2) and export (§8).
- Lives for the session, never written to disk; cleared when the tree is reset.

### 5.2 "History" section

- Collapsible header "History · 120" (buffer entry count, tabular), faint chevron, 12 / 500 muted. Collapsed by default; state kept across topics for the session.
- Right of the header: "Diff" and "Export" actions (12 text buttons, accent).
- Expanded list: max height 240 px, internal scroll; newest first, current message included.
- **Row** (22 px): time `14:02:09.768` mono 12 tabular faint; one-line compact value (unindented JSON), type colouring as §3.2, trailing "…" on overflow; tooltip = exact date, QoS, retain, message id if any.
- **Click** shows that message in the card (banner §3.2). Clicking the displayed row, or "Back to latest", returns to the current message. ⌘-click (Ctrl+click) adds a second row to the selection to compare two messages.
- Selection resets on topic change.
- Keyboard in the focused list: ↑ / ↓ move, Enter shows, Esc returns to the current message.

### 5.3 Diff

- **Base:** the displayed message (current or clicked row) against the one before it in the history; with two rows selected, older against newer. The history "Diff" action puts the card in Diff mode on this base.
- **Rendering:** unified line diff, mono 12, on the displayed form (indented JSON if both sides are JSON, text otherwise):
  - 16 px gutter: "+" added, "−" removed, blank otherwise;
  - added lines on ok at 12 %, removed lines on error at 12 %, removed text without type colouring;
  - type colouring only if both sides are JSON.
- **Footer,** 11 muted, right-aligned: "Comparing with previous message: +1 line, −1 line" ("selected" instead of "previous" with two rows selected; "line" singular, "lines" otherwise).
- First message, or identical values: "No changes", no gutter.

---

## 6. Counters

One footer line under the history, 11 faint, tabular, "·" separator, e.g. "120 messages · no subtopics · first seen 13:00".

| Item | Rule |
|---|---|
| "N messages" | Messages on this topic since the session opened, unbounded (independent of the buffer). Singular "1 message". |
| "N subtopics" | Message-bearing descendants, excluding the topic. "no subtopics" for 0, "1 subtopic". |
| "first seen 13:00" | Local time of the topic's first message this session; date added if not today. |

Thousands separator: thin space (`53 210`).

---

## 7. Valueless node

Intermediate node, or last message with an empty payload:

1. Breadcrumb and actions (§2); no metadata line.
2. Counters line (§6); "N messages" counts the whole subtree.
3. "This topic has no value of its own", 13 muted.
4. Direct children, tree order: name mono 13, short type-coloured value preview, or "N subtopics" in faint for a valueless child. Click selects the child.

---

## 8. Export

History "Export" action, menu:

| Entry | Written content |
|---|---|
| "Save payload…" | Raw, undecoded bytes of the displayed message. Suggested name `mqtt-message-<timestamp>.bin`, ISO 8601 UTC with `:` and `.` as `-` (`mqtt-message-2026-01-26T19-53-48-768Z.bin`). |
| "Export history as JSON…" | JSON array, one object per buffer entry, oldest first: `topic`, `receivedAt` (ISO 8601 UTC, ms), `qos`, `retained`, `messageId` (omitted at QoS 0), `payload` (text if valid UTF-8, else base64), `encoding` (`utf8` or `base64`). Name `<last segment>-history.json`. |
| "Export history as CSV…" | Same columns, header `received_at,qos,retained,message_id,encoding,payload`, fields quoted with doubled quotes when needed, CRLF line ends. Name `<last segment>-history.csv`. |

- Desktop: native save dialog. Mobile: system share sheet.
- Success: notification "Saved to <path>". Cancel: nothing. Write error: error notification "Could not save file: <reason>".

---

## 9. Copy

| Command | Shortcut | Copied content |
|---|---|---|
| "Copy path" (header, palette, tree) | ⇧⌘C / Ctrl+Shift+C | Full path, segments joined by "/", empty segments included. Nothing for the root. |
| "Copy value" (card, "⋯" menu, palette, tree) | ⌘C / Ctrl+C | Decoded value **as received**, no reindent (compact JSON as sent; compact JSON for Sparkplug); in Hex mode, the hex view text. |
| History row (right-click → "Copy value") | — | That entry's value, same rule; selection unchanged. |

- ⌘C copies the value only if no text is selected in the pane; otherwise it copies the selection.
- Feedback: icon turns into a check for 1,500 ms and "Copied to clipboard" is notified; on failure "Failed to copy to clipboard" in error.
- "Copy value" is disabled for a valueless node.
