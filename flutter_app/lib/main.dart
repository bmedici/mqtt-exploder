import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import 'app.dart';
import 'settings/preferences.dart';
import 'shell/layout_state.dart';
import 'theme/tokens.dart';

Future<void> main() async {
  // Bindings before any plugin call
  WidgetsFlutterBinding.ensureInitialized();

  // Saved UI state, read before the first frame
  final store = await UiStateStore.open();
  final initial = await store.load();

  // Saved preferences, read before the first frame
  final preferencesStore = await PreferencesStore.open();
  final preferences = await preferencesStore.load();

  // Window placed and shown before the first frame
  _configureWindow(initial.windowBounds);

  runApp(
    ProviderScope(
      overrides: [
        uiStateStoreProvider.overrideWithValue(store),
        initialUiStateProvider.overrideWithValue(initial),
        preferencesStoreProvider.overrideWithValue(preferencesStore),
        initialPreferencesProvider.overrideWithValue(preferences),
      ],
      child: const _WindowSync(child: MqttExploderApp()),
    ),
  );
}

// Title, minimum size, saved or default bounds, then show
void _configureWindow(Rect? bounds) {
  final window = WindowManager.instance.getCurrent();
  // No native window found: nothing to configure
  if (window == null) {
    return;
  }
  window.title = 'MQTT Exploder';
  // macOS: hidden title bar with the traffic lights kept; other platforms keep the native bar
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    window.titleBarStyle = TitleBarStyle.hidden;
    window.isWindowControlButtonsVisible = true;
  } else {
    window.titleBarStyle = TitleBarStyle.normal;
  }
  window.minimumSize = Tokens.windowMinSize.toNative();
  // Restore saved bounds, or default size centered on first launch
  if (bounds != null) {
    window.bounds = bounds.toNative();
  } else {
    window.setSize(Tokens.windowDefaultSize.toNative(), false);
    window.center();
  }
  window.show();
  window.focus();
}

// Saves window bounds after moves and resizes (debounced), listens to window events
class _WindowSync extends ConsumerStatefulWidget {
  const _WindowSync({required this.child});

  final Widget child;

  @override
  ConsumerState<_WindowSync> createState() => _WindowSyncState();
}

class _WindowSyncState extends ConsumerState<_WindowSync> {
  Timer? _debounce;
  ListenerId? _listenerId;

  @override
  void initState() {
    super.initState();
    // Listen to every window event of the app
    _listenerId = WindowManager.instance.addListener(_onWindowEvent);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    // Drop the listener
    final id = _listenerId;
    if (id != null) {
      WindowManager.instance.removeListener(id);
    }
    super.dispose();
  }

  // Only moves and resizes change the saved bounds
  void _onWindowEvent(WindowEvent event) {
    // Move or resize: schedule a save
    if (event is WindowMovedEvent || event is WindowResizedEvent) {
      _scheduleSave();
    }
  }

  // Debounce: save 500 ms after the last move or resize
  void _scheduleSave() {
    _debounce?.cancel();
    _debounce = Timer(Tokens.autosaveDelay, _saveBounds);
  }

  // Read the current bounds and hand them to the layout controller
  void _saveBounds() {
    final window = WindowManager.instance.getCurrent();
    // Window or widget gone meanwhile: nothing to save
    if (window == null || !mounted) {
      return;
    }
    ref.read(layoutProvider.notifier).setWindowBounds(window.bounds.toRect());
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
