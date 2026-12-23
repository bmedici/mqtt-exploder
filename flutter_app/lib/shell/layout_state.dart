import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show max;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../theme/tokens.dart';

// Panel sizes and open / closed state, remembered between launches (phase-1 §7)
class LayoutState {
  const LayoutState({
    this.drawerOpen = false,
    this.sidePanelOpen = true,
    this.sidePanelWidth,
    this.logOpen = true,
    this.logHeight = Tokens.activityLogDefaultHeight,
  });

  final bool drawerOpen;
  final bool sidePanelOpen;

  // Null means the default 40 % of the available width
  final double? sidePanelWidth;
  final bool logOpen;
  final double logHeight;

  // Copy with some fields replaced
  LayoutState copyWith({
    bool? drawerOpen,
    bool? sidePanelOpen,
    double? sidePanelWidth,
    bool? logOpen,
    double? logHeight,
  }) {
    return LayoutState(
      drawerOpen: drawerOpen ?? this.drawerOpen,
      sidePanelOpen: sidePanelOpen ?? this.sidePanelOpen,
      sidePanelWidth: sidePanelWidth ?? this.sidePanelWidth,
      logOpen: logOpen ?? this.logOpen,
      logHeight: logHeight ?? this.logHeight,
    );
  }
}

// Whole content of ui_state.json
class UiStateFile {
  const UiStateFile({required this.layout, this.windowBounds});

  final LayoutState layout;

  // Null on first launch: the window is then centered
  final Rect? windowBounds;
}

// Reads and writes ui_state.json; writes are atomic (temp file, then rename)
class UiStateStore {
  UiStateStore(this.path);

  final String path;

  // Chain of pending writes, so two saves never interleave
  Future<void> _queue = Future<void>.value();

  // Store in the application support folder
  static Future<UiStateStore> open() async {
    final dir = await getApplicationSupportDirectory();
    // Folder must exist before the first write
    await dir.create(recursive: true);
    return UiStateStore('${dir.path}${Platform.pathSeparator}ui_state.json');
  }

  // Read the file; defaults when missing or unreadable
  Future<UiStateFile> load() async {
    final file = File(path);
    // First launch: no file yet
    if (!await file.exists()) {
      return const UiStateFile(layout: LayoutState());
    }
    try {
      final json = jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      return _fromJson(json);
    } catch (e) {
      // Unreadable file: start from defaults
      debugPrint('ui_state.json unreadable, using defaults: $e');
      return const UiStateFile(layout: LayoutState());
    }
  }

  // Queue an atomic write of the whole state
  Future<void> save(UiStateFile state) {
    _queue = _queue.then((_) => _write(state));
    return _queue;
  }

  // Temp file, then rename over the target
  Future<void> _write(UiStateFile state) async {
    final tmp = File('$path.tmp');
    try {
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(_toJson(state)), flush: true);
      await tmp.rename(path);
    } catch (e) {
      // Saving is best effort: the app keeps running
      debugPrint('ui_state.json not saved: $e');
    }
  }

  // Parse the stored map
  static UiStateFile _fromJson(Map<String, dynamic> json) {
    // Window bounds, when saved
    Rect? bounds;
    final window = json['window'];
    if (window is Map<String, dynamic>) {
      bounds = Rect.fromLTWH(
        (window['x'] as num).toDouble(),
        (window['y'] as num).toDouble(),
        (window['width'] as num).toDouble(),
        (window['height'] as num).toDouble(),
      );
    }
    final layout = LayoutState(
      drawerOpen: json['drawerOpen'] as bool? ?? false,
      sidePanelOpen: json['sidePanelOpen'] as bool? ?? true,
      sidePanelWidth: (json['sidePanelWidth'] as num?)?.toDouble(),
      logOpen: json['logOpen'] as bool? ?? true,
      logHeight: (json['logHeight'] as num?)?.toDouble() ?? Tokens.activityLogDefaultHeight,
    );
    return UiStateFile(layout: layout, windowBounds: bounds);
  }

  // Serialize the whole state
  static Map<String, Object?> _toJson(UiStateFile state) {
    // Window bounds only when known
    Map<String, Object?>? window;
    final bounds = state.windowBounds;
    if (bounds != null) {
      window = {'x': bounds.left, 'y': bounds.top, 'width': bounds.width, 'height': bounds.height};
    }
    final layout = state.layout;
    return {
      'version': 1,
      'window': window,
      'drawerOpen': layout.drawerOpen,
      'sidePanelOpen': layout.sidePanelOpen,
      'sidePanelWidth': layout.sidePanelWidth,
      'logOpen': layout.logOpen,
      'logHeight': layout.logHeight,
    };
  }
}

