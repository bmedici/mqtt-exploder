import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../shell/activity_log.dart';
import '../../theme/tokens.dart';
import '../data/connection_repository.dart';
import '../model/connection_profile.dart';

// Profiles list and selection shown by the connection dialog
class ConnectionsState {
  const ConnectionsState({
    this.profiles = const [],
    this.selectedId,
    this.loaded = false,
    this.loadWarning,
  });

  final List<ConnectionProfile> profiles;
  final String? selectedId;
  final bool loaded;

  // Message shown when the previous profiles file was unreadable
  final String? loadWarning;

  // Selected profile, null when none
  ConnectionProfile? get selected {
    for (final profile in profiles) {
      if (profile.id == selectedId) {
        return profile;
      }
    }
    return null;
  }

  ConnectionsState copyWith({
    List<ConnectionProfile>? profiles,
    String? selectedId,
    bool? loaded,
    String? loadWarning,
    bool clearLoadWarning = false,
  }) {
    // Clear the warning explicitly
    var warning = loadWarning ?? this.loadWarning;
    if (clearLoadWarning) {
      warning = null;
    }
    return ConnectionsState(
      profiles: profiles ?? this.profiles,
      selectedId: selectedId ?? this.selectedId,
      loaded: loaded ?? this.loaded,
      loadWarning: warning,
    );
  }
}

// Owns the profiles list, the selection and the automatic saving (phase-1 §5, §7)
class ConnectionsController extends Notifier<ConnectionsState> {
  static const _uuid = Uuid();

  Timer? _saveTimer;
  bool _dirty = false;
  final Set<String> _dirtyIds = {};
  String? _lastUsedId;

  // Writes are queued so two saves never run at the same time
  Future<void> _queue = Future.value();

  @override
  ConnectionsState build() {
    ref.onDispose(() {
      _saveTimer?.cancel();
    });
    return const ConnectionsState();
  }

  ConnectionRepository get _repository => ref.read(connectionRepositoryProvider);

  ActivityLog get _log => ref.read(activityLogProvider.notifier);

  // Read the file once at startup
  Future<void> load() async {
    // Already loaded
    if (state.loaded) {
      return;
    }
    final result = await _repository.load();
    var profiles = result.profiles;
    String? selectedId = result.lastUsedId;

    // Never leave the list empty
    if (profiles.isEmpty) {
      profiles = [_buildProfile()];
      _dirty = true;
    }

    // Last used profile when it still exists, else the first one
    if (!profiles.any((p) => p.id == selectedId)) {
      selectedId = profiles.first.id;
    }
    _lastUsedId = result.lastUsedId;

    // Warning when the previous file was recovered from backup
    String? warning;
    if (result.backupName != null) {
      warning = 'Profiles file unreadable, backed up to ${result.backupName}';
      _log.warning(warning);
    }
    state = ConnectionsState(
      profiles: profiles,
      selectedId: selectedId,
      loaded: true,
      loadWarning: warning,
    );
    if (_dirty) {
      await _save();
    }
  }

  // Select a profile from the list
  void select(String id) {
    // Unknown id
    if (!state.profiles.any((p) => p.id == id)) {
      return;
    }
    state = state.copyWith(selectedId: id);
  }

  // Next profile in list order, stays on the last one
  void selectNext() {
    _moveSelection(1);
  }

  // Previous profile in list order, stays on the first one
  void selectPrevious() {
    _moveSelection(-1);
  }

  // New empty profile, selected; saved with the next write
  ConnectionProfile create() {
    final profile = _buildProfile();
    state = state.copyWith(
      profiles: [...state.profiles, profile],
      selectedId: profile.id,
    );
    _log.info('Profile created');
    _markDirty(profile.id);
    return profile;
  }

