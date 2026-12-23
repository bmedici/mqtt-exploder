import 'certificate_file.dart';
import 'subscription.dart';

// Transport chosen in the profile; TLS is a separate switch
enum MqttProtocol { mqtt, ws }

// Sentinel used by copyWith to tell "not given" from "set to null"
const Object _unset = Object();

// Saved connection profile (phase-1 §5 and §7)
class ConnectionProfile {
  const ConnectionProfile({
    required this.id,
    this.name = 'new connection',
    this.protocol = MqttProtocol.mqtt,
    this.host = '',
    this.port = 1883,
    this.basePath,
    this.username,
    this.password,
    this.tls = false,
    this.validateCertificate = true,
    this.clientId,
    this.subscriptions = const [],
    this.caCertificate,
    this.clientCertificate,
    this.clientKey,
  });

  final String id;
  final String name;
  final MqttProtocol protocol;
  final String host;
  final int port;
  final String? basePath;
  final String? username;
  final String? password;
  final bool tls;
  final bool validateCertificate;
  final String? clientId;
  final List<Subscription> subscriptions;
  final CertificateFile? caCertificate;
  final CertificateFile? clientCertificate;
  final CertificateFile? clientKey;

  // Name shown in lists ("mqtt broker" when empty)
  String get displayName {
    if (name.trim().isEmpty) {
      return 'mqtt broker';
    }
    return name;
  }

  // URL scheme including TLS variant
  String get scheme {
    if (protocol == MqttProtocol.ws) {
      if (tls) {
        return 'wss';
      }
      return 'ws';
    }
    if (tls) {
      return 'mqtts';
    }
    return 'mqtt';
  }

  // Full URL shown in headers, status bar and log
  String get url {
    final buffer = StringBuffer('$scheme://$host:$port/');
    if (protocol == MqttProtocol.ws && basePath != null) {
      buffer.write(basePath);
    }
    return buffer.toString();
  }

  ConnectionProfile copyWith({
    String? name,
    MqttProtocol? protocol,
    String? host,
    int? port,
    Object? basePath = _unset,
    Object? username = _unset,
    Object? password = _unset,
    bool? tls,
    bool? validateCertificate,
    Object? clientId = _unset,
    List<Subscription>? subscriptions,
    Object? caCertificate = _unset,
    Object? clientCertificate = _unset,
    Object? clientKey = _unset,
  }) {
    return ConnectionProfile(
      id: id,
      name: name ?? this.name,
      protocol: protocol ?? this.protocol,
      host: host ?? this.host,
      port: port ?? this.port,
      basePath: _pick<String>(basePath, this.basePath),
      username: _pick<String>(username, this.username),
      password: _pick<String>(password, this.password),
      tls: tls ?? this.tls,
      validateCertificate: validateCertificate ?? this.validateCertificate,
      clientId: _pick<String>(clientId, this.clientId),
      subscriptions: subscriptions ?? this.subscriptions,
      caCertificate: _pick<CertificateFile>(caCertificate, this.caCertificate),
      clientCertificate: _pick<CertificateFile>(clientCertificate, this.clientCertificate),
      clientKey: _pick<CertificateFile>(clientKey, this.clientKey),
    );
  }

  static T? _pick<T>(Object? given, T? current) {
    // Keep current value when the argument was not given
    if (identical(given, _unset)) {
      return current;
    }
    return given as T?;
  }

  // Serialization without secrets (password and client key go through SecretStore)
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'protocol': protocol.name,
        'host': host,
        'port': port,
        'basePath': basePath,
        'username': username,
        'tls': tls,
        'validateCertificate': validateCertificate,
        'clientId': clientId,
        'subscriptions': subscriptions.map((s) => s.toJson()).toList(),
        'caCertificate': caCertificate?.toJson(),
        'clientCertificate': clientCertificate?.toJson(),
      };

  // Deserialization without secrets; the repository fills them from SecretStore
  factory ConnectionProfile.fromJson(Map<String, dynamic> json) {
    var protocol = MqttProtocol.mqtt;
    if (json['protocol'] == 'ws') {
      protocol = MqttProtocol.ws;
    }
    final subs = (json['subscriptions'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(Subscription.fromJson)
        .toList();
    return ConnectionProfile(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      protocol: protocol,
      host: json['host'] as String? ?? '',
      port: json['port'] as int? ?? 1883,
      basePath: json['basePath'] as String?,
      username: json['username'] as String?,
      tls: json['tls'] as bool? ?? false,
      validateCertificate: json['validateCertificate'] as bool? ?? true,
      clientId: json['clientId'] as String?,
      subscriptions: subs,
      caCertificate: CertificateFile.fromJsonOrNull(json['caCertificate']),
      clientCertificate: CertificateFile.fromJsonOrNull(json['clientCertificate']),
    );
  }

  // Profile created on the very first launch (phase-1 §5.2)
  static List<ConnectionProfile> defaults(String Function() newId) {
    const subs = [Subscription(topic: '#'), Subscription(topic: r'$SYS/#')];
    return [
      ConnectionProfile(
        id: newId(),
        name: 'test.mosquitto.org',
        host: 'test.mosquitto.org',
        subscriptions: subs,
      ),
    ];
  }
}
