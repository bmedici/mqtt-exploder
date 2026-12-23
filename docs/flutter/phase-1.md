# Phase 1 — Window, areas, connection profiles, MQTT connection

Spec: [interface](../spec/01-interface.md), [connections](../spec/02-connections.md), [study](00-study.md).

## 1. Scope

**In**
- `flutter_app/` project (macOS; Windows enabled, untested); main window, macOS menus, light and dark themes.
- Areas: toolbar, tree area and side panel (placeholders), status bar, debug panel; temporary monitor screen in the tree area.
- Connection home: profile list, one-page editor, "Subscriptions", "Certificates", "Advanced" sections; "Edit connections…" sheet during a session.
- Profile persistence (file; secrets included while unsigned).
- Broker connection (TCP, TLS, WebSocket, WebSocket TLS), subscriptions, disconnect, cancel, auto-reconnect, status chip.
- MQTT isolate, command / event protocol, message batches; status bar and activity log.

**Out** (later phases): tree, details, publish, preferences content, broker statistics, auto-update, signing, keychain. Charts and AI assistant are outside phases 1–7 ([study §1](00-study.md)).

## 2. Project structure

`flutter_app/`: `pubspec.yaml`; `macos/Runner/{DebugProfile,Release}.entitlements` (network + file); `test/` (unit and widget tests); `lib/`:

| Path (`lib/`) | Role |
|---|---|
| `main.dart` | window (hidden title bar), `ProviderScope` |
| `app.dart` | `MaterialApp`, themes, `PlatformMenuBar`, home / session switch |
| `theme/tokens.dart`, `theme/app_theme.dart` | sizes, durations, radii; light / dark `ThemeData`, `AppColors` extension |
| `shell/main_shell.dart`, `top_bar.dart`, `status_bar.dart` | area assembly; toolbar (chip, pause, search); status bar |
| `shell/command_palette.dart`, `activity_log.dart`, `debug_panel.dart` | ⌘K palette; activity log (ring buffer); debug panel |
| `shell/split_view.dart`, `layout_state.dart`, `placeholders.dart` | resizable dividers; pane sizes (persisted); side panel + monitor screen |
| `connections/model/` | `connection_profile.dart`, `subscription.dart`, `certificate_file.dart`, `connection_url.dart` |
| `connections/data/connection_repository.dart`, `secret_store.dart` | read / write `connections.json`; secrets (file in phase 1, keychain with signing) |
| `connections/state/connections_controller.dart`, `profile_validation.dart` | list, selection, editing, auto-save; field rules |
| `connections/ui/` | `connection_home.dart`, `connection_dialog.dart`, `dialog_common.dart` |
| `mqtt/worker/protocol.dart`, `mqtt_worker.dart` | commands and events (sealed); isolate entry point, `mqtt_client` |
| `mqtt/mqtt_session.dart`, `session_controller.dart` | UI-side facade; connection state exposed to the UI |

## 3. Window and areas

### 3.1 Window
- Default 1024 × 720, **minimum 800 × 500**, centred on first launch; size and position persisted and restored (`window_manager`).
- Title "MQTT Exploder"; connected: "MQTT Exploder — <profile name>".
- macOS: hidden title bar, traffic lights kept, the toolbar drags the window ([interface §3](../spec/01-interface.md)). Windows: native title bar.
- Closing the window closes connections, then quits.

### 3.2 macOS menus (`PlatformMenuBar`)
- **MQTT Exploder**: "About MQTT Exploder" (name, version), "Preferences…" (⌘,), Hide, Quit (⌘Q).
- **Edit**: Undo, Redo, Cut, Copy, Paste, Select all. Without it, editing shortcuts do not work in fields.
- **View**: command palette (⌘K), side panel (⌥⌘S), debug log (⇧⌘L).
- **Connection**: "Edit connections…" (⇧⌘O), "Disconnect" (⇧⌘D, enabled only during a session).
- **Window**: Minimize, Zoom.

Full labels and shortcuts: [interface §9, §10](../spec/01-interface.md).

### 3.3 Layout

