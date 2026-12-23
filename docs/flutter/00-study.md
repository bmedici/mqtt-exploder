# Study — MQTT Exploder in Flutter

Functional and UI spec: [docs/spec/](../spec/00-index.md). Toolchain: Flutter 3.50.3 stable, Dart 3.14.3.

## 1. Scope decisions

| Topic | Decision |
|---|---|
| Platforms | macOS, then Windows; iOS / Android possibly. No web. |
| Layout | Tree on the left, selected topic on the right (§4). |
| Icons | Material *outlined* icons bundled with Flutter; no icon package. |
| Location | `flutter_app/` at the repository root. |
| Identity | Display name **MQTT Exploder**, bundle id `io.bmconseil.mqttexploder`. |
| Licence | [MIT](../../LICENSE), © BM Conseil. |
| Signing | Later. Until then no keychain: secrets live in the profiles file (§6). |
| Out of scope for phases 1–7 | Charts ([charts](../spec/06-charts.md)), AI assistant ([data](../spec/07-data.md)). |

## 2. Performance principles built into the design

1. **No per-message work on the UI thread.** MQTT client and model run in a dedicated **isolate**; the UI gets **batches** at a fixed rate (≈ 10/s), grouped by topic.
2. **Bounded work per batch**: size and time capped; beyond, coalescing per topic (last value + counter).
3. **No global recomputation per message**: incremental counters; nodes marked "changed" once per batch.
4. **Virtualised lists everywhere**: tree, history, connection list.
5. **Every request has a timeout** (connect, save, file read).
6. **An error never blocks what follows**: caught per message or per batch, and logged.

## 3. Architecture

```
┌────────────────────────── main isolate (UI) ────────────────────────────┐
│  Widgets  ←  Riverpod (app state)  ←  MqttSession (facade)              │
└───────────────────────────────────────▲───────────────────┬─────────────┘
                                        │ events            │ commands
                                        │ (state, errors,   │ (connect, disconnect,
                                        │  message batches) │  subscribe, publish…)
┌───────────────────────────────────────┴───────────────────▼─────────────┐
│ "mqtt worker" isolate: mqtt_client + model (tree from phase 2)          │
└─────────────────────────────────────────────────────────────────────────┘
```

- **Isolate protocol**: Dart `sealed` classes (commands, events) over `SendPort` / `ReceivePort`. Payloads as `Uint8List`, no base64.
- **State**: `flutter_riverpod`, no code generation. Hand-written immutable models (`copyWith`, `toJson` / `fromJson`); no `build_runner`.
- **Code layout**: by feature (`connections/`, `mqtt/`, `shell/`, `theme/`, `tree/`, `details/`, `publish/`, `settings/`).

### Candidate packages

| Need | Package | Phase | Note |
|---|---|---|---|
| MQTT 3.1.1 client, TCP / TLS / WebSocket | `mqtt_client` | 1 | MQTT 5 possible with `mqtt5_client` |
| State | `flutter_riverpod` | 1 | |
| Window (min size, saved position, hidden title bar) | `window_manager` | 1 | |
| System folders | `path_provider` | 1 | `Application Support` on macOS |
| Secrets (passwords, client key) | `flutter_secure_storage` | 5 | macOS keychain, with signing; see §6 |
| File picking (certificates, export) | `file_selector` | 1 | Official Flutter package |
| Identifiers | `uuid` | 1 | |
| Virtualised tree | flat fixed-height list (`itemExtent`) | 2 | Validated by a 50 000-topic prototype |
| JSON highlighting | `re_highlight` or in-house | 3 | To validate |
| Diff | `diff_match_patch` | 3 | To validate |
| Sparkplug B decoding | `protobuf` + Sparkplug `.proto` | 3 | To validate |
| Payload editor | `re_editor`, `flutter_code_editor` or mono `TextField` | 4 | Risk: compare |
| Auto-update | `auto_updater` (Sparkle / WinSparkle) | 5 | |

Versions: whatever is current at implementation (`flutter pub add`), no arbitrary pinning.

## 4. Rendering

Look defined by [interface](../spec/01-interface.md): neutral surfaces, teal accent, unified toolbar, connection home, aligned tree, sentence case.

| Topic | Choice |
|---|---|
| Font | System font (SF Pro on macOS, Segoe UI on Windows); mono for values, typed topics and code |
| Density | Compact desktop density (`VisualDensity.compact`); tree density adjustable ([tree](../spec/03-tree.md)) |
| Light / dark | Follows the system by default; manual override optional |
| Connections | Full-window home outside a session, "Edit connections…" sheet during a session ([connections](../spec/02-connections.md)) |
| Connection form | One scrolling page, collapsible sections |
| Profile saving | Automatic, no "Save" button |
| Pane sizes | Persisted across launches |
| Activity visibility | Status bar and debug panel always show what the app is doing ([interface §5, §8](../spec/01-interface.md)) |

Technical base: Material 3 with a `ColorScheme` **defined by hand** from the tokens ([interface §2](../spec/01-interface.md)), no seed-colour generation.

## 5. Phases

| Phase | Content | Spec |
|---|---|---|
| **1** | Window, screen areas, toolbar, status bar, profiles and connection home, MQTT connection — detail: [phase-1.md](phase-1.md) | [interface](../spec/01-interface.md), [connections](../spec/02-connections.md) |
| 2 | Receiving and tree: model in the isolate, batches, virtualised tree, counters, activity dot, sort, filter, ⌘K palette, pause, topic deletion | [tree](../spec/03-tree.md), [interface §6](../spec/01-interface.md) |
| 3 | Details panel: breadcrumb, metadata, value card (Auto, JSON, Raw, Hex, Sparkplug B), diff, history, counters, copy, export | [details](../spec/04-details.md) |
| 4 | Composer docked under the details: topic, editor, formats, QoS, retain, recents, ⌘↩, send feedback | [publish](../spec/05-publish.md) |
| 5 | Settings and macOS polish: preferences, broker statistics, full menus, shortcuts, About, auto-update, signing, keychain secrets, notarisation, DMG | [interface §9, §10](../spec/01-interface.md), [data](../spec/07-data.md) |
| 6 | Windows: Ctrl shortcuts, installer, update | [interface §3, §10](../spec/01-interface.md) |
| 7 | (Optional) iOS / Android: width-based shells, level-by-level navigation, certificate import, background | [interface §12](../spec/01-interface.md) |

Each phase ends with a usable app and verifiable acceptance criteria. Progress: [roadmap](roadmap.md).

## 6. Risks

| Risk | Mitigation |
|---|---|
| High throughput (`#` on a busy public broker) must keep the UI smooth | Isolate, batches, throughput and dropped-frame measurement in phase 1; 50 000-topic tree prototype opening phase 2 |
| macOS keychain: `flutter_secure_storage` needs a signed app in practice | Secrets in the profiles file (mode `0600`) until phase 5, behind a `SecretStore` interface so the keychain plugs in alone |
| macOS sandbox blocks connection and certificate picking without entitlements | `network.client` and `files.user-selected.read-write` in phase 1 |
| Limited Flutter code editors (highlighting, search, folding) | Compare two packages opening phase 4 |
| `mqtt_client` TLS with PEM / DER client certificates and optional validation | Phase 1 acceptance criteria (public test brokers) |
