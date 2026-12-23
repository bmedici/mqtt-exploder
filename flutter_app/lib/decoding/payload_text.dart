import 'dart:convert';
import 'dart:typed_data';

import 'payload_decoder.dart';

// Bytes of payload looked at for the preview (spec 03-tree §9.4)
const int _previewBytesMax = 20000;

// Characters of preview shown before the ellipsis (spec 03-tree §9.4)
const int _previewCharsMax = 400;

// Bytes shown in the preview of a binary payload
const int _previewHexBytes = 48;

// One-line value for the tree: JSON re-spaced, text as is, binary as hex (spec 03-tree §9.4)
String previewOf(DecodedPayload payload) {
  var text = '';
  switch (payload.kind) {
    case PayloadKind.empty:
      return '';
    case PayloadKind.binary:
      return _hexPreview(payload.bytes);
    case PayloadKind.json:
      text = const JsonEncoder.withIndent('  ').convert(payload.json);
    case PayloadKind.text:
      text = payload.text ?? '';
  }

  // Long text: only its start matters
  if (text.length > _previewBytesMax) {
    text = text.substring(0, _previewBytesMax);
  }

  // One line: newlines and their indentation become single spaces
  text = text.replaceAll(_lineBreaks, ' ');

  // Cut long values
  if (text.length > _previewCharsMax) {
    return '${text.substring(0, _previewCharsMax)}…';
  }
  return text;
}

// Full text of the decoded payload: pretty JSON, text, or a hex dump
String decodedTextOf(DecodedPayload payload, {required int maxBytes}) {
  switch (payload.kind) {
    case PayloadKind.empty:
      return '';
    case PayloadKind.json:
      return _cut(const JsonEncoder.withIndent('  ').convert(payload.json), maxBytes);
    case PayloadKind.text:
      return _cut(payload.text ?? '', maxBytes);
    case PayloadKind.binary:
      return hexDump(payload.bytes, maxBytes: maxBytes);
  }
}

// Raw bytes as received: text when readable, else a hex dump
String rawTextOf(Uint8List raw, {required int maxBytes}) {
  final text = textOf(raw);
  if (text == null) {
    return hexDump(raw, maxBytes: maxBytes);
  }
  return _cut(text, maxBytes);
}

// Classic dump: offset, 16 bytes in hex, then their printable characters
String hexDump(Uint8List bytes, {required int maxBytes}) {
  final out = StringBuffer();
  var end = bytes.length;
  if (end > maxBytes) {
    end = maxBytes;
  }
  for (var offset = 0; offset < end; offset += 16) {
    // Offset column
    out.write(offset.toRadixString(16).padLeft(8, '0'));
    out.write('  ');

    // Hex column, padded on the last line
    final ascii = StringBuffer();
    for (var i = 0; i < 16; i++) {
      final index = offset + i;
      if (index < end) {
        final b = bytes[index];
        out.write(b.toRadixString(16).padLeft(2, '0'));
        if (b >= 0x20 && b < 0x7f) {
          ascii.writeCharCode(b);
        } else {
          ascii.write('.');
        }
      } else {
        out.write('  ');
      }
      out.write(' ');
      if (i == 7) {
        out.write(' ');
      }
    }

    // Character column
    out.write(' |');
    out.write(ascii);
    out.writeln('|');
  }

  // Dump cut short
  if (bytes.length > end) {
    out.writeln('… ${bytes.length - end} more bytes');
  }
  return out.toString();
}

// Byte count for people: 512 B, 3.4 KB, 1.2 MB
String formatSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

// First bytes in hex on one line
String _hexPreview(Uint8List bytes) {
  final out = StringBuffer();
  var end = bytes.length;
  if (end > _previewHexBytes) {
    end = _previewHexBytes;
  }
  for (var i = 0; i < end; i++) {
    if (i > 0) {
      out.write(' ');
    }
    out.write(bytes[i].toRadixString(16).padLeft(2, '0'));
  }
  // More bytes than shown
  if (bytes.length > end) {
    out.write(' …');
  }
  return out.toString();
}

// Text cut to about maxBytes characters
String _cut(String text, int maxBytes) {
  // Short enough
  if (text.length <= maxBytes) {
    return text;
  }
  return '${text.substring(0, maxBytes)}\n… ${text.length - maxBytes} more characters';
}

final RegExp _lineBreaks = RegExp(r'\s*[\r\n]\s*');
