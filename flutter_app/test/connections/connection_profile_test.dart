import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/connections/model/certificate_file.dart';
import 'package:mqtt_exploder/connections/model/connection_profile.dart';
import 'package:mqtt_exploder/connections/model/subscription.dart';

void main() {
  // Profile with every field set, certificates included
  ConnectionProfile sample() {
    return ConnectionProfile(
      id: 'abc',
      name: 'Garage',
      protocol: MqttProtocol.ws,
      host: 'broker.example.com',
      port: 8081,
      basePath: 'mqtt',
      username: 'bruno',
      password: 'secret',
      tls: true,
      validateCertificate: false,
      clientId: 'mqtt-exploder-0a1b2c3d',
      subscriptions: const [Subscription(topic: '#'), Subscription(topic: r'$SYS/#', qos: 2)],
      caCertificate: CertificateFile(name: 'ca.crt', bytes: Uint8List.fromList(utf8.encode('-----BEGIN CERTIFICATE-----'))),
      clientCertificate: CertificateFile(name: 'client.der', bytes: Uint8List.fromList([0x30, 0x82, 0x01, 0x00])),
      clientKey: CertificateFile(name: 'client.key', bytes: Uint8List.fromList([1, 2, 3])),
    );
  }

  group('ConnectionProfile JSON', () {
    test('round-trips without secrets and keeps certificates', () {
      final original = sample();
      final json = jsonDecode(jsonEncode(original.toJson())) as Map<String, dynamic>;
      final restored = ConnectionProfile.fromJson(json);

      expect(restored.id, 'abc');
      expect(restored.name, 'Garage');
      expect(restored.protocol, MqttProtocol.ws);
      expect(restored.host, 'broker.example.com');
      expect(restored.port, 8081);
      expect(restored.basePath, 'mqtt');
      expect(restored.username, 'bruno');
      expect(restored.tls, isTrue);
      expect(restored.validateCertificate, isFalse);
      expect(restored.clientId, 'mqtt-exploder-0a1b2c3d');
      expect(restored.subscriptions, original.subscriptions);
      expect(restored.caCertificate!.name, 'ca.crt');
      expect(restored.caCertificate!.bytes, original.caCertificate!.bytes);
      expect(restored.clientCertificate!.bytes, original.clientCertificate!.bytes);
    });

    test('never writes password or client key', () {
      final json = sample().toJson();
      expect(json.containsKey('password'), isFalse);
      expect(json.containsKey('clientKey'), isFalse);
      expect(ConnectionProfile.fromJson(json).password, isNull);
      expect(ConnectionProfile.fromJson(json).clientKey, isNull);
    });

    test('missing optional fields take defaults', () {
      final profile = ConnectionProfile.fromJson({'id': 'x'});
      expect(profile.name, '');
      expect(profile.protocol, MqttProtocol.mqtt);
      expect(profile.port, 1883);
      expect(profile.validateCertificate, isTrue);
      expect(profile.subscriptions, isEmpty);
      expect(profile.caCertificate, isNull);
    });

    test('certificate file round-trips binary content', () {
      final cert = CertificateFile(name: 'c.der', bytes: Uint8List.fromList([0, 255, 128, 7]));
      final restored = CertificateFile.fromJson(jsonDecode(jsonEncode(cert.toJson())) as Map<String, dynamic>);
      expect(restored.name, 'c.der');
      expect(restored.bytes, [0, 255, 128, 7]);
      expect(restored.isPem, isFalse);
    });

    test('detects PEM content', () {
      final pem = CertificateFile(name: 'a.pem', bytes: Uint8List.fromList(utf8.encode('-----BEGIN CERTIFICATE-----\nAAA')));
      expect(pem.isPem, isTrue);
    });
  });

  group('ConnectionProfile helpers', () {
    test('url includes TLS scheme and basepath only for ws', () {
      expect(sample().url, 'wss://broker.example.com:8081/mqtt');
      expect(sample().copyWith(protocol: MqttProtocol.mqtt).url, 'mqtts://broker.example.com:8081/');
    });

    test('copyWith clears nullable fields when given null', () {
      final cleared = sample().copyWith(username: null, clientKey: null, caCertificate: null);
      expect(cleared.username, isNull);
      expect(cleared.clientKey, isNull);
      expect(cleared.caCertificate, isNull);
      expect(cleared.password, 'secret');
    });

    test('displayName falls back when name is blank', () {
      expect(const ConnectionProfile(id: 'x', name: '  ').displayName, 'mqtt broker');
    });

    test('defaults give the first-launch broker with # and \$SYS/#', () {
      var n = 0;
      final defaults = ConnectionProfile.defaults(() => 'id${n++}');
      expect(defaults.map((p) => p.host), ['test.mosquitto.org']);
      expect(defaults.first.subscriptions.map((s) => s.topic), ['#', r'$SYS/#']);
    });
  });
}
