# 03 — Topic tree

## 1. Role

- Main session view: every received topic, split by segment, with its last value. Left pane, under the filter bar (§8); details on the right ([interface §7](01-interface.md)).
- Not shown outside a session: the connection home takes its place ([connections](02-connections.md)).
- One selection app-wide; it feeds the details ([details](04-details.md)) and the composer ([publish](05-publish.md)).

---

## 2. Construction

### 2.1 Topics to nodes

- Topics are split on `/`, one child node per segment. Empty segments are valid: `a//b` → `a`, `""`, `b`; `/a` → `""`, `a`.
- **Root:** no segment, path `""`, labelled with the broker host (e.g. `broker.example.com`); present for the whole session, never deleted.
- **Path:** segments from the root to the node, joined by `/`.
- `$SYS` and other `$` topics are ordinary branches (same construction, order, counters).
- A node holds at most one **current message** — the last one on that exact topic (payload, QoS, retain) — and can have both a value and children. **Has a value** = current payload non-empty.

### 2.2 Merging a message

| Case | Effect |
|---|---|
| Non-empty | Creates missing nodes, overwrites the current message, updates counters and last-activity time of the node **and all ancestors**. |
| Empty, node without children | Node deleted; deletion climbs while the parent has neither value nor children (root stays). Its counts leave the ancestors. |
| Empty, node with children | Node stays without value; it does not count as a topic. |
| Empty, unknown topic (any depth) | Nothing created. |
| Coalesced under heavy traffic ([interface §5](01-interface.md), "Coalescing") | The kept message counts for every arrival it stands for. |

- Selection on a deleted node is cleared.
- Messages arrive in batches; one repaint per batch, never per message.
- **Pause** (phase 2): merging stops and messages queue; resume merges them as one batch. Selection, expanding, navigation and copy keep working. Button: [interface §4](01-interface.md).

### 2.3 Lifecycle

| Event | Tree |
|---|---|
| Connection established | Empty tree, root only. |
| No message yet | Root plus "Waiting for messages…" centred, muted 13, while the root has no children. |
| Connection lost, reconnecting | Kept as is; retained messages resent by the broker merge normally. |
| Session end (disconnect, failure) | Destroyed; selection and filter cleared; connection home shown. |

### 2.4 Child order

Default: first appearance of the segment, stable (deletion never reorders siblings). "Topic order" setting (phase 2, "Topic tree" preferences, saved):

| Value | Rule |
|---|---|
| "Default" | First appearance. |
| "A–Z" | Segment name, system locale, no numeric sort (`10` before `9`). |
| "Messages" | Subtree messages, descending; ties by appearance. |
| "Topics" | Subtree topics, descending; ties by appearance. |

Applies at every level, to display and keyboard navigation.

### 2.5 Counters

- **Own messages:** received on this exact topic since the tree was created, empty payloads and resent retained messages included.
- **Subtree messages** ("messages"): own messages of the node and all descendants.
- **Subtree topics** ("topics"): subtree nodes, **node included**, that have a value.

### 2.6 Auto-expand

- "Open automatically down to" ("Topic tree" preferences, saved): "Level 0 (root)" (default), "Level 1", "Level 2".
- A node is open per the user's choice (click, keyboard) if any, else when depth ≤ level (root = 0, open by default).
- Changing the level clears all user choices. Choices live with the tree: kept on reconnection, lost at session end, never saved.
- Children of a collapsed node are neither shown nor keyboard-reachable.

---

## 3. Row

Height per density (§7). Virtualised list: only visible rows are built. Left to right:

