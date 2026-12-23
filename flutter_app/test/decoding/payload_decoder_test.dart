import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/decoding/payload_decoder.dart';
import 'package:mqtt_exploder/decoding/payload_text.dart';
import 'package:mqtt_exploder/settings/preferences.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

const String _json = '{"speed":42}';

void main() {
  final decoder = PayloadDecoder();

  group('rules', () {
    test('gzip on a .gz topic', () {
      final raw = Uint8List.fromList(gzip.encode(utf8.encode(_json)));
      final d = decoder.decode('hub/fleet/config.gz', raw);
      expect(d.format, PayloadFormat.gzip);
      expect(d.source, DetectionSource.rule);
      expect(d.rulePattern, r'\.(gz|gzip)$');
      expect(d.isDecoded, isTrue);
      expect(d.kind, PayloadKind.json);
      expect(d.json, {'speed': 42});
      expect(d.raw.length, raw.length);
    });

    test('bzip2 on .bz and .bz2 topics', () {
      final raw = BZip2Encoder().encodeBytes(utf8.encode(_json));
      for (final topic in ['a/b.bz', 'a/b.bz2', 'a/b.bzip2']) {
        final d = decoder.decode(topic, raw);
        expect(d.format, PayloadFormat.bzip2, reason: topic);
        expect(d.text, _json, reason: topic);
      }
    });

    test('zlib, xz and base64', () {
      final zlibRaw = Uint8List.fromList(zlib.encode(utf8.encode('z')));
      expect(decoder.decode('x.zlib', zlibRaw).text, 'z');
      final xzRaw = XZEncoder().encodeBytes(utf8.encode('x'));
      expect(decoder.decode('x.xz', xzRaw).text, 'x');
      expect(decoder.decode('x.b64', _bytes(base64.encode(utf8.encode('b')))).text, 'b');
    });

    test('only the last topic segment is matched', () {
      final raw = Uint8List.fromList(gzip.encode(utf8.encode('v')));
      final d = PayloadDecoder(detectSignatures: false).decode('dir.gz/value', raw);
      expect(d.format, isNull);
      expect(d.kind, PayloadKind.binary);
    });

    test('the first matching rule wins', () {
      final d = PayloadDecoder(
        rules: const [DecodeRule(r'\.dat$', PayloadFormat.hex), DecodeRule(r'\.dat$', PayloadFormat.base64)],
      ).decode('t.dat', _bytes('68 69'));
      expect(d.format, PayloadFormat.hex);
      expect(d.text, 'hi');
    });

    test('an invalid regex is skipped', () {
      final d = PayloadDecoder(
        rules: const [DecodeRule('(', PayloadFormat.hex), DecodeRule(r'x$', PayloadFormat.hex)],
      ).decode('x', _bytes('6869'));
      expect(d.rulePattern, r'x$');
    });

    test('a failed decode keeps the raw bytes and reports the error', () {
      final d = decoder.decode('t.gz', _bytes('not gzip'));
      expect(d.format, PayloadFormat.gzip);
      expect(d.isDecoded, isFalse);
      expect(d.error, isNotNull);
      expect(d.text, 'not gzip');
    });
  });

  group('signatures', () {
    test('gzip, bzip2 and xz are recognized without a rule', () {
      final plain = utf8.encode('s');
      expect(decoder.decode('t', Uint8List.fromList(gzip.encode(plain))).format, PayloadFormat.gzip);
      expect(decoder.decode('t', BZip2Encoder().encodeBytes(plain)).format, PayloadFormat.bzip2);
      expect(decoder.decode('t', XZEncoder().encodeBytes(plain)).format, PayloadFormat.xz);
      expect(decoder.decode('t', Uint8List.fromList(gzip.encode(plain))).source, DetectionSource.signature);
    });

    test('can be turned off', () {
      final raw = Uint8List.fromList(gzip.encode(utf8.encode('s')));
      expect(PayloadDecoder(detectSignatures: false).decode('t', raw).format, isNull);
    });

    test('text starting like bzip2 needs the block size digit', () {
      expect(decoder.decode('t', _bytes('BZh!')).format, isNull);
    });
  });

  group('kinds', () {
    test('JSON, text, binary and empty', () {
      expect(decoder.decode('t', _bytes('[1]')).kind, PayloadKind.json);
      expect(decoder.decode('t', _bytes('{broken')).kind, PayloadKind.text);
      expect(decoder.decode('t', Uint8List.fromList([0, 1, 2])).kind, PayloadKind.binary);
      expect(decoder.decode('t', Uint8List(0)).kind, PayloadKind.empty);
    });
  });

  group('text', () {
    test('hex dump lines', () {
      final dump = hexDump(_bytes('ABCDEFGHIJKLMNOPQ'), maxBytes: 1024);
      final lines = dump.trimRight().split('\n');
      expect(lines.length, 2);
      expect(lines.first, startsWith('00000000  41 42 43 44 45 46 47 48  49 4a'));
      expect(lines.first, endsWith('|ABCDEFGHIJKLMNOP|'));
      expect(lines.last, startsWith('00000010  51 '));
    });

    test('decoded JSON is pretty printed', () {
      final text = decodedTextOf(decoder.decode('t', _bytes(_json)), maxBytes: 1024);
      expect(text, '{\n  "speed": 42\n}');
    });

    test('sizes', () {
      expect(formatSize(512), '512 B');
      expect(formatSize(2048), '2.0 KB');
      expect(formatSize(3 * 1024 * 1024), '3.0 MB');
    });
  });

  group('preferences', () {
    test('round trip through JSON', () {
      const prefs = Preferences(
        autoExpandLevel: 2,
        detectSignatures: false,
        decodeRules: [DecodeRule(r'\.bz$', PayloadFormat.bzip2)],
      );
      final back = Preferences.fromJson(jsonDecode(jsonEncode(prefs.toJson())) as Map<String, dynamic>);
      expect(back.autoExpandLevel, 2);
      expect(back.detectSignatures, isFalse);
      expect(back.decodeRules, prefs.decodeRules);
    });

    test('defaults for missing or malformed values', () {
      final back = Preferences.fromJson({
        'autoExpandLevel': 9,
        'decodeRules': [
          {'pattern': 'x', 'format': 'nope'},
          {'pattern': 'y', 'format': 'hex'},
        ],
      });
      expect(back.autoExpandLevel, autoExpandLevelMax);
      expect(back.detectSignatures, isTrue);
      expect(back.decodeRules, [const DecodeRule('y', PayloadFormat.hex)]);
      expect(Preferences.fromJson({}).decodeRules, defaultDecodeRules);
    });

    test('defaults include gzip and bzip2 rules', () {
      final formats = defaultDecodeRules.map((r) => r.format);
      expect(formats, containsAll([PayloadFormat.gzip, PayloadFormat.bzip2]));
    });
  });
}
