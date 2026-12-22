# 02 — Connections

Profiles, editor, connection home, "Edit connections…" sheet, MQTT session. Tokens: [interface §2](01-interface.md); connection pill: [interface §4](01-interface.md); status bar: [interface §5](01-interface.md); global shortcuts: [interface §10](01-interface.md).

---

## 1. Profile

| Field | Type | Default | Rule |
|---|---|---|---|
| Identifier | UUID v4 | generated | internal, never shown |
| Name | text | "new connection" | shown as "mqtt broker" when empty |
| Protocol, TLS | `mqtt`/`ws`, boolean | `mqtt`, off | set by the transport (§5.3) |
| Host | text | empty | required, trimmed |
| Port | integer | 1883 | 1–65535 |
| Path | text | `ws` for WebSocket | WebSocket only; no leading slash |
| Username, password | text | absent | empty = absent |
| Validate certificate | boolean | on | TLS only |
| Server certificate (CA), client certificate, client key | file name + content | absent | §5.4 |
| Client ID | text | absent | absent = `mqtt-exploder-` + 8 random hex characters, drawn at each connection |
| Subscriptions | list of (topic, QoS) | `#` QoS 0 | sent at each connection and reconnection |

- **Profile URL** (lists, tooltips): `<scheme>://<host>:<port>/<path>`; the scheme (`mqtt`, `mqtts`, `ws`, `wss`) encodes TLS. E.g. `mqtt://test.mosquitto.org:1883/`, `wss://broker.example.com:443/ws`.
- **Fixed options:** MQTT 3.1.1, keep-alive 60 s, clean session, connect timeout 15 s, no Last Will, no MQTT 5 properties.

---

## 2. Defaults and first launch

- **First launch** (no profiles file): one profile is created and saved — name and host `test.mosquitto.org`, TCP 1883, subscriptions `#` and `$SYS/#` (QoS 0), no Client ID.
- **Later launches:** the last used profile (last one a connection was requested for) is selected, else the first.
- **No auto-connect:** "Connect", Enter or double-click is required.
- **Unreadable profiles file:** set aside under a dated name, first-launch profile recreated, error message shown ([data](07-data.md)).

---

## 3. Validation

Live, on every keystroke; message under the field, error 12.

| Field | Check | Message |
|---|---|---|
| Host | non-empty once trimmed | "Host is required." |
| Port | integer 1–65535 | "Port must be between 1 and 65535." |
| Subscription topic | non-empty | "Topic is required." |
| Subscription topic | not in the list | "This topic is already subscribed." |
| Client ID | ≤ 23 characters (MQTT 3.1.1) | warn only: "Longer than 23 characters: some brokers may refuse it." |
| Pasted URL | known scheme, valid host, port 1–65535, no spaces | "Not a valid URL: use mqtt, mqtts, ws, wss, tcp or ssl." |
| Certificate, key | 64 bytes to 64 KiB | "File size must be between 64 bytes and 64 KiB." |
| Certificate | PEM or DER | "Not a valid certificate (PEM or DER expected)." |
| Client key | PEM or DER | "Not a valid private key (PEM or DER expected)." |

- A Host or Port error disables, for that profile, "Connect", double-click, Enter and the "Connect to <profile>" menu and palette entries. The Client ID warning blocks nothing.
- A rejected file is not kept; the rejection is also logged to the activity log.

---

## 4. Saving

- **Automatic**, 500 ms after the last keystroke, for every change (create, duplicate, delete, subscriptions, certificates). No "Save" button.
- The last used profile is saved with the profiles; connecting saves nothing else.
- Certificate content is stored, not its path.
- Password and client key storage: [data](07-data.md).
- **Not saved:** password visibility, open sections, Topic field draft, connection state.

---

## 5. Connection home

Fills the work area outside a session: idle, failed, or first attempt in progress (no connection established yet). Toolbar and status bar stay; the pill is hidden. Layout: profile column on the left, editor on the right, footer under the editor ([mockups](mockups.html)).

### 5.1 Profile column

- 34 % of the area, clamped to 220–320 px; sunken background, line right border. Title "Connections" 15 / 600.
- **Row:** 28 px round badge with the name's initials (accentSoft, accent text); name 13 / 500, ellipsis; `host:port` 11 muted, or "No host". Selected: accentSoft, radius 6. Keyboard focus in accent.
- Creation order; no sorting, no drag and drop.
- Click selects; double-click selects and connects.
- Right-click, long press or "⋯" (on hover and on the selected row): "Connect", "Duplicate", "Delete…" (error). "Duplicate" inserts "<name> copy", with a fresh identifier, below the source and selects it.
- Bottom: "New connection" (+ icon) creates a §1-default profile, selects it, focuses "Name".
- **No profiles:** "No connections yet" centred 15 / 600, plus "New connection".

