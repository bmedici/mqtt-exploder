import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/connections/model/connection_profile.dart';
import 'package:mqtt_exploder/connections/model/subscription.dart';
import 'package:mqtt_exploder/connections/state/profile_validation.dart';

void main() {
  group('host and port', () {
    test('host is required, spaces ignored', () {
      expect(validateHost(''), isNotNull);
      expect(validateHost('   '), isNotNull);
      expect(validateHost(' broker.local '), isNull);
    });

    test('port must be between 1 and 65535', () {
      expect(validatePort(0), isNotNull);
      expect(validatePort(1), isNull);
      expect(validatePort(65535), isNull);
      expect(validatePort(70000), isNotNull);
    });

    test('validateProfile reports host and port errors and blocks connect', () {
      final bad = validateProfile(const ConnectionProfile(id: 'x', host: '', port: 70000));
      expect(bad.hostError, isNotNull);
      expect(bad.portError, isNotNull);
      expect(bad.isValid, isFalse);

      final good = validateProfile(const ConnectionProfile(id: 'x', host: 'h', port: 1883));
      expect(good.isValid, isTrue);
    });
  });

  group('topics', () {
    const existing = [Subscription(topic: '#'), Subscription(topic: 'sensors/+')];

    test('empty topic is refused', () {
      expect(validateTopic('', existing), isNotNull);
      expect(validateTopic('   ', existing), isNotNull);
    });

    test('duplicate topic is refused, trimmed', () {
      expect(validateTopic('#', existing), isNotNull);
      expect(validateTopic('  sensors/+ ', existing), isNotNull);
    });

    test('new topic is accepted', () {
      expect(validateTopic('home/#', existing), isNull);
    });
  });

  group('client id', () {
    test('longer than 23 characters gives a warning', () {
      expect(clientIdWarning('a' * 23), isNull);
      expect(clientIdWarning('a' * 24), isNotNull);
      expect(clientIdWarning(null), isNull);
    });
  });

  group('transport changes', () {
    test('standard ports per protocol and TLS', () {
      expect(standardPortFor(MqttProtocol.mqtt, false), 1883);
      expect(standardPortFor(MqttProtocol.mqtt, true), 8883);
      expect(standardPortFor(MqttProtocol.ws, false), 80);
      expect(standardPortFor(MqttProtocol.ws, true), 443);
    });

    test('port follows the transport only when it was a standard port', () {
      final standard = applyTransportChange(const ConnectionProfile(id: 'x', port: 1883), tls: true);
      expect(standard.port, 8883);

      final custom = applyTransportChange(const ConnectionProfile(id: 'x', port: 1884), tls: true);
      expect(custom.port, 1884);
    });

    test('ws suggests basepath "ws" only when basepath is empty', () {
      final empty = applyTransportChange(const ConnectionProfile(id: 'x'), protocol: MqttProtocol.ws);
      expect(empty.basePath, 'ws');
      expect(empty.port, 80);

      final kept = applyTransportChange(
        const ConnectionProfile(id: 'x', basePath: 'mqtt'),
        protocol: MqttProtocol.ws,
      );
      expect(kept.basePath, 'mqtt');
    });
  });
}