```
┌───────────────────────────────── window ─────────────────────────────────────┐
│ ●●●  (● home · test.mosquitto.org ▾)  [Live]        [🔍 Search or run a command ⌘K] │  toolbar 44 px
├─────────────────────────────────────────────────┬─┬──────────────────────────┤
│ Tree area                                       │┊│ Side panel               │
│ (phase 1: monitor screen)                       │┊│ default 40 %, min 250 px │
│                                                 │┊│ details (top)            │
│                                                 │┊│ composer (bottom)        │
├─────────────────────────────────────────────────┴─┴──────────────────────────┤
│ ● Connected · 2 subscriptions · 1 240 msg/s · 53 210 messages        [Debug] │  status bar 26 px
└───────────────────────────────────────────────────────────────────────────────┘
```

Outside a session the connection home fills the space between the two bars (§5).

- **Vertical divider** (tree | side panel): 1 px visible handle, 8 px hit area, resize cursor on hover; side panel closes when dragged under 30 px; 250 px minimum width applies only while open.
- Pane sizes and open / closed state are **persisted**.
- Preferences: dialog opened by ⌘, or the palette ([interface §9](../spec/01-interface.md)); empty in phase 1.
- Side panel: details and composer empty in phase 1.

### 3.4 Top bar

44 px toolbar: [interface §4](../spec/01-interface.md). Phase 1 rules:
- Connection chip shown only during a session: status dot, profile name, host, profile menu with "Edit connections…" and "Disconnect" ("Cancel" during an attempt); the app's only Disconnect button, no confirmation.
- "Live" button disabled, tooltip "Pause — coming soon" (pause in phase 2).
- Fake "Search or run a command" field opens the palette ([interface §6](../spec/01-interface.md)).

### 3.5 Temporary monitor screen (tree area)
Phase 1 only, shown once connected; the tree takes this area in phase 2. Shows: host and connection URL; connection duration; messages received (total); distinct topics; messages per second (5 s moving average); batches received and last batch size; reconnect count. Used to check the connection and behaviour under heavy load.

### 3.6 Status bar and activity log

Goal: always know what the app is doing, without developer tools.

**Status bar**: telemetry only, 26 px, full width, always visible, home included ([interface §5](../spec/01-interface.md)).

| Part | Content |
|---|---|
| Left, always | Status dot + label: "Not connected", "Connecting…", "Connected", "Connection lost, reconnecting (attempt N)…", "Connection failed"; error message in error if any |
| During a session | "2 subscriptions" + warn chip "1 refused" (tooltip: refused topics) · sparkline + "1 240 msg/s" · "53 210 messages" · warn chip "Coalescing" while the isolate coalesces (§6.3) |
| Right | "Debug" button toggles the debug panel; error badge with the error count since it was last opened |

**Activity log** ("Activity log (N)" tab of the debug panel, [interface §8](../spec/01-interface.md)):
- Opened by "Debug" or ⇧⌘L; panel above the status bar, 200 px default, resizable, height persisted.
- One row per event: time (`HH:mm:ss.SSS`), level (info / warning / error, coloured icon and word), message; expandable technical detail for errors.
- Virtualised list; auto-scrolls to the bottom unless the user has scrolled up.
- Level filter; copy (whole log as text) and clear icons.
- Memory only: last 1 000 events (ring buffer), nothing on disk.

Logged events (never one per received message, so the log is never a bottleneck):
- connect requested (profile, URL), TCP / TLS / WebSocket open, TLS handshake, CONNACK (return code);
- subscription sent, granted (QoS) or refused;
- disconnect requested, connection lost (cause), reconnect attempt n and delay, reconnect succeeded;
- cancel, connect timeout, every error;
- coalescing entered and left (coalesced message count);
- profile created, saved, deleted; certificate loaded or refused; unreadable profiles file backed up.

## 4. Theme (tokens)

Tokens and Material theme: [interface §2](../spec/01-interface.md) (colours §2.1, shapes, sizes and text §2.2, components §2.3).

Code rules:
- sizes and durations in `Tokens` (`lib/theme/tokens.dart`); colours in the `AppColors` extension or the `ColorScheme` (`lib/theme/app_theme.dart`); never a hard-coded light colour;
- hand-defined `ColorScheme`: primary = accent, surface = pane, onSurface = ink, onSurfaceVariant = muted, outline = line;
- theme follows the system by default; forced choice in phase 5.

## 5. Connections window

Presentation: [connections](../spec/02-connections.md). Rules below are the code's.