| # | Element | Rule |
|---|---|---|
| 1 | Indent guides | 1 px line stroke per ancestor level, centred in each 16 px column. |
| 2 | Chevron | Fixed 18 px column; right chevron 16 muted, rotated 90° when open (animation: [interface §2.2](01-interface.md)). Leaf: empty column, names stay aligned. |
| 3 | Name | UI font 13, ink; 600 with children, else 500; ellipsis. Root: broker host. |
| 4 | Counters | **Collapsed** node with children only: "53 · 146" (topics · messages), faint 11, tabular, thin-space thousands separator. Tooltip "53 topics, 146 messages" (singular for 1). |
| 5 | Flexible space | — |
| 6 | Format badge | Decoded payload (§9): short name ("gz", "b64"…), 10 px, line border, radius 4, muted; warn on decode failure. Tooltip: full format name or the error. |
| 7 | Value | Preview (§9.4), mono 12, right-aligned, one line, ellipsis; badge + value ≤ 52 % of row width. |
| 8 | "R" mark | Retained current message: "R" 10 px faint, line border, radius 3; tooltip "Retained". |
| 9 | Activity dot | Fixed 14 px slot, far right; 6 px activity dot. |

**Value colour** (decoded payload): number (numeric JSON scalar or numeric text) valueNumber; `true` / `false` (JSON or text) valueBool; string (JSON string or other text) valueString; JSON object, array, `null` muted; binary warn.

**Activity dot:** opacity 1 when a message reaches the node or its subtree, linear fade to 0 over 3 s; collapsed ancestors light up too. Nothing else in the row moves. Hidden when animations are off ([interface §11](01-interface.md)).

---

## 4. States

| State | Rendering |
|---|---|
| Rest | Transparent. |
| Hover | hover background; copy button before the value (copy icon 14, muted, tooltip "Copy topic"), copies the path; exists on hover only. |
| Selected | Whole row: accentSoft, radius 6, horizontal margin 6, 2 px accent bar on the left; name in accent. Wins over hover. |
| Keyboard focus | The focused tree shows the selected row; no other outline. |
| Filter active | Matched part of the name (§8.2) in 600 accent. |

**Pointer and touch:** click selects and toggles a node with children (leaf: select only); right-click or long press selects, then opens the context menu (§5); hover never selects. Every selection scrolls just enough to reveal the row. The root is selectable.

---

## 5. Context menu

Radius 12, soft shadow ([interface §9](01-interface.md)). In order:

| Entry | Effect | Enabled |
|---|---|---|
| "Copy topic" | Copies the path. | Always. |
| "Copy value" | Copies the decoded value as received ([details §9](04-details.md)). | With a value. |
| separator | — | — |
| "Delete retained" | Empty payload, retain, QoS 0 on this topic, after confirmation ([details §2.4](04-details.md)). | With a value and an open session. |
| "Delete subtree" (phase 2) | Same on the topic and each descendant with a value and a non-empty path, each once, one publish per 20 ms, after confirmation ([details §2.4](04-details.md)). | With an open session. |

- Deletions do not touch the local tree: rows go when the broker echoes the empty payloads (§2.2), if subscriptions cover them.
- After a confirmed deletion, selection moves to the next visible row.

---

## 6. Keyboard

Tree focused; global shortcuts in [interface §10](01-interface.md).

| Key | Effect |
|---|---|
| ↓ / ↑ | Next / previous visible row; with no selection, the root. |
| → | Collapsed node with children: expand; else next row. |
| ← | Expanded node with children: collapse; else parent. |
| Space | Expand or collapse the **whole** subtree. |
| ⌘C / Ctrl+C | Copy value. |
| ⇧⌘C / Ctrl+Shift+C | Copy path. |
| ⌘F / Ctrl+F | Focus the filter. |
| Delete, ⌫ (phase 2) | "Delete subtree", with confirmation. |

Every press counts, auto-repeat included. Keyboard expand/collapse is a user choice (§2.6).

---

## 7. Density

"Row density" ("Topic tree" preferences, saved): "Compact" 22 px / 13; "Default" 26 px / 13; "Touch" 44 px / 15 (row height / font size).

- Default value: "Default" on desktop, "Touch" on mobile. Density follows the input device, not the platform (an iPad with trackpad can use "Default").
- Indent (16 px) and chevron column (18 px) are constant.
- Phone: level-by-level navigation, 52 px rows ([interface §12](01-interface.md)).

