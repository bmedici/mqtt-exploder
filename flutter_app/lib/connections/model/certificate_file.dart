import 'dart:convert';
import 'dart:typed_data';

// Certificate or key content kept inside the profile (never a path)
class CertificateFile {
  const CertificateFile({required this.name, required this.bytes});

  // Original file name, for display only
  final String name;

  // Raw file content (PEM text or DER binary)
  final Uint8List bytes;

  // True when the content is PEM text
  bool get isPem {
    final head = utf8.decode(bytes.take(64).toList(), allowMalformed: true);
    return head.contains('-----BEGIN');
  }

  Map<String, dynamic> toJson() => {'name': name, 'data': base64Encode(bytes)};

  factory CertificateFile.fromJson(Map<String, dynamic> json) {
    return CertificateFile(
      name: json['name'] as String? ?? '',
      bytes: base64Decode(json['data'] as String? ?? ''),
    );
  }

  static CertificateFile? fromJsonOrNull(Object? json) {
    // Guard missing value
    if (json is! Map<String, dynamic>) {
      return null;
    }
    return CertificateFile.fromJson(json);
  }
}