### 5.1 General behaviour
- **Home**: fills the window between toolbar and status bar when the session is `idle`, `failed`, or `connecting` on a first attempt (`connectedSince == null`). Shown at launch and on every disconnect.
- **"Edit connections…" sheet** during a session (chip menu, palette, Connection menu, ⇧⌘O): same content, at most 860 × 560 (95 % × 85 % of a smaller window), close button, Esc closes it, closes itself when a connection succeeds. "Connect" there closes the active session, after confirmation, then connects the chosen profile.
- Left column: profile list (§5.2). Right: editor of the selected profile, one scrolling page (§5.3–5.5). Fixed footer: error banner, then "Connect".

### 5.2 Profile list (left column)
- Title "Connections"; one row per profile: initials, name, `host:port`; selection highlighted. Order: creation order.
- Click selects; double-click selects and connects. ↑ / ↓: previous / next profile when no field has focus.
- Right-click, long press or "⋯": "Connect", "Delete…" (with confirmation).
- "New connection" creates a profile "new connection", selects it and focuses "Name".
- Unnamed profile shown as "mqtt broker"; empty host shown as "No host". No profiles: "No connections yet" and "New connection".
- At launch the **last used profile** is selected. First launch: profile `test.mosquitto.org` (port 1883, subscriptions `#` and `$SYS/#`).

### 5.3 Main view

Editor, in this order:

| Field | Control | Default | Rule |
|---|---|---|---|
| Paste a URL | text, hint `mqtt://user@host:1883` | empty | on submit fills transport, host, port, username, password, path; schemes mqtt, mqtts, ws, wss, tcp, ssl; otherwise "Not a valid URL: use mqtt, mqtts, ws, wss, tcp or ssl." |
| Name | text, hint "My MQTT Connection" | "new connection" | — |
| Transport | segmented TCP / TLS / WebSocket / WSS | TCP | (mqtt, tls = false), (mqtt, true), (ws, false), (ws, true). Port switches to 1883 / 8883 / 80 / 443 only if it still holds one of these |
| Host | text | empty | **required**; whitespace trimmed |
| Port | numeric, 110 px | 1883 | **1–65535** |
| Username | text, hint "Optional" | empty | empty = absent |
| Password | masked, show / hide button | empty | empty = absent; stored in the profiles file (keychain with signing) |
| Path | text | `ws` | WebSocket / WSS only; switching to WebSocket suggests `ws` if empty |
| Validate certificate | switch | on | TLS / WSS only |

- Full URL shown with the TLS scheme (`mqtts://`, `wss://`) when encryption is on.
- Errors under the field; "Connect" disabled while any error remains.
- **Auto-save** 500 ms after the last keystroke; no "Save" button.
- "Connect" becomes "Cancel" during the attempt.
- **Delete**: "Delete connection" / "Delete the connection "<name>"? This cannot be undone.", buttons "Delete" (error) and "Cancel". The neighbouring profile is then selected; empty list → an empty profile is created.

### 5.4 Advanced view

Collapsible sections "Subscriptions" (summary "# · QoS 0" or "3 topics") and "Advanced" (client id).

- **Add subscription** ("Topic" field, QoS, "Add"): Enter in Topic = "Add"; empty topic refused; duplicate (same topic) refused with a message; field cleared on add.
- **QoS**: 0, 1, 2; tooltips "At most once", "At least once", "Exactly once".
- **Delete**: removes the clicked row ("Remove subscription").
- **No subscription**: "No subscription: nothing will be received."; "Connect" stays enabled.
- **Client ID**: editable; "Generate a new Client ID" button (`mqtt-exploder-` + 8 hex chars); empty = random id at each connection (hint "Random at each connection"); 23 chars max recommended (MQTT 3.1.1), warning beyond.

### 5.5 Certificates view

Collapsible section "Certificates" (summary "None" or file names): rows "Server certificate (CA)", "Client certificate", "Client key", each with "Select…" and "Remove"; note "Certificates are only used when Encryption (TLS) is on.".

- Native dialog; extensions `.crt`, `.pem`, `.cer`, `.der`, `.key`, plus "All files".
- **Checks**: size 64 bytes to **64 KiB**, else "File size must be between 64 bytes and 64 KiB."; content readable as PEM or DER, checked immediately, else "Not a valid certificate (PEM or DER expected)." (or "Not a valid private key (PEM or DER expected).") under the row, file not kept.
- Cancelling the picker produces **no** error.
- **Storage**: content kept (not the path), in the profiles file (client key in the keychain with signing).

