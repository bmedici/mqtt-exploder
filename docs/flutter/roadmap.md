# Roadmap

Entry point for resuming work. The target is the [spec](../spec/00-index.md), which is authoritative; the [mockups](../spec/mockups.html) are approximate.

Code checks: `flutter analyze` clean, `flutter test` green (130 tests).

## 1. Status by spec area

| Spec | Subject | Status |
|---|---|---|
| [interface §2](../spec/01-interface.md) | Tokens, `AppColors`, theme | Done. Left: menus and palette at radius 12 with soft shadow (WP B). |
| [interface §3](../spec/01-interface.md) | Window and platforms | Done (`lib/main.dart`). Window dragging to check on screen. |
| [interface §4, §5](../spec/01-interface.md) | Toolbar, status bar | Partial (WP A). |
| [interface §6](../spec/01-interface.md) | Command palette | Partial: "Copy topic path", "Copy value" missing; arrows to check (WP B). |
| [interface §8](../spec/01-interface.md) | Debug panel | Done. |
| [interface §10](../spec/01-interface.md) | Keyboard shortcuts | Partial: macOS only, via `PlatformMenuBar`; none on Windows and Linux (WP C). |
| [interface §12](../spec/01-interface.md) | Tablet and phone | To do (phase 7, WP H). |
| [connections](../spec/02-connections.md) | Home, "Edit connections…" sheet, `parseConnectionUrl` | Done (tested). |
| [tree](../spec/03-tree.md) | Row, guides, typed values, activity dot, filter and highlight | Done (filter tested). |
| [tree](../spec/03-tree.md) | Density, context menu, copy on hover, Space, ⌘C, filter keyboard, "Waiting for messages…" | To do or check (WP D). |
| [details](../spec/04-details.md) | Details panel | To do (phase 3, WP F). |
| [publish](../spec/05-publish.md) | Docked composer | To do (phase 4, WP G). |

## 2. Code facts

- **Shell**: `MainShell({home, showHome, treeArea, sidePanel, onOpenPalette, statusBar, logPanel})` (`lib/shell/main_shell.dart`); `showHome` true → the body is the home. `lib/app.dart` computes `showHome` via `sessionControllerProvider.select(_showsHome)` and declares the macOS menus.
- **Session**: `SessionState` holds the phase, `attempt` and `connectedSince`. Actions go through `requestConnect` (`lib/connections/ui/dialog_common.dart`) and the session controller.
- **Worker** (MQTT isolate): events `WorkerReady`, `StateChanged`, `ErrorEvent`, `SubscriptionResult`, `MessageBatch`, `StatsEvent`, `LogEvent`. No publish-result event: "Acked" needs a protocol change (decision 2).
- **Tree**: `TopicNode` keeps only the last message, no history (decision 1). Controller `lib/tree/topic_tree_controller.dart`: `setFilter`, `reveal`, `buildTreeView`, `openAncestors`, `searchTopics`.
- **Details and publish**: `lib/details/details_panel.dart` (≈ 350 lines: header, tags, fact grid, Raw / Decoded tabs); `lib/publish/publish_panel.dart` (≈ 150 lines). Tabbed side panel in `lib/shell/placeholders.dart`; target: details on top, docked composer below, no tabs.
- **Layout**: `lib/shell/layout_state.dart` has unused `drawerOpen`, `toggleDrawer`, `setDrawerOpen`; `drawerOpen` is serialised in the preferences (decision 4).
- **Dependencies**: `re_highlight`, `diff_match_patch`, `protobuf`, `re_editor` / `flutter_code_editor` absent from `pubspec.yaml` (decision 3).
- `HealthIndicator` (`lib/shell/health_indicator.dart`) is unused (decision 5).
- `formatCount(int)` lives in `lib/shell/status_bar.dart`; move it to a shared utility once a second screen needs it.

## 3. Work packages

Each work package (WP) owns its files; two WPs of the same wave never touch the same file. `lib/app.dart`, `lib/shell/main_shell.dart` and `pubspec.yaml` belong to the **lead** (main session), who integrates.

### Wave 1 — polish, no decision needed

**WP A — Toolbar and status bar** ([interface §4, §5](../spec/01-interface.md)). Files: `lib/shell/top_bar.dart`, `lib/shell/status_bar.dart`, `lib/shell/health_indicator.dart` (to delete).
- **Chip**: hidden outside a session; host hidden under 760 px; "Connecting…" and "Reconnecting · try N" (`SessionState.attempt`); check mark on the current profile; "Disconnect" in error, "Cancel" during an attempt.
- **Pause**: button disabled, tooltip "Pause — coming soon".
- **Search**: fake field collapses to its icon under 900 px; "Ctrl K" outside macOS.
- **Status bar**: no URL; "messages" hidden under 1000 px, sparkline under 860 px; "refused" chip tooltip lists the refused topics.
- Delete `health_indicator.dart` (decision 5).