### 5.2 Editor

One scrolling page, max width 560, padding 24. Fixed order:

| # | Label | Control | Hint | Rule |
|---|---|---|---|---|
| 1 | "Paste a URL to connect" | mono field | `mqtt://user@host:1883` | §5.3 |
| 2 | "Name" | field | "My MQTT Connection" | — |
| 3 | "Transport" | segmented TCP / TLS / WebSocket / WSS | — | §5.3 |
| 4 | "Host", "Port" | one line, port 110 px | "broker.example.com", "1883" | port: digits only |
| 5 | "Username", "Password" | one line | "Optional" | — |
| 6 | "Path" | field | "ws" | WebSocket, WSS only |
| 7 | "Validate certificate" | switch | — | TLS, WSS only |
| 8 | Sections | §5.4 | — | — |

- **Password** hidden by default; eye button, tooltip "Show password" / "Hide password"; back to hidden on every profile change.
- Selecting another profile scrolls to the top; sections keep their open state.

### 5.3 Pasted URL and transport

| Segment | Protocol | TLS | Standard port |
|---|---|---|---|
| TCP | mqtt | no | 1883 |
| TLS | mqtt | yes | 8883 |
| WebSocket | ws | no | 80 |
| WSS | ws | yes | 443 |

- Switching transport applies its standard port only if the port is one of the four standard ones; a custom port is kept. WebSocket and WSS set the path to `ws` only if it is empty.
- **URL field:** parsed on paste and on Enter (§8). Schemes `mqtt`, `tcp` → TCP; `mqtts`, `ssl` → TLS; `ws` → WebSocket; `wss` → WSS; none → `host[:port]` over TCP.
- Fills transport, host, port (standard port if absent), username, password, path (WebSocket); percent-encoding (`%40`…) decoded. Missing parts and the name are left untouched.
- Success clears the field; failure keeps the text and shows the §3 error.

### 5.4 Sections

Collapsible; title 13 / 600, muted summary on the right, chevron; all closed on first display.

**"Subscriptions"** — summary "# · QoS 0" (one), "3 topics" (several), "None".
- Add row: mono "Topic", QoS segmented "0 · 1 · 2" (tooltips "At most once", "At least once", "Exactly once"), "Add". The field clears after adding.
- List in insertion order: mono topic, QoS, trash button "Remove subscription" — deletes only that row, no confirmation.
- Empty: "No subscription: nothing will be received." (muted); connecting stays possible.

**"Certificates"** — summary "None" or the file names joined by " · ".
- Rows "Server certificate (CA)", "Client certificate", "Client key": label, "Select…", file name (or "—"), "Remove" (✕) when set.
- Native open dialog, filters "Certificates" (`.crt`, `.pem`, `.cer`, `.der`, `.key`) and "All files"; cancel is silent. The file is test-loaded at once (§3); only an accepted file is kept.
- Muted note: "Certificates are only used when Encryption (TLS) is on."

**"Advanced"** — summary: the Client ID, or "Automatic client ID".
- Mono "MQTT Client ID", hint "Random at each connection"; empty = absent.
- ↻ "Generate a new Client ID" writes a fixed `mqtt-exploder-` + 8 hex characters.

### 5.5 Footer

Pinned under the page, line top border, padding 24.
- **Error banner** (left) after a failed attempt: error dot, readable message (§7.4), collapsible "Technical details" (11 mono, selectable) with the raw detail.
- **Primary button** (right): "Connect" (accent, onAccent text), disabled on any §3 error; during an attempt, small progress indicator + "Cancel".

### 5.6 Deletion

- Row menu "Delete…" or ⌘⌫ / Ctrl+Backspace outside a text field.
- Dialog "Delete connection": "Delete the connection "<name>"? This cannot be undone." — "Cancel", "Delete" (error).
- The profile taking its place is selected, else the previous one; empty list shows "No connections yet".

---

## 6. Sheet during a session

- **Opens** from "Edit connections…" (pill menu, palette, Connection menu) or ⇧⌘O / Ctrl+Shift+O. Contains the full §5 home.
- **Shape:** centred, max 860 × 560, or 95 % × 85 % of a smaller window; radius 10, line border, pane, dimmed window.
- **Closes** via the close button (tooltip "Close (Esc)"), Esc, or when a connection succeeds.
- Edits to the connected profile are saved (§4) and apply at the next connection only.
- **Connecting to another profile** (sheet, pill menu, palette): dialog "Replace the connection", "Disconnect from "<session profile>" and connect to "<chosen profile>"?" — "Cancel", "Connect". Accepting closes the session (or cancels the attempt), then connects. One session at a time.
- **Tablet, phone:** bottom sheet; on phone the "Brokers" tab opens the home full screen ([interface §12](01-interface.md)).