### 5.6 Keyboard in the connections window
- **Enter**: connect, except in the URL and Topic fields (there it submits the URL or adds the subscription).
- **Esc**: cancels a running attempt; otherwise closes the sheet during a session.
- **⌘⌫**: delete the profile, after confirmation.

## 6. MQTT connection

### 6.1 States

```
          connect()             CONNACK OK
 idle ───────────────► connecting ───────────► connected
  ▲                       │  │                    │
  │       cancel()        │  │ failure / timeout  │ network loss
  ├───────────────────────┘  ▼                    ▼
  │                       failed (message)    reconnecting (n, delay)
  │                                              │      │
  │            disconnect()                      │      │ OK → connected
  └──────────────────────────────────────────────┴──────┘
```

| State | Chip | Connection home | Notification |
|---|---|---|---|
| idle | hidden | visible | — |
| connecting (first attempt) | hidden | visible, "Cancel" button | — |
| failed | hidden | visible | readable message in the error banner; expandable technical detail |
| connected | ok dot | hidden | — |
| reconnecting | warn dot, "Reconnecting · try N" | hidden, tree kept | a single "Connection lost, reconnecting…" notification; detail in status bar and log |

### 6.2 Rules
- **Connect timeout** 15 s, then `failed`, "Broker did not respond within 15 s".
- **Auto-reconnect** on loss of an established connection: backoff 1, 2, 4, 8, 16, then 30 s (cap); reset on success; unlimited attempts; "Disconnect" stops it.
- **Subscriptions** sent on every connect and reconnect. Broker refusal reported ("Subscription to "<topic>" rejected") without dropping the connection.
- **Client options**: MQTT 3.1.1; keep-alive 60 s; clean session; profile Client ID, else random; username and password if set.
- **TLS**: `SecurityContext` built from the profile certificates; SNI on the host; "Validate certificate" off → any server certificate accepted (`onBadCertificate`).
- **WebSocket**: URL `ws(s)://host:port/path`; subprotocol `mqtt`.
- **Plain error messages**, expandable technical detail: "Host not found"; "Connection refused (is the broker running on this port?)"; "Not authorized"; "Bad username or password"; "TLS handshake failed: <reason>"; "Broker did not respond within 15 s".
- **One active connection at a time.**
- **Window close**: clean disconnect, 2 s max.

### 6.3 MQTT isolate and protocol

**Commands (UI → isolate)**: `Connect(resolved profile: options, secrets, certificates)`; `Cancel`; `Disconnect`; `Subscribe(topic, qos)` and `Unsubscribe(topic)` (reserved for later); `Shutdown`.

**Events (isolate → UI)**:
- `StateChanged(state, attempt, nextDelay)`;
- `Error(code, readableMessage, detail)`;
- `SubscriptionResult(topic, granted / refused)`;
- `MessageBatch(list of {topic, Uint8List payload, qos, retain, timestamp}, coalescedCount)`;
- `Stats(totalMessages, topics, rate, coalescingActive)`;
- `Log(timestamp, level, message, detail)`: feeds the activity log (§3.6).

**Batches**:
- **Sent** every **100 ms**, or as soon as a batch reaches 5 000 messages.
- **Saturation** (3 previous batches unacknowledged): the isolate keeps the last message per topic and counts coalesced messages. Memory bounded by topic count, not by duration × rate.
- **Acknowledgement** of each batch by the UI once processed: backpressure.
- **Phase 1**: batches feed the monitor screen; the tree model (phase 2) plugs in there.

## 7. Persistence

Folder: `~/Library/Application Support/<bundle id>/` (macOS sandbox: `~/Library/Containers/<bundle id>/…`).

**`connections.json`**:

```json
{
  "version": 1,
  "lastUsedId": "6f1c…",
  "profiles": [
    {
      "id": "6f1c…", "name": "test.mosquitto.org",
      "protocol": "mqtt", "host": "test.mosquitto.org", "port": 1883, "basePath": null,
      "username": null, "tls": false, "validateCertificate": true,
      "clientId": null,
      "subscriptions": [{"topic": "#", "qos": 0}, {"topic": "$SYS/#", "qos": 0}],
      "caCertificate": {"name": "ca.crt", "data": "LS0tLS1CRUdJTi…"},
      "clientCertificate": null,
      "password": "…",
      "clientKey": null
    }
  ]
}
```

