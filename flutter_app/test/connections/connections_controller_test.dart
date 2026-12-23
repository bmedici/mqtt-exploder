import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/connections/data/connection_repository.dart';
import 'package:mqtt_exploder/connections/data/secret_store.dart';
import 'package:mqtt_exploder/connections/state/connections_controller.dart';
import 'package:mqtt_exploder/theme/tokens.dart';

void main() {
  late Directory dir;
  late ProviderContainer container;

  // Container whose repository writes into a temp directory
  ProviderContainer makeContainer() {
    return ProviderContainer(
      overrides: [
        connectionRepositoryProvider.overrideWith((ref) {
          return ConnectionRepository(
            secrets: FileSecretStore(),
            directoryProvider: () async => dir,
          );
        }),
      ],
    );
  }

  // Parsed content of connections.json
  Map<String, dynamic> fileContent() {
    return jsonDecode(File('${dir.path}/connections.json').readAsStringSync()) as Map<String, dynamic>;
  }

  ConnectionsController controller() => container.read(connectionsControllerProvider.notifier);

  ConnectionsState stateNow() => container.read(connectionsControllerProvider);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('mqtt_exploder_ctrl_');
    container = makeContainer();
  });

  tearDown(() {
    container.dispose();
    dir.deleteSync(recursive: true);
  });

  test('load on first launch selects the first default profile', () async {
    await controller().load();

    expect(stateNow().loaded, isTrue);
    expect(stateNow().profiles.length, 2);
    expect(stateNow().selected!.id, stateNow().profiles.first.id);
    expect(stateNow().loadWarning, isNull);
  });

  test('load selects lastUsedId when it exists', () async {
    await controller().load();
    final second = stateNow().profiles[1];
    await controller().markUsed(second.id);

    final fresh = makeContainer();
    addTearDown(fresh.dispose);
    await fresh.read(connectionsControllerProvider.notifier).load();

    expect(fresh.read(connectionsControllerProvider).selectedId, second.id);
  });

  test('update is saved only 500 ms after the last change', () async {
    await controller().load();
    final profile = stateNow().selected!;

    controller().update(profile.copyWith(host: 'first.local'));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    controller().update(profile.copyWith(host: 'second.local'));

    // Still pending: nothing new on disk yet
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(stateNow().selected!.host, 'second.local');
    expect(jsonEncode(fileContent()), isNot(contains('second.local')));

    // Debounce elapsed
    await Future<void>.delayed(Tokens.autosaveDelay + const Duration(milliseconds: 200));
    expect(jsonEncode(fileContent()), contains('second.local'));
    expect(jsonEncode(fileContent()), isNot(contains('first.local')));
  });

  test('flush writes pending changes immediately', () async {
    await controller().load();
    final profile = stateNow().selected!;

    controller().update(profile.copyWith(name: 'renamed'));
    await controller().flush();

    expect(jsonEncode(fileContent()), contains('renamed'));
  });

  test('create selects a new empty profile', () async {
    await controller().load();
    final created = controller().create();

    expect(stateNow().profiles.length, 3);
    expect(stateNow().selectedId, created.id);
    expect(created.name, 'new connection');
    expect(created.subscriptions, isEmpty);
    expect(created.host, isEmpty);
  });

  test('select ignores unknown ids; next and previous stay inside the list', () async {
    await controller().load();
    final ids = stateNow().profiles.map((p) => p.id).toList();

    controller().select('unknown');
    expect(stateNow().selectedId, ids.first);

    controller().selectPrevious();
    expect(stateNow().selectedId, ids.first);

    controller().selectNext();
    expect(stateNow().selectedId, ids[1]);

    controller().selectNext();
    expect(stateNow().selectedId, ids[1]);
  });

  test('delete selects the neighbour and removes the file entry', () async {
    await controller().load();
    controller().create();
    final ids = stateNow().profiles.map((p) => p.id).toList();

    await controller().delete(ids[1]);

    expect(stateNow().profiles.map((p) => p.id), [ids[0], ids[2]]);
    expect(stateNow().selectedId, ids[2]);
    final stored = (fileContent()['profiles'] as List<dynamic>).map((p) => (p as Map)['id']).toList();
    expect(stored, [ids[0], ids[2]]);
  });

  test('deleting the last profile creates an empty one', () async {
    await controller().load();
    final ids = stateNow().profiles.map((p) => p.id).toList();
    for (final id in ids) {
      await controller().delete(id);
    }

    expect(stateNow().profiles.length, 1);
    expect(stateNow().profiles.single.host, isEmpty);
    expect(stateNow().selectedId, stateNow().profiles.single.id);
  });

  test('changes survive a restart', () async {
    await controller().load();
    final profile = stateNow().selected!;
    controller().update(profile.copyWith(host: 'kept.local', port: 8883));
    await controller().flush();

    final fresh = makeContainer();
    addTearDown(fresh.dispose);
    await fresh.read(connectionsControllerProvider.notifier).load();

    final restored = fresh.read(connectionsControllerProvider).profiles.firstWhere((p) => p.id == profile.id);
    expect(restored.host, 'kept.local');
    expect(restored.port, 8883);
  });
}