---

## 8. Filter

### 8.1 Bar

- 38 px above the tree, sunken, line bottom border; hidden while no tree exists.
- Search icon, "Filter topics" field; when active, "4 of 3 214" (matches / tree nodes, root excluded) in muted 12 tabular, then a clear button.

### 8.2 Matching

- A node matches when its **full path** contains the trimmed text, case-insensitive.
- Shown: matches and their ancestors; a collapsed match keeps its children hidden.
- Ancestors of matches are **force-expanded** without touching user choices; clearing restores the tree as it was.
- Selection is kept, even if hidden. Incoming messages are filtered live.
- Input debounced ~120 ms. Only an active filter walks the whole tree.
- Not saved; cleared at session end.

### 8.3 Keyboard

⌘F / Ctrl+F focuses the field; Esc clears it, then returns focus to the tree; ↓ moves to the first tree row. The command palette also offers "Filter topics: <text>" and topic search ([interface §6](01-interface.md)).

---

## 9. Displayed decoding

### 9.1 Formats

| Format | Badge | Full name |
|---|---|---|
| gzip | "gz" | "gzip" |
| bzip2 | "bz2" | "bzip2" |
| zlib | "zz" | "zlib" |
| deflate (headerless) | "defl" | "raw deflate" |
| xz | "xz" | "xz" |
| base64 (standard or URL-safe, whitespace ignored) | "b64" | "base64" |
| hex (optional `0x`, whitespace ignored; odd digit count or non-hex character fails) | "hex" | "hex" |

Decoded size is capped at 16 MiB (decompression-bomb guard); beyond, failure.

### 9.2 Format selection

Once per message, in order:

1. Empty payload: nothing to decode.
2. **Rules:** the first rule whose regular expression matches within the topic's **last segment** gives the format.
3. **Signature**, if no rule matched and the option is on: `1F 8B` gzip; `BZh` + digit 1–9 bzip2; `FD 37 7A 58 5A 00` xz.
4. Else raw payload, no badge.

- **Failure:** payload shown as received, warn badge with the error as tooltip; details show the banner ([details §3.3](04-details.md)).
- Changing rules or the option re-decodes every node on its next display.
- Sparkplug B (later phase): detected by topic path ([details §4.2](04-details.md)).

### 9.3 Rules (preferences)

"Payload decoding" section, saved:

- Help: "Each rule is a regular expression tested on the last segment of the topic; the first match decodes the payload with its format."
- Checkbox "Detect gzip, bzip2 and xz by their signature when no rule matches", on by default.
- One row per rule, in priority order: mono expression (hint `\.gz$`), "→", format menu (full names), delete button "Remove rule". Empty expression: "Empty: never matches"; invalid: "Invalid regular expression"; both are ignored.
- "Add rule", "Reset to defaults".
- Defaults: `\.(gz|gzip)$` gzip; `\.(bz|bz2|bzip|bzip2)$` bzip2; `\.(zz|zlib)$` zlib; `\.xz$` xz; `\.b64$` base64.

### 9.4 Classification and preview

| Class | Condition | Row preview |
|---|---|---|
| Empty | No bytes | None (no value). |
| Binary | Invalid UTF-8, or a control character other than tab, LF, CR | First 48 bytes, lowercase hex, space-separated, "…" if longer. |
| JSON | Text ≤ 512 KiB, first non-space character in `{ [ " - 0–9 t f n`, valid JSON | Pretty-printed then folded to one line: `{ "a": 1, "b": [ 1, 2 ] }`; a JSON string keeps its quotes. |
| Text | Other text | As is, one line. |

- Only the first 20 000 characters are read; each line break with its surrounding indentation becomes one space.
- Previews over 400 characters are cut and end with "…"; the row then ellipsises to its width.
- Colour follows class and type (§3).
