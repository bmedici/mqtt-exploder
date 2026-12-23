import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'protocol.dart';

// Address given to mqtt_client: the host for TCP, ws(s)://host/path for WebSocket (port is set by the client)
String buildServerAddress(ConnectRequest request) {
  // Plain TCP: the host alone
  if (!request.websocket) {
    return request.host;
  }

  // Scheme follows the TLS switch
  var scheme = 'ws';
  if (request.tls) {
    scheme = 'wss';
  }

  // Leading slashes of the base path would make an invalid URI
  final path = (request.basePath ?? '').replaceFirst(RegExp(r'^/+'), '');
  return '$scheme://${request.host}/$path';
}

// PEM bytes for a certificate: PEM passes through, DER is wrapped in a CERTIFICATE envelope
Uint8List certificateToPem(Uint8List bytes) {
  // Already PEM: nothing to convert
  if (_looksLikePem(bytes)) {
    return bytes;
  }

  // Base64 in 64-character lines
  final encoded = base64.encode(bytes);
  final lines = <String>[];
  for (var start = 0; start < encoded.length; start += 64) {
    final end = min(start + 64, encoded.length);
    lines.add(encoded.substring(start, end));
  }
  final text = '-----BEGIN CERTIFICATE-----\n${lines.join('\n')}\n-----END CERTIFICATE-----\n';
  return Uint8List.fromList(utf8.encode(text));
}

// PEM files contain a BEGIN line near the start
bool _looksLikePem(Uint8List bytes) {
  final head = utf8.decode(bytes.take(64).toList(), allowMalformed: true);
  return head.contains('-----BEGIN');
}
