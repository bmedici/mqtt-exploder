import 'dart:async';
import 'dart:io';

import 'package:mqtt_client/mqtt_client.dart' as mqtt;

import 'protocol.dart';

// Connect timeout of phase 1, covers TCP, TLS, WebSocket upgrade and CONNACK (phase-1 §6.2)
const int connectTimeoutSeconds = 15;

// Readable error for the UI and the activity log, technical detail kept apart (phase-1 §6.2)
class MappedError {
  const MappedError(this.code, this.message, {this.detail});

  final ErrorCode code;
  final String message;
  final String? detail;
}

// Map a CONNACK refusal to a readable error, null when accepted or no code was sent
MappedError? mapReturnCode(mqtt.MqttConnectReturnCode returnCode) {
  switch (returnCode) {
    // Not a refusal
    case mqtt.MqttConnectReturnCode.connectionAccepted:
    case mqtt.MqttConnectReturnCode.noneSpecified:
      return null;
    // Wrong credentials
    case mqtt.MqttConnectReturnCode.badUsernameOrPassword:
      return MappedError(ErrorCode.badCredentials, 'Bad username or password', detail: returnCode.name);
    // Authenticated but not allowed
    case mqtt.MqttConnectReturnCode.notAuthorized:
      return MappedError(ErrorCode.notAuthorized, 'Not authorized', detail: returnCode.name);
    // Protocol level refusals
    case mqtt.MqttConnectReturnCode.identifierRejected:
      return MappedError(ErrorCode.protocol, 'Client identifier rejected by the broker', detail: returnCode.name);
    case mqtt.MqttConnectReturnCode.unacceptedProtocolVersion:
      return MappedError(ErrorCode.protocol, 'Broker does not accept MQTT 3.1.1', detail: returnCode.name);
    case mqtt.MqttConnectReturnCode.brokerUnavailable:
      return MappedError(ErrorCode.protocol, 'Broker unavailable', detail: returnCode.name);
  }
}

// Map any connect failure to a readable error; the CONNACK code wins over the exception
MappedError mapConnectionError(Object error, {mqtt.MqttConnectReturnCode? returnCode}) {
  // Broker refusal first
  if (returnCode != null) {
    final refusal = mapReturnCode(returnCode);
    if (refusal != null) {
      return refusal;
    }
  }

  // Our own connect timeout
  if (error is TimeoutException) {
    return const MappedError(ErrorCode.timeout, 'Broker did not respond within $connectTimeoutSeconds s');
  }

  // Remaining cases are matched on the exception text too, mqtt_client wraps socket errors
  final text = error.toString();

  // TLS handshake or certificate failure
  if (_isTls(error, text)) {
    return MappedError(ErrorCode.tlsHandshake, 'TLS handshake failed: ${_tlsReason(error, text)}', detail: text);
  }

  // DNS resolution failure
  if (_isHostLookup(error, text)) {
    return MappedError(ErrorCode.hostNotFound, 'Host not found', detail: text);
  }

  // Nothing listening on the port
  if (_isRefused(error, text)) {
    return MappedError(
      ErrorCode.connectionRefused,
      'Connection refused (is the broker running on this port?)',
      detail: text,
    );
  }

  // Anything else: generic message, raw text in the detail
  return MappedError(ErrorCode.unknown, 'Connection failed', detail: text);
}

// Certificate, key or CA refused while building the security context, before any socket is opened
MappedError mapCertificateError(Object error) {
  final text = error.toString();
  return MappedError(ErrorCode.tlsHandshake, 'Certificate files rejected: ${_tlsReason(error, text)}', detail: text);
}

// TLS or certificate exception, possibly wrapped by mqtt_client
bool _isTls(Object error, String text) {
  if (error is TlsException) {
    return true;
  }
  if (error is HandshakeException) {
    return true;
  }
  return text.contains('HandshakeException') || text.contains('TlsException');
}

// Reason shown after "TLS handshake failed:"
String _tlsReason(Object error, String text) {
  // Dart TLS exceptions carry the reason in their message
  if (error is TlsException && error.message.isNotEmpty) {
    return error.message;
  }
  // Wrapped by mqtt_client: keep what follows the last "Error is "
  final index = text.lastIndexOf('Error is ');
  if (index >= 0) {
    return text.substring(index + 'Error is '.length);
  }
  return text;
}

// Host name lookup failure (macOS EAI_NONAME 8, Linux EAI_NONAME -2)
bool _isHostLookup(Object error, String text) {
  if (error is SocketException) {
    final code = error.osError?.errorCode;
    if (code == 8 || code == -2) {
      return true;
    }
  }
  return text.contains('Failed host lookup') || text.contains('nodename nor servname');
}

// Connection refused (macOS 61, Linux 111, Windows 10061)
bool _isRefused(Object error, String text) {
  if (error is SocketException) {
    final code = error.osError?.errorCode;
    if (code == 61 || code == 111 || code == 10061) {
      return true;
    }
  }
  return text.contains('Connection refused');
}
