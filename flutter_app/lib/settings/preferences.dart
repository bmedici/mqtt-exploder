import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import '../decoding/payload_decoder.dart';
import '../theme/tokens.dart';

// Deepest level the tree can open by itself
const int autoExpandLevelMax = 2;

// History clean-up, first step: messages older than this are removed
enum HistoryMaxAge {
  day('1 day', Duration(days: 1)),
  week('1 week', Duration(days: 7)),
  month('1 month', Duration(days: 30));

  const HistoryMaxAge(this.label, this.duration);

  final String label;
  final Duration duration;

  // Value saved under this name; null when unknown
  static HistoryMaxAge? byName(Object? name) {
    for (final value in values) {
      if (value.name == name) {
        return value;
      }
    }
    return null;
  }
}

// History clean-up, second step: beyond this many messages over all topics, the oldest are removed
enum HistoryMaxMessages {
  thousand('1,000 messages', 1000),
  tenThousand('10,000 messages', 10000),
  million('1,000,000 messages', 1000000);

  const HistoryMaxMessages(this.label, this.count);

  final String label;
  final int count;

  // Value saved under this name; null when unknown
  static HistoryMaxMessages? byName(Object? name) {
    for (final value in values) {
      if (value.name == name) {
        return value;
      }
    }
    return null;
  }
}

// User settings, remembered between launches
class Preferences {
  const Preferences({
    this.autoExpandLevel = 0,
    this.detectSignatures = true,
    this.decodeRules = defaultDecodeRules,
    this.historyMaxAge = HistoryMaxAge.week,
    this.historyMaxMessages = HistoryMaxMessages.million,
  });

  // Nodes at this depth or above open by itself: 0 the root only, 1 its children too, 2 one more level
  final int autoExpandLevel;

  // Recognize gzip, bzip2 and xz by their first bytes when no rule matches
  final bool detectSignatures;

  // Rules on the last topic segment, first match wins
  final List<DecodeRule> decodeRules;

  // Stored messages clean-up: by age first, then by count
  final HistoryMaxAge historyMaxAge;
  final HistoryMaxMessages historyMaxMessages;

  // Copy with some fields replaced
  Preferences copyWith({
    int? autoExpandLevel,
    bool? detectSignatures,
    List<DecodeRule>? decodeRules,
    HistoryMaxAge? historyMaxAge,
    HistoryMaxMessages? historyMaxMessages,
  }) {
    return Preferences(
      autoExpandLevel: autoExpandLevel ?? this.autoExpandLevel,
      detectSignatures: detectSignatures ?? this.detectSignatures,
      decodeRules: decodeRules ?? this.decodeRules,
      historyMaxAge: historyMaxAge ?? this.historyMaxAge,
      historyMaxMessages: historyMaxMessages ?? this.historyMaxMessages,
    );
  }

  Map<String, Object?> toJson() => {
    'version': 1,
    'autoExpandLevel': autoExpandLevel,
    'detectSignatures': detectSignatures,
    'decodeRules': [for (final rule in decodeRules) rule.toJson()],
    'historyMaxAge': historyMaxAge.name,
    'historyMaxMessages': historyMaxMessages.name,
  };

  // Settings read from JSON; defaults for what is missing or malformed
  static Preferences fromJson(Map<String, dynamic> json) {
    // Level kept inside the offered range
    var level = (json['autoExpandLevel'] as num?)?.toInt() ?? 0;
    if (level < 0) {
      level = 0;
    } else if (level > autoExpandLevelMax) {
      level = autoExpandLevelMax;
    }

    // Rules, skipping malformed entries; defaults when the key is absent
    var rules = defaultDecodeRules;
    final stored = json['decodeRules'];
    if (stored is List) {
      rules = [
        for (final entry in stored) ?DecodeRule.fromJson(entry),
      ];
    }
    return Preferences(
      autoExpandLevel: level,
      detectSignatures: json['detectSignatures'] as bool? ?? true,
      decodeRules: rules,
      historyMaxAge: HistoryMaxAge.byName(json['historyMaxAge']) ?? HistoryMaxAge.week,
      historyMaxMessages: HistoryMaxMessages.byName(json['historyMaxMessages']) ?? HistoryMaxMessages.million,
    );
  }
}