**WP B — Palette and menus** ([interface §2.3, §6](../spec/01-interface.md)). Files: `lib/shell/command_palette.dart`, `lib/theme/app_theme.dart`.
- "Copy topic path" and "Copy value" actions, only when a topic is selected; "Filter topics: <text>" action if missing.
- ↑ / ↓ move the highlight; the field does not consume the arrows.
- Shortcut labels: macOS symbols on macOS, "Ctrl" elsewhere.
- Theme: `menuTheme`, `popupMenuTheme`, `MenuAnchor` and palette at `Tokens.radiusWindow` (12) with soft shadow; cards and dialogs at 10, no shadow.

**WP C — Windows and Linux shortcuts** ([interface §10](../spec/01-interface.md)). Lead only. Files: `lib/app.dart`, `lib/shell/main_shell.dart`, `lib/app_commands.dart`.
- `Shortcuts` + `Actions` at shell level, non-macOS only, for every row of the shortcut table.
- Intents shared with the macOS menus: no duplicated logic.

**WP D — Tree** ([tree](../spec/03-tree.md)). Files: `lib/tree/topic_tree_view.dart`, `lib/tree/tree_pane.dart`, `lib/tree/tree_filter_bar.dart`, `lib/settings/**`.
- **"Row density" preference** (Compact 22 / Default 26 / Touch 44) in the model and preferences screen; drives `itemExtent`, body 15 in Touch.
- **Copy button on hover**: copies the path.
- **Context menu** (right-click, long press): "Copy topic", "Copy value"; Delete entries in phase 2.
- **Keyboard**: Space opens or closes the whole subtree; ⌘C / Ctrl+C copies the value; ⇧⌘C copies the path.
- **Filter**: Esc clears the field, then returns focus to the tree; ↓ moves to the first row.
- **Empty tree during a session**: "Waiting for messages…".
- Tests in `test/tree/` for any added pure logic.

### Wave 2 — once the user decides (§4)

**WP F — Details panel** ([details](../spec/04-details.md)). Depends on decision 1. Files: `lib/details/**` (widgets to create: `breadcrumb.dart`, `value_card.dart`, `sparkline.dart`, `history_list.dart`), `lib/shell/placeholders.dart`. If decision 1 is accepted: history buffer in `lib/tree/` (separate WP, with tests).

Order: 1. breadcrumb and metadata line; 2. value card (Auto / JSON / Raw / Hex); 3. sparkline and big number; 4. history and Diff; 5. counters line; 6. view of a node without a value.

**WP G — Docked composer** ([publish](../spec/05-publish.md)). "Acked" depends on decision 2; everything else proceeds without it, with "Sent HH:MM:SS". Files: `lib/publish/**`, `lib/shell/placeholders.dart` (once WP F is done, or in the same WP), `lib/shell/layout_state.dart` (composer height and collapsed state).

### Wave 3 — mobile (phase 7)

**WP H — Width-based shells** ([interface §12](../spec/01-interface.md)).
- **Files to create**: `lib/shell/medium_shell.dart`, `lib/shell/compact_shell.dart`, `lib/tree/tree_level_page.dart`; selection by `LayoutBuilder` in `lib/app.dart` (lead).
- **Prerequisites**: WP F and G (the topic page reuses details and composer).

## 4. Decisions for the user to approve

Present: what, why, cost, alternatives. Wait for an explicit "yes".

1. **Per-topic history buffer** (ring of N messages, e.g. 120) in or beside the tree. Serves the sparkline, observed period, Diff, list and export. Memory and architecture choice.
2. **Publish-result event** in the worker protocol (e.g. `PublishResult{id, ok, error, at}`). Isolate architecture change.
3. **Packages to add**: `re_highlight` (JSON highlighting; alternative: in-house); `diff_match_patch` (Diff); `protobuf` (Sparkplug); `re_editor` or `flutter_code_editor` (composer editor; alternative: mono `TextField`).
4. **Delete the unused `drawerOpen` field** from `layout_state.dart` (with `toggleDrawer`, `setDrawerOpen`). It is serialised, so the preferences format changes (reading already tolerates its absence).
5. **Delete the unused `HealthIndicator`** (`lib/shell/health_indicator.dart`).

## 5. Agent rules

Copy into every agent brief.

- **Style** (user's global rules): one single-line title comment per logical block (`// Guard empty payload`); guard `return`, `break`, `continue` on their own indented line, never `if (x) return;`; **no ternary operator**, use `if` / `else`.
- **Colours**: always `AppColors` or `ColorScheme`, never a light colour from `Tokens`. UI text in English, sentence case. Icons `*_outlined` or `*_rounded`.
- **Allowed commands**: `flutter analyze` and `flutter test` only, in `flutter_app/`. Never `flutter build`, `flutter run` or `pub add`.
- **Forbidden**: adding dependencies; changing the worker or protocol; adding a global provider without approval; workarounds (find the cause).
- **Git**: no commit, no push, no `git stash`, no `git checkout` of files. Only the lead commits, at the user's request.
- **Writes**: only in the WP's files. Nothing outside the repository (no `/tmp`).
- **End of WP**: `flutter analyze` clean on the WP's files, then `flutter test` green. Report: files touched, what is left, points to check on screen.

## 6. For the user to check on screen

Agents do not run the app:
- window dragging by the toolbar (macOS);
- arrows in the palette;
- toolbar and status bar at 800 px;
- full dark theme;
- "Edit connections…" sheet during a session;
- activity dot with animations disabled.