- Certificates and key: `data` = the selected file in base64 (PEM or DER, as is).
- **Atomic write**: temporary file, then rename.
- **Unreadable file**: renamed `connections.json.bak-<date>`, default profiles recreated, user notified.

**Secrets** (password, client key): in `connections.json` while the app is unsigned, file mode `0600`. Accessed through the `SecretStore` interface: keychain in phase 5 (keys `profile/<id>/password` and `profile/<id>/clientKey`, automatic migration on first launch) without touching the rest of the code.

**`ui_state.json`**: window position and size, pane sizes, panes open / closed, debug panel height.

## 8. macOS configuration

- **Display name**: MQTT Exploder (`CFBundleName`, `CFBundleDisplayName`, app menu).
- **Bundle id**: `io.bmconseil.mqttexploder`.
- **Signing**: none in phase 1 (Flutter ad hoc signing in development).
- **Entitlements** (`DebugProfile.entitlements`, `Release.entitlements`): `com.apple.security.app-sandbox`; `com.apple.security.network.client` (broker connection); `com.apple.security.files.user-selected.read-write` (certificates, then value export in phase 3); no keychain entitlement in phase 1.
- **Minimum macOS**: Flutter 3.50 default.

## 9. Acceptance criteria

Public test brokers: `test.mosquitto.org` (1883 TCP, 1884 TCP with `rw` / `readwrite`, 8886 TLS Let's Encrypt, 8080 WebSocket, 8081 WebSocket TLS, 8883 TLS with the mosquitto.org CA to import).

**Window and areas**
1. First launch: 1024 × 720 centred, connection home, `test.mosquitto.org` selected.
2. Resize and move the window, adjust panes, quit, relaunch: all restored.
3. Side panel dragged under 30 px closes; ⌥⌘S reopens it at its last width.
4. macOS: the window drags by empty toolbar space.
5. Light and dark follow the system; all text readable.
6. ⌘C / ⌘V / ⌘A work in every field.

**Profiles**
7. Create, rename, edit, delete a profile, quit, relaunch: changes kept.
8. Empty host or port 70000: error under the field, "Connect" disabled.
9. Empty or duplicate subscription refused with a message.
10. PEM and DER certificates accepted; arbitrary text file refused with a message; cancelled picker: no message.
11. `connections.json` has mode `0600`.

**Connection**
12. Connects on 1883, 1884 (credentials), 8886 (TLS), 8080 (WebSocket), 8081 (WebSocket TLS).
13. 1884, wrong password: "Bad username or password" or "Not authorized".
14. 8883 with validation: readable TLS failure; without validation or with the CA imported: connects.
15. Non-existent host: "Host not found" in under 5 s.
16. Silent address (`10.255.255.1`): "Broker did not respond within 15 s"; "Cancel" aborts immediately.
17. Connected, Wi-Fi off: warn or error dot, a single notification. Network back: auto-reconnect, ok dot, subscriptions active (message counter moves).
18. "Disconnect": back to the home, no further reconnect.

**Status bar and log**
19. Every connection step (request, open, CONNACK, each subscription) is logged with its time; the status bar shows the state continuously.
20. Refused subscription (1884, user `wo` / `writeonly`, depending on the broker): "1 refused" chip, warning in the log, connection kept.
21. During a reconnect the bar shows the attempt number.
22. The log copy icon copies the whole log as readable text.

**Load**
23. `#` on `test.mosquitto.org` for 5 minutes: window moves and panes resize without stutter; dropped frames (Flutter performance tool) under 1 %; stable memory; monitor counters advancing; if the UI falls behind, "Coalescing" in the status bar and the coalesced count in the log.

## 10. Build order

1. `flutter_app/` project (macOS + Windows), entitlements, bundle id, dependencies.
2. Theme and tokens; shell with areas, dividers and persisted sizes; menus.
3. Models, JSON repository, `SecretStore` (file); profile controller with auto-save.
4. Connection home: list, editor, Subscriptions / Certificates / Advanced sections; validation; "Edit connections…" sheet.
5. MQTT isolate: protocol, TCP / TLS / WebSocket, states, errors, reconnect, batches, backpressure.
6. Wiring: toolbar and chip, status bar, debug panel, monitor screen, notifications.
7. Unit tests (models, serialisation, validation, URL parsing, state machine) and widget tests (form), then acceptance criteria.

Each step is a separate commit, on request.

## 11. Open questions

None: the look is set by [interface](../spec/01-interface.md).
