import '../model/connection_profile.dart';
import '../state/profile_validation.dart';

// Fields read from a pasted connection URL
class ParsedConnectionUrl {
  const ParsedConnectionUrl({
    required this.protocol,
    required this.tls,
    required this.host,
    required this.port,
    this.username,
    this.password,
    this.path,
  });

  final MqttProtocol protocol;
  final bool tls;
  final String host;
  final int port;
  final String? username;
  final String? password;

  // WebSocket base path without the leading slash, null when absent
  final String? path;
}

// Transport behind each accepted scheme
const Map<String, ({MqttProtocol protocol, bool tls})> _schemes = {
  'mqtt': (protocol: MqttProtocol.mqtt, tls: false),
  'tcp': (protocol: MqttProtocol.mqtt, tls: false),
  'mqtts': (protocol: MqttProtocol.mqtt, tls: true),
  'ssl': (protocol: MqttProtocol.mqtt, tls: true),
  'ws': (protocol: MqttProtocol.ws, tls: false),
  'wss': (protocol: MqttProtocol.ws, tls: true),
};

// Host name, IPv4 or IPv6 address (without brackets)
final RegExp _hostPattern = RegExp(r'^[A-Za-z0-9._\-:]+$');

// Parse a pasted URL such as mqtt://user:pass@host:1883/path; null when not usable
ParsedConnectionUrl? parseConnectionUrl(String input) {
  final text = input.trim();

  // Empty input
  if (text.isEmpty) {
    return null;
  }

  // Spaces inside the text: not a URL
  if (text.contains(RegExp(r'\s'))) {
    return null;
  }

  // No scheme: plain host[:port] is MQTT
  var candidate = text;
  if (!text.contains('://')) {
    candidate = 'mqtt://$text';
  }
  final uri = Uri.tryParse(candidate);

  // Unparsable
  if (uri == null) {
    return null;
  }

  // Unknown scheme
  final transport = _schemes[uri.scheme];
  if (transport == null) {
    return null;
  }

  // Host is required and must look like a host name or address
  final host = uri.host;
  if (!_hostPattern.hasMatch(host)) {
    return null;
  }

  // Explicit port, or the standard one of the transport
  var port = standardPortFor(transport.protocol, transport.tls);
  if (uri.hasPort) {
    port = uri.port;
  }

  // Port out of range
  if (port < 1 || port > 65535) {
    return null;
  }
  final credentials = _credentials(uri.userInfo);
  final path = _basePath(uri.path);
  return ParsedConnectionUrl(
    protocol: transport.protocol,
    tls: transport.tls,
    host: host,
    port: port,
    username: credentials.username,
    password: credentials.password,
    path: path,
  );
}

// User and password from "user:password", each optional
({String? username, String? password}) _credentials(String userInfo) {
  // No credentials in the URL
  if (userInfo.isEmpty) {
    return (username: null, password: null);
  }
  final colon = userInfo.indexOf(':');

  // User only
  if (colon < 0) {
    return (username: _orNull(_decode(userInfo)), password: null);
  }
  final user = _decode(userInfo.substring(0, colon));
  final password = _decode(userInfo.substring(colon + 1));
  return (username: _orNull(user), password: _orNull(password));
}

// Path without surrounding slashes, null when empty
String? _basePath(String rawPath) {
  final trimmed = rawPath.replaceAll(RegExp(r'^/+|/+$'), '');
  return _orNull(_decode(trimmed));
}

// Percent-decoding, raw text kept when the escape is malformed
String _decode(String raw) {
  try {
    return Uri.decodeComponent(raw);
  } on Object {
    return raw;
  }
}

// Empty text means absent value
String? _orNull(String value) {
  // Empty text
  if (value.isEmpty) {
    return null;
  }
  return value;
}
