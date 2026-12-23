import 'package:flutter_riverpod/flutter_riverpod.dart';

// Storage for secrets (password, client key). Phase 1 keeps them in connections.json
// through FileSecretStore; phase 5 adds a Keychain-backed store behind the same interface.
abstract interface class SecretStore {
  // Value stored under key, null when absent
  Future<String?> read(String key);

  // Store value under key; null removes the entry
  Future<void> write(String key, String? value);

  // Remove every secret of one profile
  Future<void> deleteAll(String profileId);

  // True when the repository must also embed secrets in connections.json
  bool get embedsInProfileFile;
}

// Key of the password of one profile
String passwordKey(String profileId) => 'profile/$profileId/password';

// Key of the client key (JSON of CertificateFile) of one profile
String clientKeyKey(String profileId) => 'profile/$profileId/clientKey';

// Phase 1 store: values are held in memory and written by the repository into connections.json
class FileSecretStore implements SecretStore {
  final Map<String, String> _values = {};

  @override
  bool get embedsInProfileFile => true;

  @override
  Future<String?> read(String key) async {
    return _values[key];
  }

  @override
  Future<void> write(String key, String? value) async {
    // Null removes the entry
    if (value == null) {
      _values.remove(key);
      return;
    }
    _values[key] = value;
  }

  @override
  Future<void> deleteAll(String profileId) async {
    // Keys are prefixed by profile/<id>/
    final prefix = 'profile/$profileId/';
    _values.removeWhere((key, _) => key.startsWith(prefix));
  }
}

// Secret store used by the repository (override in tests or for phase 5)
final secretStoreProvider = Provider<SecretStore>((ref) => FileSecretStore());
