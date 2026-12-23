import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../model/certificate_file.dart';
import '../model/connection_profile.dart';
import 'secret_store.dart';

// Result of reading connections.json
class LoadedConnections {
  const LoadedConnections({required this.profiles, this.lastUsedId, this.backupName});

  final List<ConnectionProfile> profiles;

  // Profile to select at launch; null on first launch
  final String? lastUsedId;

  // Name of the backup file when the previous file was unreadable
  final String? backupName;
}

// Reads and writes connections.json in the application support directory (phase-1 §7)
class ConnectionRepository {
  ConnectionRepository({
    required this.secrets,
    Future<Directory> Function()? directoryProvider,
    DateTime Function()? clock,
    String Function()? newId,
  })  : _directoryProvider = directoryProvider ?? getApplicationSupportDirectory,
        _clock = clock ?? DateTime.now,
        _newId = newId ?? _uuidV4;

  static const fileName = 'connections.json';
  static const formatVersion = 1;

  final SecretStore secrets;
  final Future<Directory> Function() _directoryProvider;
  final DateTime Function() _clock;
  final String Function() _newId;

  static String _uuidV4() => const Uuid().v4();

  // Read the file; first launch gives the default profiles, unreadable file is backed up
  Future<LoadedConnections> load() async {
    final file = await _file();

    // First launch: no file yet
    if (!await file.exists()) {
      final defaults = ConnectionProfile.defaults(_newId);
      await save(defaults);
      return LoadedConnections(profiles: defaults);
    }

    // Corrupt or unknown format: back up and recreate defaults
    try {
      return await _readFile(file);
    } on Object {
      final backupName = await _backup(file);
      final defaults = ConnectionProfile.defaults(_newId);
      await save(defaults);
      return LoadedConnections(profiles: defaults, backupName: backupName);
    }
  }

  // Write all profiles, secrets included according to the store, atomically
  Future<void> save(List<ConnectionProfile> profiles, {String? lastUsedId}) async {
    final file = await _file();
    final rawProfiles = <Map<String, dynamic>>[];

    // Secrets go to the store first, then into the file when the store embeds them
    for (final profile in profiles) {
      final raw = await _profileToMap(profile);
      rawProfiles.add(raw);
    }
    final payload = {
      'version': formatVersion,
      'lastUsedId': lastUsedId,
      'profiles': rawProfiles,
    };
    await _writeAtomic(file, const JsonEncoder.withIndent('  ').convert(payload));
  }

  // Remove the secrets of a deleted profile
  Future<void> deleteSecrets(String profileId) => secrets.deleteAll(profileId);

  // Parse the file and resolve secrets through the store
  Future<LoadedConnections> _readFile(File file) async {
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Root is not an object');
    }
    if (decoded['version'] != formatVersion) {
      throw FormatException('Unsupported version ${decoded['version']}');
    }
    final rawList = decoded['profiles'];
    if (rawList is! List<dynamic>) {
      throw const FormatException('Missing profiles list');
    }
    final profiles = <ConnectionProfile>[];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) {
        throw const FormatException('Profile is not an object');
      }
      profiles.add(await _profileFromMap(item));
    }
    return LoadedConnections(
      profiles: profiles,
      lastUsedId: decoded['lastUsedId'] as String?,
    );
  }

  // Profile without secrets, then password and client key from the store
  Future<ConnectionProfile> _profileFromMap(Map<String, dynamic> raw) async {
    final profile = ConnectionProfile.fromJson(raw);
    final id = profile.id;

    // Migrate secrets found in the file into the store
    final filePassword = raw['password'] as String?;
    if (filePassword != null) {
      await secrets.write(passwordKey(id), filePassword);
    }
    final rawClientKey = raw['clientKey'];
    if (rawClientKey is Map<String, dynamic>) {
      await secrets.write(clientKeyKey(id), jsonEncode(rawClientKey));
    }

    // Read the secrets back from the store
    final password = await secrets.read(passwordKey(id));
    final clientKeyText = await secrets.read(clientKeyKey(id));
    CertificateFile? clientKey;
    if (clientKeyText != null) {
      clientKey = CertificateFile.fromJsonOrNull(jsonDecode(clientKeyText));
    }
    return profile.copyWith(password: password, clientKey: clientKey);
  }

  // Profile serialized for the file; secrets are written to the store, and embedded when required
  Future<Map<String, dynamic>> _profileToMap(ConnectionProfile profile) async {
    final id = profile.id;
    await secrets.write(passwordKey(id), profile.password);
    final clientKey = profile.clientKey;
    String? clientKeyText;
    if (clientKey != null) {
      clientKeyText = jsonEncode(clientKey.toJson());
    }
    await secrets.write(clientKeyKey(id), clientKeyText);

    final map = profile.toJson();
    if (secrets.embedsInProfileFile) {
      map['password'] = profile.password;
      map['clientKey'] = clientKey?.toJson();
    }
    return map;
  }

  // Move an unreadable file aside, never overwriting an earlier backup
  Future<String> _backup(File file) async {
    final dir = file.parent;
    final stamp = _stamp(_clock());
    var name = '$fileName.bak-$stamp';
    var counter = 2;
    while (await File('${dir.path}/$name').exists()) {
      name = '$fileName.bak-$stamp-$counter';
      counter++;
    }
    await file.rename('${dir.path}/$name');
    return name;
  }

  // Temp file, restricted rights, then rename over the target
  Future<void> _writeAtomic(File target, String content) async {
    final tmp = File('${target.path}.tmp');
    await tmp.create(recursive: true);
    await _restrictToOwner(tmp);
    await tmp.writeAsString(content, flush: true);
    await tmp.rename(target.path);
  }

  // Rights 0600 (owner only). dart:io cannot set permissions, so chmod runs on the
  // temp file before any content is written. Windows has no POSIX mode: skipped there.
  Future<void> _restrictToOwner(File file) async {
    // Windows: no POSIX mode
    if (Platform.isWindows) {
      return;
    }
    final result = await Process.run('/bin/chmod', ['600', file.path]);
    if (result.exitCode != 0) {
      throw FileSystemException('chmod 600 failed: ${result.stderr}', file.path);
    }
  }

  Future<File> _file() async {
    final dir = await _directoryProvider();
    await dir.create(recursive: true);
    return File('${dir.path}/$fileName');
  }

  // yyyyMMdd-HHmmss
  static String _stamp(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';
  }
}

// Repository used by the controller (override in tests)
final connectionRepositoryProvider = Provider<ConnectionRepository>((ref) {
  return ConnectionRepository(secrets: ref.watch(secretStoreProvider));
});
