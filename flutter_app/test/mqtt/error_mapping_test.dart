import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_client/mqtt_client.dart' as mqtt;
import 'package:mqtt_exploder/mqtt/worker/error_mapping.dart';
import 'package:mqtt_exploder/mqtt/worker/protocol.dart';

void main() {
  group('mapReturnCode', () {
    // Accepted and unspecified are not failures
    test('accepted and none specified map to null', () {
      expect(mapReturnCode(mqtt.MqttConnectReturnCode.connectionAccepted), isNull);
      expect(mapReturnCode(mqtt.MqttConnectReturnCode.noneSpecified), isNull);
    });

    // Credentials refused by the broker
    test('bad username or password maps to badCredentials', () {
      final error = mapReturnCode(mqtt.MqttConnectReturnCode.badUsernameOrPassword);
      expect(error?.code, ErrorCode.badCredentials);
      expect(error?.message, 'Bad username or password');
    });

    // Authenticated but refused
    test('not authorized maps to notAuthorized', () {
      final error = mapReturnCode(mqtt.MqttConnectReturnCode.notAuthorized);
      expect(error?.code, ErrorCode.notAuthorized);
    });

    // Remaining refusals are protocol errors
    test('identifier, version and unavailable refusals map to protocol', () {
      expect(mapReturnCode(mqtt.MqttConnectReturnCode.identifierRejected)?.code, ErrorCode.protocol);
      expect(mapReturnCode(mqtt.MqttConnectReturnCode.unacceptedProtocolVersion)?.code, ErrorCode.protocol);
      expect(mapReturnCode(mqtt.MqttConnectReturnCode.brokerUnavailable)?.code, ErrorCode.protocol);
    });
  });

  group('mapConnectionError', () {
    // Our own connect timeout
    test('TimeoutException maps to timeout with the 15 s wording', () {
      final error = mapConnectionError(TimeoutException('late'));
      expect(error.code, ErrorCode.timeout);
      expect(error.message, 'Broker did not respond within 15 s');
    });

    // DNS failure, macOS and Linux codes
    test('host lookup failure maps to hostNotFound', () {
      final error = mapConnectionError(
        SocketException('Failed host lookup', osError: OSError('nodename nor servname', 8)),
      );
      expect(error.code, ErrorCode.hostNotFound);
    });

    // Nothing listening: macOS errno 61
    test('connection refused maps to connectionRefused', () {
      final error = mapConnectionError(
        SocketException('refused', osError: OSError('Connection refused', 61)),
      );
      expect(error.code, ErrorCode.connectionRefused);
      expect(error.message, 'Connection refused (is the broker running on this port?)');
    });

    // TLS failure from the platform
    test('TLS exception maps to tlsHandshake with the reason', () {
      final error = mapConnectionError(const TlsException('CERTIFICATE_VERIFY_FAILED'));
      expect(error.code, ErrorCode.tlsHandshake);
      expect(error.message, 'TLS handshake failed: CERTIFICATE_VERIFY_FAILED');
    });

    // A CONNACK refusal wins over the exception text
    test('return code takes precedence over the exception', () {
      final error = mapConnectionError(
        Exception('NoConnectionException'),
        returnCode: mqtt.MqttConnectReturnCode.badUsernameOrPassword,
      );
      expect(error.code, ErrorCode.badCredentials);
    });

    // Anything else keeps the raw text for the detail line
    test('unknown error maps to unknown with raw detail', () {
      final error = mapConnectionError(StateError('boom'));
      expect(error.code, ErrorCode.unknown);
      expect(error.message, 'Connection failed');
      expect(error.detail, contains('boom'));
    });
  });
}