// Reads and writes preferences.json; writes are atomic (temp file, then rename)
class PreferencesStore {
  PreferencesStore(this.path);

  final String path;

  // Chain of pending writes, so two saves never interleave
  Future<void> _queue = Future<void>.value();

  // Store in the application support folder
  static Future<PreferencesStore> open() async {
    final dir = await getApplicationSupportDirectory();
    // Folder must exist before the first write
    await dir.create(recursive: true);
    return PreferencesStore('${dir.path}${Platform.pathSeparator}preferences.json');
  }

  // Read the file; defaults when missing or unreadable
  Future<Preferences> load() async {
    final file = File(path);
    // First launch: no file yet
    if (!await file.exists()) {
      return const Preferences();
    }
    try {
      return Preferences.fromJson(jsonDecode(await file.readAsString()) as Map<String, dynamic>);
    } catch (e) {
      // Unreadable file: start from defaults
      debugPrint('preferences.json unreadable, using defaults: $e');
      return const Preferences();
    }
  }

  // Queue an atomic write
  Future<void> save(Preferences preferences) {
    _queue = _queue.then((_) => _write(preferences));
    return _queue;
  }

  // Temp file, then rename over the target
  Future<void> _write(Preferences preferences) async {
    final tmp = File('$path.tmp');
    try {
      await tmp.writeAsString(const JsonEncoder.withIndent('  ').convert(preferences.toJson()), flush: true);
      await tmp.rename(path);
    } catch (e) {
      // Saving is best effort: the app keeps running
      debugPrint('preferences.json not saved: $e');
    }
  }
}

// Startup preferences, read before runApp and supplied by override in main()
final initialPreferencesProvider = Provider<Preferences>((ref) => const Preferences());

// Store, supplied by override in main(); null keeps the preferences in memory only
final preferencesStoreProvider = Provider<PreferencesStore?>((ref) => null);

// Owns the preferences and saves them (debounced) to preferences.json
class PreferencesController extends Notifier<Preferences> {
  PreferencesStore? _store;
  Timer? _saveTimer;

  @override
  Preferences build() {
    _store = ref.read(preferencesStoreProvider);
    // Write a pending change before the provider goes away
    ref.onDispose(() {
      if (_saveTimer?.isActive ?? false) {
        _saveTimer!.cancel();
        _store?.save(state);
      }
    });
    return ref.read(initialPreferencesProvider);
  }

  // Auto-expand depth, 0 to autoExpandLevelMax
  void setAutoExpandLevel(int level) {
    _update(state.copyWith(autoExpandLevel: level));
  }

  // Signature detection on or off
  void setDetectSignatures(bool value) {
    _update(state.copyWith(detectSignatures: value));
  }

  // Replace the whole rule list, in priority order
  void setRules(List<DecodeRule> rules) {
    _update(state.copyWith(decodeRules: List.unmodifiable(rules)));
  }

  // History clean-up age limit
  void setHistoryMaxAge(HistoryMaxAge value) {
    _update(state.copyWith(historyMaxAge: value));
  }

  // History clean-up count limit
  void setHistoryMaxMessages(HistoryMaxMessages value) {
    _update(state.copyWith(historyMaxMessages: value));
  }

  // Back to the rules offered on first launch
  void resetRules() {
    _update(state.copyWith(decodeRules: defaultDecodeRules));
  }

  // Apply, then save after the last change
  void _update(Preferences next) {
    state = next;
    _saveTimer?.cancel();
    _saveTimer = Timer(Tokens.autosaveDelay, () => _store?.save(state));
  }
}

final preferencesProvider = NotifierProvider<PreferencesController, Preferences>(PreferencesController.new);
