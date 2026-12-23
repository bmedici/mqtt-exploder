import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/decoding/json_highlight.dart';

void main() {
  const palette = JsonPalette.light;

  // Color of the span holding exactly this text
  Color? colorOf(String text, String token) {
    final spans = highlightJson(text, palette).children!.cast<TextSpan>();
    return spans.firstWhere((s) => s.text == token).style?.color;
  }

  test('keeps the text unchanged', () {
    const text = '{\n  "a": [1, -2.5e3, true, null],\n  "b": "x\\"y"\n}';
    expect(highlightJson(text, palette).toPlainText(), text);
  });

  test('colors keys, strings, numbers, literals and punctuation', () {
    const text = '{"key": "value", "n": -12.5, "ok": false}';
    expect(colorOf(text, '"key"'), palette.key);
    expect(colorOf(text, '"value"'), palette.string);
    expect(colorOf(text, '-12.5'), palette.number);
    expect(colorOf(text, 'false'), palette.literal);
    expect(colorOf(text, '{'), palette.punctuation);
  });

  test('survives truncated text', () {
    const text = '{"a": "unterminated\\';
    expect(highlightJson(text, palette).toPlainText(), text);
  });
}
