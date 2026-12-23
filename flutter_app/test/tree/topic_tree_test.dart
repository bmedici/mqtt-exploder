import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/decoding/payload_decoder.dart';
import 'package:mqtt_exploder/decoding/payload_text.dart';
import 'package:mqtt_exploder/tree/topic_tree.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

// Preview of a payload on a topic without decoding rule
String formatPreview(Uint8List payload) => previewOf(PayloadDecoder().decode('t', payload));

// Add a text message at a fixed time
void _add(TopicTree tree, String topic, String payload, {int at = 1}) {
  tree.add(topic, _bytes(payload), qos: 0, retain: false, receivedAtMs: at);
}

TopicNode _node(TopicTree tree, String path) {
  var node = tree.root;
  for (final s in path.split('/')) {
    node = node.children[s]!;
  }
  return node;
}

void main() {
  group('building', () {
    test('creates one level per segment, empty segments included', () {
      final tree = TopicTree('broker');
      _add(tree, 'a//b', '1');
      _add(tree, '/c', '2');
      expect(tree.root.children.keys, ['a', '']);
      expect(_node(tree, 'a/').children.keys, ['b']);
      expect(_node(tree, '/c').path, '/c');
      expect(_node(tree, 'a//b').path, 'a//b');
    });

    test('gives each node its depth, the root being 0', () {
      final tree = TopicTree('broker');
      _add(tree, 'a/b/c', '1');
      expect(tree.root.depth, 0);
      expect(_node(tree, 'a').depth, 1);
      expect(_node(tree, 'a/b/c').depth, 3);
    });

    test('keeps children in order of first appearance', () {
      final tree = TopicTree('broker');
      _add(tree, 'z', '1');
      _add(tree, 'a', '1');
      _add(tree, 'z', '2');
      expect(tree.root.children.keys, ['z', 'a']);
    });

    test('an intermediate node can hold a value', () {
      final tree = TopicTree('broker');
      _add(tree, 'home/lamp', 'on');
      _add(tree, 'home/lamp/brightness', '80');
      final lamp = _node(tree, 'home/lamp');
      expect(lamp.hasValue, isTrue);
      expect(lamp.hasChildren, isTrue);
    });
  });

  group('counters', () {
    test('count messages and valued topics of each subtree, node included', () {
      final tree = TopicTree('broker');
      _add(tree, 'home/kitchen/temp', '20');
      _add(tree, 'home/kitchen/temp', '21');
      _add(tree, 'home/kitchen/hum', '40');
      _add(tree, 'home', 'x');
      final home = _node(tree, 'home');
      expect(home.subtreeMessages, 4);
      expect(home.subtreeTopics, 3);
      expect(_node(tree, 'home/kitchen').subtreeTopics, 2);
      expect(_node(tree, 'home/kitchen/temp').messages, 2);
      expect(tree.root.subtreeMessages, 4);
    });

    test('counts every arrival a coalesced message stands for', () {
      final tree = TopicTree('broker');
      tree.add('a/b', _bytes('1'), qos: 0, retain: false, receivedAtMs: 1, count: 5);
      _add(tree, 'a/b', '2');
      expect(_node(tree, 'a/b').messages, 6);
      expect(_node(tree, 'a').subtreeMessages, 6);
      expect(tree.root.subtreeMessages, 6);
    });

    test('updates the last update time up to the root', () {
      final tree = TopicTree('broker');
      _add(tree, 'a/b', '1', at: 10);
      _add(tree, 'a/c', '1', at: 20);
      expect(_node(tree, 'a/b').lastUpdateMs, 10);
      expect(_node(tree, 'a').lastUpdateMs, 20);
      expect(tree.root.lastUpdateMs, 20);
    });
  });

  group('empty payload', () {
    test('removes an emptied leaf and its emptied ancestors', () {
      final tree = TopicTree('broker');
      _add(tree, 'a/b/c', '1');
      _add(tree, 'x', '1');
      final c = _node(tree, 'a/b/c');
      _add(tree, 'a/b/c', '');
      expect(tree.root.children.keys, ['x']);
      expect(c.detached, isTrue);
      expect(tree.root.subtreeTopics, 1);
      expect(tree.root.subtreeMessages, 1);
    });

    test('stops at an ancestor that still has a value', () {
      final tree = TopicTree('broker');
      _add(tree, 'a', 'v');
      _add(tree, 'a/b', '1');
      _add(tree, 'a/b', '');
      final a = _node(tree, 'a');
      expect(a.hasChildren, isFalse);
      expect(a.subtreeTopics, 1);
    });

    test('keeps a node with children but drops its value', () {
      final tree = TopicTree('broker');
      _add(tree, 'a', 'v');
      _add(tree, 'a/b', '1');
      _add(tree, 'a', '');
      final a = _node(tree, 'a');
      expect(a.hasValue, isFalse);
      expect(a.subtreeTopics, 1);
      expect(a.messages, 2);
    });

    test('is ignored on an unknown topic', () {
      final tree = TopicTree('broker');
      _add(tree, 'a/b', '');
      expect(tree.root.hasChildren, isFalse);
      expect(tree.root.subtreeMessages, 0);
    });
  });

  group('preview', () {
    test('re-spaces JSON on one line', () {
      expect(formatPreview(_bytes('{"a":1,"b":[1,2]}')), '{ "a": 1, "b": [ 1, 2 ] }');
      expect(formatPreview(_bytes('"abc"')), '"abc"');
      expect(formatPreview(_bytes('21')), '21');
    });

    test('keeps plain text and joins its lines', () {
      expect(formatPreview(_bytes('on')), 'on');
      expect(formatPreview(_bytes('line 1\n  line 2')), 'line 1 line 2');
      expect(formatPreview(_bytes('{broken')), '{broken');
    });

    test('cuts after 400 characters', () {
      final preview = formatPreview(_bytes('x' * 500));
      expect(preview.length, 401);
      expect(preview.endsWith('…'), isTrue);
    });

    test('shows invalid UTF-8 as hex', () {
      expect(formatPreview(Uint8List.fromList([0x61, 0xFF, 0x62])), '61 ff 62');
    });

    test('is recomputed after a new message', () {
      final tree = TopicTree('broker');
      final decoder = PayloadDecoder();
      _add(tree, 't', 'one');
      expect(_node(tree, 't').previewWith(decoder), 'one');
      _add(tree, 't', 'two');
      expect(_node(tree, 't').previewWith(decoder), 'two');
    });

    test('is recomputed when the decoder changes', () {
      final tree = TopicTree('broker');
      _add(tree, 'v.b64', base64.encode(utf8.encode('hello')));
      final plain = PayloadDecoder(rules: const []);
      expect(_node(tree, 'v.b64').previewWith(plain), 'aGVsbG8=');
      final withRules = PayloadDecoder(generation: 1);
      expect(_node(tree, 'v.b64').previewWith(withRules), 'hello');
      expect(_node(tree, 'v.b64').decodedWith(withRules).format, PayloadFormat.base64);
    });
  });
}
