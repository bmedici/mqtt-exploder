import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/connections/model/connection_profile.dart';
import 'package:mqtt_exploder/connections/model/connection_url.dart';

void main() {
  group('schemes', () {
    test('mqtt:// is plain MQTT on port 1883', () {
      final parsed = parseConnectionUrl('mqtt://broker.local');
      expect(parsed, isNotNull);
      expect(parsed!.protocol, MqttProtocol.mqtt);
      expect(parsed.tls, isFalse);
      expect(parsed.host, 'broker.local');
      expect(parsed.port, 1883);
      expect(parsed.path, isNull);
    });

    test('mqtts:// is MQTT over TLS on port 8883', () {
      final parsed = parseConnectionUrl('mqtts://broker.local');
      expect(parsed!.protocol, MqttProtocol.mqtt);
      expect(parsed.tls, isTrue);
      expect(parsed.port, 8883);
    });

    test('tcp:// and ssl:// are accepted as aliases', () {
      expect(parseConnectionUrl('tcp://h')!.tls, isFalse);
      expect(parseConnectionUrl('ssl://h')!.tls, isTrue);
      expect(parseConnectionUrl('ssl://h')!.port, 8883);
    });

    test('ws:// with a path keeps the path without slashes', () {
      final parsed = parseConnectionUrl('ws://broker.local:9001/mqtt/');
      expect(parsed!.protocol, MqttProtocol.ws);
      expect(parsed.tls, isFalse);
      expect(parsed.port, 9001);
      expect(parsed.path, 'mqtt');
    });

    test('ws:// without port uses 80', () {
      final parsed = parseConnectionUrl('ws://broker.local');
      expect(parsed!.port, 80);
      expect(parsed.path, isNull);
    });

    test('wss:// without port uses 443', () {
      final parsed = parseConnectionUrl('wss://broker.example.com/ws');
      expect(parsed!.protocol, MqttProtocol.ws);
      expect(parsed.tls, isTrue);
      expect(parsed.port, 443);
      expect(parsed.path, 'ws');
    });

    test('a lone slash is no path', () {
      expect(parseConnectionUrl('wss://h/')!.path, isNull);
    });
  });

  group('credentials', () {
    test('user only', () {
      final parsed = parseConnectionUrl('mqtt://user@host:1883');
      expect(parsed!.username, 'user');
      expect(parsed.password, isNull);
    });

    test('user and password, password may contain colons', () {
      final parsed = parseConnectionUrl('mqtt://user:pa:ss@host');
      expect(parsed!.username, 'user');
      expect(parsed.password, 'pa:ss');
    });

    test('percent-encoded credentials are decoded', () {
      final parsed = parseConnectionUrl('mqtt://me:p%40ss@host');
      expect(parsed!.password, 'p@ss');
    });

    test('no credentials gives nulls', () {
      final parsed = parseConnectionUrl('mqtt://host');
      expect(parsed!.username, isNull);
      expect(parsed.password, isNull);
    });
  });

  group('missing scheme', () {
    test('host:1883 is read as mqtt', () {
      final parsed = parseConnectionUrl('host:1883');
      expect(parsed!.protocol, MqttProtocol.mqtt);
      expect(parsed.tls, isFalse);
      expect(parsed.host, 'host');
      expect(parsed.port, 1883);
    });

    test('bare host and user@host are read as mqtt', () {
      expect(parseConnectionUrl('10.0.0.5')!.host, '10.0.0.5');
      expect(parseConnectionUrl('user@host')!.username, 'user');
    });

    test('surrounding spaces are ignored', () {
      expect(parseConnectionUrl('  host:1883  ')!.host, 'host');
    });
  });

  group('rejected input', () {
    test('empty or blank text', () {
      expect(parseConnectionUrl(''), isNull);
      expect(parseConnectionUrl('   '), isNull);
    });

    test('unknown scheme', () {
      expect(parseConnectionUrl('http://example.com'), isNull);
      expect(parseConnectionUrl('ftp://host'), isNull);
    });

    test('no host', () {
      expect(parseConnectionUrl('mqtt://'), isNull);
      expect(parseConnectionUrl('mqtt://:1883'), isNull);
    });

    test('port out of range or not a number', () {
      expect(parseConnectionUrl('mqtt://host:70000'), isNull);
      expect(parseConnectionUrl('mqtt://host:abc'), isNull);
    });

    test('text with spaces is not a URL', () {
      expect(parseConnectionUrl('not a url at all'), isNull);
    });
  });
}