---

## 7. MQTT session

### 7.1 States

Transitions: idle → connecting (connect); connecting → connected (CONNACK accepted), → failed (error, timeout), → idle (cancel); connected → reconnecting (link lost); reconnecting → connected (success); connected, reconnecting → idle (disconnect).

| State | Pill | Status bar | Work area |
|---|---|---|---|
| idle | hidden | "Not connected" | home |
| connecting (first attempt) | hidden | "Connecting…", warn dot | home, "Cancel" |
| connected | ok dot | "Connected" | tree, details |
| reconnecting | warn dot, "Reconnecting · try N" | "Connection lost, reconnecting (attempt N)…" | tree, details kept |
| failed | hidden | "Connection failed", error dot, message in error | home, error banner |

- Every state shows a dot and a word.
- Mobile in background: "Paused in background — reconnecting" (pill, status bar); reconnects on return to foreground.

### 7.2 Connecting

1. Profile validated (§3), host trimmed; it becomes the last used profile.
2. Link: **TCP** socket to `host:port`; **TLS** context from the profile's certificates, SNI on the host, "Validate certificate" off = any server certificate accepted; **WebSocket / WSS** `ws(s)://host:port/path`, subprotocol `mqtt`.
3. Credentials: profile Client ID, else random (§1); username and password if set.
4. No broker response within 15 s: `failed`, "Broker did not respond within 15 s".
5. CONNACK accepted: `connected`, last error cleared, each subscription sent with its QoS, the tree takes the home's (or sheet's) place.

### 7.3 Reconnection, cancellation, disconnection

- **Auto-reconnect** after losing an established connection: delays 1, 2, 4, 8, 16, then 30 s (cap), unlimited attempts, reset on success; subscriptions resent; tree and data stay.
- One "Connection lost, reconnecting…" notification per loss; attempt, delay and cause go to the status bar and activity log.
- **Cancel** ("Cancel", Esc in the home, pill menu, ⇧⌘D / Ctrl+Shift+D): attempt stops, `idle`.
- **Disconnect** (pill menu, palette, ⇧⌘D / Ctrl+Shift+D): clean close, reconnection stops, tree emptied, filter cleared, home shown with the session profile selected.
- The pill menu's "Disconnect" is the only disconnect button; it reads "Cancel" during an attempt or reconnection.
- **Window close:** clean disconnect (2 s max), then quit.

### 7.4 Displayed errors

Readable message in the footer banner (§5.5) and status bar; raw detail under "Technical details" and in the activity log.

| Cause | Message |
|---|---|
| Unknown host | "Host not found" |
| Port closed, refused | "Connection refused (is the broker running on this port?)" |
| CONNACK bad credentials | "Bad username or password" |
| CONNACK not authorized | "Not authorized" |
| CONNACK Client ID rejected | "Client identifier rejected by the broker" |
| CONNACK protocol version rejected | "Broker does not accept MQTT 3.1.1" |
| CONNACK server unavailable | "Broker unavailable" |
| TLS failure | "TLS handshake failed: <reason>" |
| Timeout | "Broker did not respond within 15 s" |
| Other | "Connection failed" |

- **Refused subscription:** the connection continues; warn chip "1 refused" in the status bar, tooltip listing the topics, log entry "Subscription refused: <topic>".
- An error while reconnecting is logged; the state stays `reconnecting`.

---

## 8. Keyboard

Home and sheet; Ctrl variants outside macOS.

| Key | Context | Effect |
|---|---|---|
| Enter | editor, outside URL and Topic fields | connect to the selected profile (if valid) |
| Enter | URL field | parse the URL, no connection (§5.3) |
| Enter | Topic field | "Add" |
| Esc | attempt in progress | cancel it |
| Esc | sheet, no attempt | close the sheet |
| ↑ / ↓ | profile column | previous / next profile, no wrap |
| Enter | profile column | connect to the selected profile |
| ⌘N / Ctrl+N | home, sheet | "New connection" |
| ⌘⌫ / Ctrl+Backspace | outside a text field | delete the profile (§5.6) |
| ⇧⌘O / Ctrl+Shift+O | session open | open the sheet |
| ⇧⌘D / Ctrl+Shift+D | session or attempt | disconnect or cancel |
| Esc / Enter | confirmation dialog | "Cancel" / confirm |
