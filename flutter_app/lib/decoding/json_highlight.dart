import 'package:material_ui/material_ui.dart';

// Colors of the JSON token kinds
class JsonPalette {
  const JsonPalette({
    required this.key,
    required this.string,
    required this.number,
    required this.literal,
    required this.punctuation,
  });

  final Color key;
  final Color string;
  final Color number;
  final Color literal;
  final Color punctuation;

  static const light = JsonPalette(
    key: Color(0xFF0451A5),
    string: Color(0xFFA31515),
    number: Color(0xFF098658),
    literal: Color(0xFF0000FF),
    punctuation: Color(0xFF6E6E6E),
  );

  static const dark = JsonPalette(
    key: Color(0xFF9CDCFE),
    string: Color(0xFFCE9178),
    number: Color(0xFFB5CEA8),
    literal: Color(0xFF569CD6),
    punctuation: Color(0xFF8C8C8C),
  );

  // Palette of a theme brightness
  static JsonPalette of(Brightness brightness) {
    if (brightness == Brightness.dark) {
      return dark;
    }
    return light;
  }
}

// Colored spans for JSON text; anything it does not recognize stays plain
TextSpan highlightJson(String text, JsonPalette palette) {
  final spans = <TextSpan>[];
  final plain = StringBuffer();
  final keyStyle = TextStyle(color: palette.key);
  final stringStyle = TextStyle(color: palette.string);
  final numberStyle = TextStyle(color: palette.number);
  final literalStyle = TextStyle(color: palette.literal);
  final punctuationStyle = TextStyle(color: palette.punctuation);

  // Close the pending plain run, then add a colored token
  void emit(String token, TextStyle style) {
    if (plain.isNotEmpty) {
      spans.add(TextSpan(text: plain.toString()));
      plain.clear();
    }
    spans.add(TextSpan(text: token, style: style));
  }

  var i = 0;
  while (i < text.length) {
    final c = text.codeUnitAt(i);

    // String, a key when a colon follows
    if (c == _quote) {
      final end = _stringEnd(text, i);
      final token = text.substring(i, end);
      var style = stringStyle;
      if (_colonFollows(text, end)) {
        style = keyStyle;
      }
      emit(token, style);
      i = end;
      continue;
    }

    // Number
    if (c == _minus || _isDigit(c)) {
      final end = _numberEnd(text, i);
      if (end > i) {
        emit(text.substring(i, end), numberStyle);
        i = end;
        continue;
      }
    }

    // true, false, null
    final literal = _literalAt(text, i);
    if (literal != null) {
      emit(literal, literalStyle);
      i += literal.length;
      continue;
    }

    // Brackets, braces, commas and colons
    if (_punctuation.contains(c)) {
      emit(String.fromCharCode(c), punctuationStyle);
      i++;
      continue;
    }

    // Whitespace and anything else
    plain.writeCharCode(c);
    i++;
  }

  // Trailing plain run
  if (plain.isNotEmpty) {
    spans.add(TextSpan(text: plain.toString()));
  }
  return TextSpan(children: spans);
}

const int _quote = 0x22;
const int _backslash = 0x5C;
const int _minus = 0x2D;
const int _colon = 0x3A;
const Set<int> _punctuation = {0x7B, 0x7D, 0x5B, 0x5D, 0x2C, 0x3A};

bool _isDigit(int c) => c >= 0x30 && c <= 0x39;

// Index after the closing quote, or the end of the line for an unterminated string
int _stringEnd(String text, int start) {
  var i = start + 1;
  while (i < text.length) {
    final c = text.codeUnitAt(i);
    if (c == _backslash) {
      i += 2;
      continue;
    }
    if (c == _quote) {
      return i + 1;
    }
    // Unterminated: stop at the line end
    if (c == 0x0A) {
      return i;
    }
    i++;
  }
  // Unterminated at the end of the text, possibly after a trailing backslash
  return text.length;
}

// A colon is the next non-space character
bool _colonFollows(String text, int from) {
  var i = from;
  while (i < text.length) {
    final c = text.codeUnitAt(i);
    if (c == _colon) {
      return true;
    }
    if (c != 0x20 && c != 0x09) {
      return false;
    }
    i++;
  }
  return false;
}

// Index after a JSON number starting at start; start itself when there is none
int _numberEnd(String text, int start) {
  var i = start;
  if (text.codeUnitAt(i) == _minus) {
    i++;
  }
  final digitsStart = i;
  while (i < text.length) {
    final c = text.codeUnitAt(i);
    // Digits, fraction and exponent characters
    if (_isDigit(c) || c == 0x2E || c == 0x65 || c == 0x45 || c == 0x2B || c == _minus) {
      i++;
      continue;
    }
    break;
  }
  // A lone minus is not a number
  if (i == digitsStart) {
    return start;
  }
  return i;
}

// Literal starting at index, null when none
String? _literalAt(String text, int index) {
  for (final word in const ['true', 'false', 'null']) {
    if (text.startsWith(word, index)) {
      return word;
    }
  }
  return null;
}