  // Replace a profile; saved 500 ms after the last change
  void update(ConnectionProfile profile) {
    final index = state.profiles.indexWhere((p) => p.id == profile.id);

    // Unknown profile
    if (index < 0) {
      return;
    }
    final next = [...state.profiles];
    next[index] = profile;
    state = state.copyWith(profiles: next);
    _markDirty(profile.id);
    _scheduleSave();
  }

  // Remove a profile and its secrets; selects the neighbour, creates an empty one if none left
  Future<void> delete(String id) async {
    final index = state.profiles.indexWhere((p) => p.id == id);

    // Unknown profile
    if (index < 0) {
      return;
    }
    final removed = state.profiles[index];
    final next = [...state.profiles]..removeAt(index);

    // Selection moves to the neighbour when the selected profile goes away
    var selectedId = state.selectedId;
    if (selectedId == id) {
      selectedId = _neighbourId(next, index);
    }
    if (next.isEmpty) {
      final empty = _buildProfile();
      next.add(empty);
      selectedId = empty.id;
      _log.info('Profile created');
    }
    state = state.copyWith(profiles: next, selectedId: selectedId);
    _log.info('Profile deleted: ${removed.displayName}');

    // Secrets leave with the profile
    _dirtyIds.remove(id);
    if (_lastUsedId == id) {
      _lastUsedId = null;
    }
    await _repository.deleteSecrets(id);
    await _save();
  }

  // Remember the profile used for a connection; it is selected at next launch
  Future<void> markUsed(String id) async {
    _lastUsedId = id;
    _dirty = true;
    await _save();
  }

  // Write pending changes now (called when the application closes)
  Future<void> flush() async {
    _saveTimer?.cancel();
    _saveTimer = null;
    await _save();
  }

  // Id of the profile that takes the place of removed index
  String _neighbourId(List<ConnectionProfile> list, int removedIndex) {
    // Nothing left
    if (list.isEmpty) {
      return '';
    }

    // Same position, or the previous one when the last item was removed
    if (removedIndex < list.length) {
      return list[removedIndex].id;
    }
    return list[list.length - 1].id;
  }

  // Move the selection by step, clamped to the list
  void _moveSelection(int step) {
    final profiles = state.profiles;
    final index = profiles.indexWhere((p) => p.id == state.selectedId);

    // No valid selection: select the first one
    if (index < 0) {
      if (profiles.isNotEmpty) {
        state = state.copyWith(selectedId: profiles.first.id);
      }
      return;
    }
    var target = index + step;

    // Keep inside the list
    if (target < 0) {
      target = 0;
    }
    if (target >= profiles.length) {
      target = profiles.length - 1;
    }
    state = state.copyWith(selectedId: profiles[target].id);
  }

  ConnectionProfile _buildProfile() {
    return ConnectionProfile(id: _uuid.v4());
  }

  void _markDirty(String id) {
    _dirty = true;
    _dirtyIds.add(id);
  }

  void _scheduleSave() {
    _saveTimer?.cancel();
    _saveTimer = Timer(Tokens.autosaveDelay, () {
      _save();
    });
  }

  // Queue one write after the previous ones
  Future<void> _save() {
    _queue = _queue.then((_) => _writeNow());
    return _queue;
  }

  // Write the current state when something changed; never throws
  Future<void> _writeNow() async {
    _saveTimer?.cancel();
    _saveTimer = null;

    // Nothing to write
    if (!_dirty) {
      return;
    }
    _dirty = false;
    final profiles = state.profiles;
    final ids = {..._dirtyIds};
    _dirtyIds.clear();
    try {
      await _repository.save(profiles, lastUsedId: _lastUsedId);
    } on Object catch (error) {
      _dirty = true;
      _dirtyIds.addAll(ids);
      _log.error('Profiles could not be saved', detail: '$error');
      return;
    }
    for (final profile in profiles) {
      if (ids.contains(profile.id)) {
        _log.info('Profile saved: ${profile.displayName}');
      }
    }
  }
}

final connectionsControllerProvider = NotifierProvider<ConnectionsController, ConnectionsState>(
  ConnectionsController.new,
);
