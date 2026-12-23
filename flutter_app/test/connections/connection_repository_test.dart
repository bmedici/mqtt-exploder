import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/connections/data/connection_repository.dart';
import 'package:mqtt_exploder/connections/data/secret_store.dart';
import 'package:mqtt_exploder/connections/model/certificate_file.dart';
import 'package:mqtt_exploder/connections/model/connection_profile.dart';
import 'package:mqtt_exploder/connections/model/subscription.dart';

void main() {
  late Directory dir;
  late FileSecretStore secrets;
  late ConnectionRepository repository;
  var counter = 0;

  // Fresh temp directory and repository for each test
  setUp(() {
    dir = Directory.systemTemp.createTempSync('mqtt_exploder_repo_');
    secrets = FileSecretStore();
    counter = 0;
    repository = ConnectionRepository(
      secrets: secrets,
      directoryProvider: () async => dir,
      clock: () => DateTime(2026, 12, 23, 9, 5, 7),
      newId: () => 'id${counter++}',
    );
  });

  tearDown(() {
    dir.deleteSync(recursive: true);
  });

  File fileOf(String name) => File('${dir.path}/$name');

  test('first launch creates the default profiles and the file', () async {
    final loaded = await repository.load();

    expect(loaded.profiles.length, 2);
    expect(loaded.lastUsedId, isNull);
    expect(loaded.backupName, isNull);
    expect(fileOf('connections.json').existsSync(), isTrue);
  });

  test('save then load keeps profiles, secrets and lastUsedId', () async {
    final profile = ConnectionProfile(
      id: 'p1',
      name: 'Garage',
      host: 'broker.local',
      password: 'pw',
      subscriptions: const [Subscription(topic: 'home/#', qos: 1)],
      clientKey: CertificateFile(name: 'k.key', bytes: Uint8List.fromList(utf8.encode('-----BEGIN PRIVATE KEY-----'))),
      caCertificate: CertificateFile(name: 'ca.pem', bytes: Uint8List.fromList(utf8.encode('-----BEGIN CERTIFICATE-----'))),
    );
    await repository.save([profile], lastUsedId: 'p1');

    final loaded = await ConnectionRepository(
      secrets: FileSecretStore(),
      directoryProvider: () async => dir,
    ).load();

    expect(loaded.lastUsedId, 'p1');
    expect(loaded.profiles.length, 1);
    final restored = loaded.profiles.single;
    expect(restored.name, 'Garage');
    expect(restored.host, 'broker.local');
    expect(restored.password, 'pw');
    expect(restored.clientKey!.name, 'k.key');
    expect(restored.clientKey!.bytes, profile.clientKey!.bytes);
    expect(restored.caCertificate!.bytes, profile.caCertificate!.bytes);
    expect(restored.subscriptions.single, const Subscription(topic: 'home/#', qos: 1));
  });

  test('secrets are embedded in the profile object of the file', () async {
    await repository.save([ConnectionProfile(id: 'p1', password: 'pw')]);

    final json = jsonDecode(fileOf('connections.json').readAsStringSync()) as Map<String, dynamic>;
    final raw = (json['profiles'] as List<dynamic>).single as Map<String, dynamic>;
    expect(raw['password'], 'pw');
    expect(raw.containsKey('clientKey'), isTrue);
    expect(json['version'], 1);
  });

  test('file is written with mode 0600 and no temp file is left', () async {
    await repository.save([ConnectionProfile(id: 'p1')]);

    final mode = FileStat.statSync(fileOf('connections.json').path).mode & 511;
    expect(mode, 384); // 0600
    expect(fileOf('connections.json.tmp').existsSync(), isFalse);
  });

  test('unreadable file is backed up and defaults are recreated', () async {
    fileOf('connections.json').writeAsStringSync('{ not json');

    final loaded = await repository.load();

    expect(loaded.backupName, 'connections.json.bak-20261223-090507');
    expect(fileOf(loaded.backupName!).readAsStringSync(), '{ not json');
    expect(loaded.profiles.length, 2);
    expect(fileOf('connections.json').existsSync(), isTrue);
  });

  test('file with a wrong structure is treated as unreadable', () async {
    fileOf('connections.json').writeAsStringSync(jsonEncode({'version': 1, 'profiles': 'nope'}));

    final loaded = await repository.load();

    expect(loaded.backupName, isNotNull);
    expect(loaded.profiles.length, 2);
  });

  test('a second backup never overwrites the first one', () async {
    fileOf('connections.json.bak-20261223-090507').writeAsStringSync('older');
    fileOf('connections.json').writeAsStringSync('broken');

    final loaded = await repository.load();

    expect(loaded.backupName, 'connections.json.bak-20261223-090507-2');
    expect(fileOf('connections.json.bak-20261223-090507').readAsStringSync(), 'older');
  });

  test('deleteSecrets removes the password and client key of one profile', () async {
    await repository.save([
      ConnectionProfile(id: 'p1', password: 'a'),
      ConnectionProfile(id: 'p2', password: 'b'),
    ]);

    await repository.deleteSecrets('p1');

    expect(await secrets.read(passwordKey('p1')), isNull);
    expect(await secrets.read(passwordKey('p2')), 'b');
  });
}
