import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

// Largest decoded size accepted, against decompression bombs
const int decodedBytesMax = 16 * 1024 * 1024;

// Largest text parsed as JSON to classify it
const int _jsonParseBytesMax = 512 * 1024;

// Encodings and compressions a payload can be decoded from
enum PayloadFormat {
  gzip('gz', 'gzip'),
  bzip2('bz2', 'bzip2'),
  zlib('zz', 'zlib'),
  deflate('defl', 'raw deflate'),
  xz('xz', 'xz'),
  base64('b64', 'base64'),
  hex('hex', 'hex');

  const PayloadFormat(this.badge, this.label);

  // Short tag shown on the tree line
  final String badge;

  // Name shown in menus and details
  final String label;

  // Format stored under this name, null when unknown
  static PayloadFormat? byName(String? name) {
    for (final f in values) {
      if (f.name == name) {
        return f;
      }
    }
    return null;
  }
}

// What the decoded bytes look like
enum PayloadKind { empty, json, text, binary }

// How the format was chosen
enum DetectionSource { rule, signature }

// Regex on the last topic segment selecting a format, e.g. `\.gz$` → gzip
class DecodeRule {
  const DecodeRule(this.pattern, this.format);

  final String pattern;
  final PayloadFormat format;

  // Compiled pattern, null when the regex is invalid
  RegExp? get regExp {
    // Empty pattern matches nothing
    if (pattern.isEmpty) {
      return null;
    }
    try {
      return RegExp(pattern);
    } on FormatException {
      return null;
    }
  }

  Map<String, Object?> toJson() => {'pattern': pattern, 'format': format.name};

  // Rule read from JSON, null when malformed
  static DecodeRule? fromJson(Object? json) {
    // Not an object
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final pattern = json['pattern'];
    final format = PayloadFormat.byName(json['format'] as String?);
    if (pattern is! String || format == null) {
      return null;
    }
    return DecodeRule(pattern, format);
  }

  @override
  bool operator ==(Object other) => other is DecodeRule && other.pattern == pattern && other.format == format;

  @override
  int get hashCode => Object.hash(pattern, format);
}

// Rules offered on first launch
const List<DecodeRule> defaultDecodeRules = [
  DecodeRule(r'\.(gz|gzip)$', PayloadFormat.gzip),
  DecodeRule(r'\.(bz|bz2|bzip|bzip2)$', PayloadFormat.bzip2),
  DecodeRule(r'\.(zz|zlib)$', PayloadFormat.zlib),
  DecodeRule(r'\.xz$', PayloadFormat.xz),
  DecodeRule(r'\.b64$', PayloadFormat.base64),
];

// A payload with its decoded form and how it was obtained
class DecodedPayload {
  const DecodedPayload({
    required this.raw,
    required this.bytes,
    required this.kind,
    this.format,
    this.source,
    this.rulePattern,
    this.error,
    this.text,
    this.json,
  });

  // Bytes as received
  final Uint8List raw;

  // Bytes after decoding; the raw bytes when nothing was decoded
  final Uint8List bytes;
  final PayloadKind kind;

  // Format applied or attempted, null for a plain payload
  final PayloadFormat? format;
  final DetectionSource? source;

  // Rule that selected the format
  final String? rulePattern;

  // Why decoding failed; the bytes are then the raw ones
  final String? error;

  // Decoded bytes as text, null for binary
  final String? text;

  // Parsed value for a JSON payload
  final Object? json;

  // Decoded without error
  bool get isDecoded => format != null && error == null;
}

// Decodes payloads with the user's rules, then by signature
class PayloadDecoder {
  PayloadDecoder({List<DecodeRule> rules = defaultDecodeRules, this.detectSignatures = true, this.generation = 0})
    : _rules = [
        for (final rule in rules)
          if (rule.regExp case final regExp?) (regExp, rule),
      ];

  final List<(RegExp, DecodeRule)> _rules;

  // Recognize gzip, bzip2 and xz by their magic bytes when no rule matches
  final bool detectSignatures;

  // Changes with the settings, so cached results can be dropped
  final int generation;

  // Decode the payload of a topic
  DecodedPayload decode(String topic, Uint8List raw) {
    // Empty payload: nothing to decode
    if (raw.isEmpty) {
      return DecodedPayload(raw: raw, bytes: raw, kind: PayloadKind.empty);
    }

    // First rule matching the last topic segment
    final segment = topic.substring(topic.lastIndexOf('/') + 1);
    for (final (regExp, rule) in _rules) {
      if (regExp.hasMatch(segment)) {
        return _apply(raw, rule.format, DetectionSource.rule, rule.pattern);
      }
    }

    // No rule: magic bytes
    if (detectSignatures) {
      final sniffed = sniffFormat(raw);
      if (sniffed != null) {
        return _apply(raw, sniffed, DetectionSource.signature, null);
      }
    }

    // Plain payload
    return _classify(raw, raw, null, null, null, null);
  }

  // Run one format, falling back to the raw bytes on failure
  DecodedPayload _apply(Uint8List raw, PayloadFormat format, DetectionSource source, String? pattern) {
    try {
      final bytes = decodeBytes(format, raw);
      return _classify(raw, bytes, format, source, pattern, null);
    } catch (e) {
      // Not in that format after all: show the bytes as received
      return _classify(raw, raw, format, source, pattern, _describe(e));
    }
  }

