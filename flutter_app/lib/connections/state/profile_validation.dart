import '../model/connection_profile.dart';
import '../model/subscription.dart';

// Client IDs longer than this are refused by some brokers (MQTT 3.1.1)
const int maxRecommendedClientIdLength = 23;

// Errors of one profile; warnings are not part of isValid
class ProfileValidation {
  const ProfileValidation({this.hostError, this.portError});

  final String? hostError;
  final String? portError;

  // Connect is allowed only without errors
  bool get isValid => hostError == null && portError == null;
}

// Full check of the main settings (phase-1 §5.3)
ProfileValidation validateProfile(ConnectionProfile profile) {
  return ProfileValidation(
    hostError: validateHost(profile.host),
    portError: validatePort(profile.port),
  );
}

// Host is required; surrounding spaces are ignored
String? validateHost(String host) {
  // Empty host
  if (host.trim().isEmpty) {
    return 'Host is required.';
  }
  return null;
}

// Port must be between 1 and 65535
String? validatePort(int port) {
  // Out of range
  if (port < 1 || port > 65535) {
    return 'Port must be between 1 and 65535.';
  }
  return null;
}

// Topic must not be empty nor already subscribed
String? validateTopic(String topic, List<Subscription> existing) {
  final trimmed = topic.trim();

  // Empty topic
  if (trimmed.isEmpty) {
    return 'Topic is required.';
  }

  // Same topic already in the list
  for (final subscription in existing) {
    if (subscription.topic == trimmed) {
      return 'This topic is already subscribed.';
    }
  }
  return null;
}

// Warning (not an error) for long Client IDs
String? clientIdWarning(String? clientId) {
  // No client ID: random one is generated at connection
  if (clientId == null) {
    return null;
  }

  // Length within the recommended limit
  if (clientId.length <= maxRecommendedClientIdLength) {
    return null;
  }
  return 'Longer than $maxRecommendedClientIdLength characters: some brokers may refuse it.';
}

// Standard port of a protocol and TLS choice (1883 / 8883 / 80 / 443)
int standardPortFor(MqttProtocol protocol, bool tls) {
  // WebSocket
  if (protocol == MqttProtocol.ws) {
    if (tls) {
      return 443;
    }
    return 80;
  }

  // Standard MQTT
  if (tls) {
    return 8883;
  }
  return 1883;
}

// True when the port is one of the four standard ports
bool isStandardPort(int port) {
  return const {1883, 8883, 80, 443}.contains(port);
}

// Apply a protocol or TLS change: standard port only if the port is still standard,
// Basepath "ws" only if it is empty (phase-1 §5.3)
ConnectionProfile applyTransportChange(ConnectionProfile profile, {MqttProtocol? protocol, bool? tls}) {
  final nextProtocol = protocol ?? profile.protocol;
  final nextTls = tls ?? profile.tls;

  // Port follows the new transport when it was a standard port
  var port = profile.port;
  if (isStandardPort(port)) {
    port = standardPortFor(nextProtocol, nextTls);
  }

  // Basepath suggested for WebSocket when empty
  var basePath = profile.basePath;
  if (nextProtocol == MqttProtocol.ws && (basePath == null || basePath.isEmpty)) {
    basePath = 'ws';
  }
  return profile.copyWith(protocol: nextProtocol, tls: nextTls, port: port, basePath: basePath);
}