// Startup UI state, read before runApp and supplied by override in main()
final initialUiStateProvider = Provider<UiStateFile>(
  (ref) => throw UnimplementedError('initialUiStateProvider must be overridden in main()'),
);

// Store used by the layout controller, supplied by override in main()
final uiStateStoreProvider = Provider<UiStateStore>(
  (ref) => throw UnimplementedError('uiStateStoreProvider must be overridden in main()'),
);

// Owns the layout state and saves it (debounced) to ui_state.json
class LayoutController extends Notifier<LayoutState> {
  Rect? _windowBounds;
  Timer? _saveTimer;

  @override
  LayoutState build() {
    // Restore what was read at startup
    final initial = ref.read(initialUiStateProvider);
    _windowBounds = initial.windowBounds;
    // Drop a pending save when the provider is disposed
    ref.onDispose(() => _saveTimer?.cancel());
    return initial.layout;
  }

  // Last known window bounds (read by main at startup, not watched)
  Rect? get windowBounds => _windowBounds;

  // Open or close the settings drawer
  void toggleDrawer() {
    state = state.copyWith(drawerOpen: !state.drawerOpen);
    _scheduleSave();
  }

  // Open or close the drawer explicitly
  void setDrawerOpen(bool open) {
    // Already in that state
    if (state.drawerOpen == open) {
      return;
    }
    state = state.copyWith(drawerOpen: open);
    _scheduleSave();
  }

  // Open or close the side panel, reopening at its last width
  void toggleSidePanel() {
    state = state.copyWith(sidePanelOpen: !state.sidePanelOpen);
    _scheduleSave();
  }

  // Under 30 px the panel closes and keeps its last width; otherwise at least 250 px
  void setSidePanelWidth(double width) {
    // Too narrow: close, keep the remembered width
    if (width < Tokens.sidePanelCloseThreshold) {
      state = state.copyWith(sidePanelOpen: false);
    } else {
      // Wide enough: open, never below the minimum
      state = state.copyWith(
        sidePanelOpen: true,
        sidePanelWidth: max(width, Tokens.sidePanelMinWidth),
      );
    }
    _scheduleSave();
  }

  // Open or close the activity log
  void toggleLog() {
    state = state.copyWith(logOpen: !state.logOpen);
    _scheduleSave();
  }

  // Activity log height, never below the minimum
  void setLogHeight(double height) {
    state = state.copyWith(logHeight: max(height, Tokens.activityLogMinHeight));
    _scheduleSave();
  }

  // Window bounds reported by window_manager
  void setWindowBounds(Rect bounds) {
    _windowBounds = bounds;
    _scheduleSave();
  }

  // Debounced save: one write after the last change
  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(Tokens.autosaveDelay, () => saveNow());
  }

  // Write now, without waiting for the debounce
  Future<void> saveNow() {
    _saveTimer?.cancel();
    final store = ref.read(uiStateStoreProvider);
    return store.save(UiStateFile(layout: state, windowBounds: _windowBounds));
  }
}

final layoutProvider = NotifierProvider<LayoutController, LayoutState>(LayoutController.new);