  // Sort the bytes into JSON, text or binary
  DecodedPayload _classify(
    Uint8List raw,
    Uint8List bytes,
    PayloadFormat? format,
    DetectionSource? source,
    String? pattern,
    String? error,
  ) {
    // Common fields of every result
    DecodedPayload result(PayloadKind kind, {String? text, Object? json}) {
      return DecodedPayload(
        raw: raw,
        bytes: bytes,
        kind: kind,
        format: format,
        source: source,
        rulePattern: pattern,
        error: error,
        text: text,
        json: json,
      );
    }

    // Empty after decoding
    if (bytes.isEmpty) {
      return result(PayloadKind.empty, text: '');
    }

    // Binary: invalid UTF-8 or control characters other than whitespace
    final text = textOf(bytes);
    if (text == null) {
      return result(PayloadKind.binary);
    }

    // JSON when it parses
    if (bytes.length <= _jsonParseBytesMax && looksLikeJson(text)) {
      try {
        return result(PayloadKind.json, text: text, json: jsonDecode(text));
      } on FormatException {
        // Plain text that only starts like JSON
      }
    }
    return result(PayloadKind.text, text: text);
  }
}

// Decode bytes in one format; throws when they are not in it
Uint8List decodeBytes(PayloadFormat format, Uint8List raw) {
  switch (format) {
    case PayloadFormat.gzip:
      return GZipDecoder().decodeBytes(raw, verify: true, throwOnError: true, maxOutputSize: decodedBytesMax);
    case PayloadFormat.bzip2:
      return BZip2Decoder().decodeBytes(raw, verify: true, throwOnError: true, maxOutputSize: decodedBytesMax);
    case PayloadFormat.zlib:
      return ZLibDecoder().decodeBytes(raw, verify: true, throwOnError: true, maxOutputSize: decodedBytesMax);
    case PayloadFormat.deflate:
      return ZLibDecoder().decodeBytes(raw, raw: true, throwOnError: true, maxOutputSize: decodedBytesMax);
    case PayloadFormat.xz:
      return XZDecoder().decodeBytes(raw, verify: true, throwOnError: true, maxOutputSize: decodedBytesMax);
    case PayloadFormat.base64:
      return _decodeBase64(raw);
    case PayloadFormat.hex:
      return _decodeHex(raw);
  }
}

// Format announced by the first bytes, null when none is recognized
PayloadFormat? sniffFormat(Uint8List raw) {
  // gzip: 1f 8b
  if (raw.length >= 2 && raw[0] == 0x1f && raw[1] == 0x8b) {
    return PayloadFormat.gzip;
  }

  // bzip2: "BZh" then the block size digit
  if (raw.length >= 4 && raw[0] == 0x42 && raw[1] == 0x5a && raw[2] == 0x68 && raw[3] >= 0x31 && raw[3] <= 0x39) {
    return PayloadFormat.bzip2;
  }

  // xz: fd "7zXZ" 00
  const xzMagic = [0xfd, 0x37, 0x7a, 0x58, 0x5a, 0x00];
  if (raw.length >= xzMagic.length) {
    var match = true;
    for (var i = 0; i < xzMagic.length; i++) {
      if (raw[i] != xzMagic[i]) {
        match = false;
        break;
      }
    }
    if (match) {
      return PayloadFormat.xz;
    }
  }
  return null;
}

// Bytes as text, null when they are not readable UTF-8
String? textOf(Uint8List bytes) {
  // Control characters other than tab, line feed, carriage return mean binary
  for (final b in bytes) {
    if (b < 0x20 && b != 0x09 && b != 0x0a && b != 0x0d) {
      return null;
    }
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    return null;
  }
}

// Cheap check before trying a full JSON parse
bool looksLikeJson(String text) {
  final trimmed = text.trimLeft();
  // Empty text
  if (trimmed.isEmpty) {
    return false;
  }
  final first = trimmed.codeUnitAt(0);
  const starts = '{["-0123456789tfn';
  return starts.codeUnits.contains(first);
}

// Standard or URL-safe base64, whitespace ignored
Uint8List _decodeBase64(Uint8List raw) {
  final text = ascii.decode(raw).replaceAll(_whitespace, '');
  return base64.decode(base64.normalize(text));
}

// Hex digits, optional 0x prefix, whitespace ignored
Uint8List _decodeHex(Uint8List raw) {
  var text = ascii.decode(raw).replaceAll(_whitespace, '');
  if (text.startsWith('0x') || text.startsWith('0X')) {
    text = text.substring(2);
  }
  // Two digits per byte
  if (text.isEmpty || text.length.isOdd) {
    throw const FormatException('odd number of hex digits');
  }
  // Hex digits only
  if (!_hexDigits.hasMatch(text)) {
    throw const FormatException('not hex digits');
  }
  final out = Uint8List(text.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(text.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

final RegExp _whitespace = RegExp(r'\s+');

final RegExp _hexDigits = RegExp(r'^[0-9a-fA-F]+$');

// Short error text for the details panel
String _describe(Object error) {
  if (error is FormatException) {
    return error.message;
  }
  return error.toString();
}
