# 05 — Publish (phase 4)

The composer publishes on the open connection without hiding the watched topic: the value stays live above it, so the reply is seen arriving. Tokens and components: [interface §2](01-interface.md). Side pane: [interface §7](01-interface.md) and [details](04-details.md).

Protocol: MQTT 3.1.1. No MQTT 5 properties, periodic publishing, saved templates or multi-topic publishing.

---

## 1. Position and collapse

- **Place:** bottom of the side pane, under the details, behind a resizable horizontal splitter. Background sunken, line top border, padding 12 px.
- **Open:** top to bottom: topic row (§2), recent chips (§6), payload editor (§3), controls row (§4, §5).
- **Collapsed:** one 32 px row, "Publish to <topic> ▸", 12 muted, topic in mono. Clicking it, or ⌘↩ with focus in the tree, expands the composer and focuses the payload.
- **Toggle:** chevron at the right of the topic row (tooltip "Collapse composer"); palette command "Toggle composer".
- **Height:** open minimum 160 px, maximum 70 % of the side pane; the details keep at least 120 px.
- **Saved:** height and collapsed state, in the layout state ([data](07-data.md)). Default: open, 220 px.
- **No session:** not shown (the connection home fills the window).

## 2. Topic

- **Field:** mono 13, single line, full width; placeholder = selected topic, or "example/topic" with no selection. "✕" button ("Clear topic") while non-empty; it clears the field and keeps focus.
- **Prefill:** selecting a tree node sets the field to the node's full path if and only if:
  1. the field is empty, **or**
  2. the field holds exactly the path of the node selected just before.

  Otherwise the user's text is kept. The placeholder always follows the selection.
- **`…/set` suggestion:** if the field topic ends in `/state`, `/status` or `/get`, a clickable "…/set" chip shows at the field's right (tooltip: the full proposed topic). Click changes the last segment to `set`. One suggestion level, never applied without a click.
- **Validation** (inline under the field, 12 error; Send disabled while failing):

| Case | Message |
|---|---|
| Empty field and no selected topic | "Enter a topic" |
| Contains `+` or `#` | "Wildcards are not allowed when publishing" |
| Contains U+0000 | "Topic contains an invalid character" |
| Over 65,535 UTF-8 bytes | "Topic is too long" |

  - Empty field with a selected topic is valid: it sends to the selected topic (placeholder).
  - Spaces, leading or trailing `/`, empty levels are valid MQTT: accepted as is, not normalised. A topic starting with `$` shows the warn notice "Topics starting with $ are usually reserved by the broker", non-blocking.
- No autocompletion of existing topics.

## 3. Payload and formats

- **Editor:** mono 12, JSON type colouring (value* colours, [interface §2.1](01-interface.md)), active line highlighted (hover), no line numbers, no soft wrap (horizontal scroll). Minimum 4 lines; grows to the composer's available height, then scrolls. Empty at start.
- **Format:** "JSON · Text" segmented control in the controls row; default "JSON".
  - App-side only: never sent to the broker or added as metadata; switching does not convert content.
  - **JSON:** parsed on each keystroke (300 ms debounce). Invalid: error border on the editor and inline "Invalid JSON: <message> (line L, column C)", 12 error, under the editor; Send disabled. An empty payload is valid.
  - **Text:** no check, sent as is.
- **Format JSON:** in JSON mode, icon button left of the segmented control; reindents to 2 spaces; no effect on an empty or invalid payload.
- **File:** "Open file" icon button: native dialog, one file, read as UTF-8 into the payload (format set to "Text" if not valid JSON). Inline error "Could not read file".
- **Encoding:** editor text as UTF-8; empty editor → zero-length message. Binary and hex payloads: later feature.

## 4. Options

| Control | Form | Values | Default | Tooltip |
|---|---|---|---|---|
| QoS | segmented "0 · 1 · 2" | 0, 1, 2 | 0 | "At most once" / "At least once" / "Exactly once" |
| Retain | "Retain" checkbox | on / off | off | "The broker keeps the last retained message and sends it to new subscribers" |

- QoS and Retain are global (not per topic), kept across sends and reconnects for the session, never saved to disk.
- Retain on: accent box, ink label; the collapsed row shows the "Retained" chip (warn) as a reminder.
- **Clearing a retained message:** empty payload + Retain = zero-length retained message, which the broker treats as a deletion. Send then reads "Clear retained", with the muted hint "Empty retained message clears the stored value" under the editor. The details header "Delete retained" action sends the same message after confirmation ([details](04-details.md)).

## 5. Send and feedback

- **Button:** "Send", primary (accent, onAccent), right end of the controls row, followed by the "⌘↩" hint ("Ctrl+Enter" outside macOS) in faint.
- **Disabled** (tooltip = reason): not connected ("Not connected"), connecting or reconnecting ("Reconnecting…"), invalid topic (§2), invalid JSON (§3).
- **Sent message:** field topic, or selected topic if the field is empty; payload; QoS; Retain.
- **Inline feedback,** between options and Send, 12, tabular, local time HH:MM:SS:

| Case | Text | Colour |
|---|---|---|
| QoS 1 or 2, awaiting ack | "Sending…" | muted |
| QoS 1 or 2, acked | "✓ Acked 14:02:09" | ok |
| QoS 0, handed to the network | "Sent 14:02:09" | muted |
| Failure (broker refusal, disconnect during send, client error) | error message, one line truncated, full text in tooltip | error |

  - Stays until the next send; cleared on disconnect.
  - Every send and failure is also logged in the activity log ([interface §8](01-interface.md)).
- **After sending:** the form is kept (topic, payload, format, QoS, Retain unchanged). If the subscription covers the topic, the echoed message shows in the tree and the details above the composer.

## 6. Recents

- Chip row under the topic field (pill, mono 11, value shortened to 24 characters, full payload in tooltip): the **last 5 payloads** sent to the field topic, newest on the left.
- Added on each successful or attempted send; a payload equal to a recent one moves to the front, no duplicates. Empty payload: "(empty)" chip.
- Click fills the payload and sets the format (JSON if valid JSON, else Text). It sends nothing and leaves QoS and Retain unchanged.
- Recents follow the field topic; the row is hidden when there are none.
- Session memory: kept across reconnects, lost on app quit, never written to disk. No single or bulk delete.

## 7. Keyboard

| Key | Context | Effect |
|---|---|---|
| ⌘↩ / Ctrl+Enter | any composer field or control | Sends (if Send is enabled); not propagated to the rest of the app |
| ⌘↩ / Ctrl+Enter | tree focused, composer collapsed | Expands the composer, focuses the payload |
| Enter | topic field | Focuses the payload |
| Enter | editor | Line break |
| Tab / ⇧Tab | composer | Order: topic, suggestion, recents, payload, Format JSON, Open file, format, QoS, Retain, Send |
| Esc | composer | Returns focus to the tree |

Every control is keyboard-operable (arrows in segmented controls, Space on Retain). Full list: [interface §10](01-interface.md).

## 8. Mobile

- **Tablet (600–1023 px) and phone (< 600 px):** the composer is a bottom sheet over the topic page, which stays visible and live above ([interface §12](01-interface.md)).
- **Opening:** topic page "Publish" button (topic prefilled), "Publish" bottom tab (topic = last viewed topic), "Publish here" gesture on a tree row.
- **Content:** as desktop; controls on two rows (format and QoS, then Retain and Send); send feedback above Send.
- **Touch:** 44 px minimum targets, body 15, editor minimum 6 lines; the sheet resizes above the soft keyboard. Swiping down closes it without losing input.
