# MQTT Exploder specification

MQTT Exploder is a desktop MQTT client: it connects to a broker, builds the tree of received topics, shows the value and history of the selected topic, and publishes messages. Written in Flutter, [MIT](../../LICENSE) licence, © BM Conseil. This spec is normative; it defines the product's behaviour and appearance.

## Target

- **macOS** first, then **Windows**; **iOS** and **Android** later (phase 7).
- **Out of scope**: web version, server mode or remote access, demo mode.

## Contents

| File | Content |
|---|---|
| [00-index.md](00-index.md) | Purpose, target, contents, conventions, product decisions |
| [01-interface.md](01-interface.md) | Principles, tokens, window, toolbar, status bar, command palette, layout, debug panel, menus, preferences, dialogs, shortcuts, accessibility, tablet and phone |
| [02-connections.md](02-connections.md) | Profiles, fields, validation, connection home, "Edit connections…" sheet, MQTT session |
| [03-tree.md](03-tree.md) | Tree building, row, states, keyboard, density, filter, decoding shown in the tree |
| [04-details.md](04-details.md) | Details panel: header, value card, formats, history, diff, counters, export |
| [05-publish.md](05-publish.md) | Composer docked under the details |
| [06-charts.md](06-charts.md) | Charts (later feature) |
| [07-data.md](07-data.md) | Persistence, settings, local data, AI assistant (later feature) |
| [mockups.html](mockups.html) | Visual reference, open in a browser; the spec wins on any mismatch |

## Conventions

- Docs in **English**; UI strings in **English**, sentence case, verbatim in double quotes ("Edit connections…").
- Acronyms in capitals in the UI: TLS, QoS, JSON, URL, MQTT.
- Colours in hex, light then dark, named by role (accent, muted, warn…) as defined in [interface §2.1](01-interface.md).
- Sizes in logical pixels. Shortcuts in macOS symbols; Windows and Linux equivalents in [interface §10](01-interface.md).
- Cross-references: file name and section number, e.g. [interface §2.1](01-interface.md).
- An unbuilt feature stays specified, with its delivery phase in parentheses, e.g. "(phase 3)".

| Phase | Delivery |
|---|---|
| 1 | Window, status bar, activity log, connection profiles, MQTT session |
| 2 | Topic tree, counters, activity, filter, pause, topic deletion |
| 3 | Details panel: value, formats, decoder choice, diff, history |
| 4 | Publish composer |
| 5 | macOS polish: full preferences, menus, About, auto-update, signing, keychain, notarisation, disk image |
| 6 | Windows: shortcuts, installer, updates |
| 7 | Tablet and phone |

## Product decisions

| Topic | Decision |
|---|---|
| Platforms | macOS, then Windows, later iOS and Android. No web. |
| Identity | Display name "MQTT Exploder", application ID `io.bmconseil.mqttexploder`. |
| Licence | MIT, © BM Conseil. |
| Layout | Tree on the left, selected topic on the right (details, composer below), status bar at the bottom. Full-window connection home outside a session. |
| Look | Tinted neutral surfaces, teal accent, sentence case, Material outlined icons bundled with Flutter, no icon package ([interface §1](01-interface.md)). |
| Theme | Follows the system; manual Light / Dark in preferences. |
| Performance | MQTT client and model run off the UI thread; the UI receives batches coalesced per topic, about 10 per second. No per-message work on the UI thread; virtualised lists everywhere. |
| Protocol | MQTT 3.1.1 over TCP, TLS, WebSocket and WSS. MQTT 5 later. |
| Saving | Profiles save automatically, no "Save" button. Pane sizes, window size and position are remembered. |
| Secrets | No keychain while the app is unsigned: passwords and keys stay in the profiles file, readable by the user only. Keychain with signing (phase 5). |
| Decoder | Manual choice of display format (phase 3), on top of auto-detection. |
| Activity tracking | Status bar and activity log: the user always sees what the app is doing. |
| Charts | Later feature ([charts](06-charts.md)). |
| AI assistant | Later feature ([data](07-data.md)). |

## Later features

Planned, no phase set.

| Feature | File |
|---|---|
| Last Will (LWT) in the profile | [02](02-connections.md) |
| ALPN (AWS IoT on port 443), system certificate authorities, PSK-TLS | [02](02-connections.md) |
| Profile folders, sorting and drag-and-drop reordering; profile export and import; "Save as copy" | [02](02-connections.md) |
| Certificate import from a `.zip` archive | [02](02-connections.md) |
| MQTT 5: real negotiation, user properties on read and publish | [02](02-connections.md), [04](04-details.md), [05](05-publish.md) |
| `+` wildcard in the tree filter | [03](03-tree.md) |
| Sparkplug B metric names resolved from birth messages; Sparkplug B timestamps as numbers | [04](04-details.md), [07](07-data.md) |
| CSV export of history; continuous CSV logging | [04](04-details.md) |
| Hex publishing; Sparkplug B encoder | [05](05-publish.md) |
| Configurable maximum message size | [07](07-data.md) |
| Protobuf and CBOR decoders; image display | [07](07-data.md) |
| Minimise to the notification area | [01](01-interface.md) |
