import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mqtt_exploder/tree/topic_tree.dart';
import 'package:mqtt_exploder/tree/topic_tree_controller.dart';

Uint8List _bytes(String text) => Uint8List.fromList(utf8.encode(text));

// Add a text message at a fixed time
void _add(TopicTree tree, String topic, String payload) {
  tree.add(topic, _bytes(payload), qos: 0, retain: false, receivedAtMs: 1);
}

TopicNode _node(TopicTree tree, String path) {
  var node = tree.root;
  for (final s in path.split('/')) {
    node = node.children[s]!;
  }
  return node;
}

// Paths of the visible lines
List<String> _paths(TreeView view) => [for (final row in view.rows) row.node.path];

// Default expansion: root open, the rest closed, unless the user chose otherwise
bool _defaultExpanded(TopicNode node) => node.expandedOverride ?? node.depth <= 0;

// Sample tree: home/kitchen/{temp,hum}, garage/{door,light}
TopicTree _sample() {
  final tree = TopicTree('broker');
  _add(tree, 'home/kitchen/temp', '20');
  _add(tree, 'home/kitchen/hum', '40');
  _add(tree, 'garage/door', 'closed');
  _add(tree, 'garage/light', 'on');
  return tree;
}

void main() {
  group('filter', () {
    test('shows matching leaves with their ancestors, hides the rest', () {
      final tree = _sample();
      final view = buildTreeView(tree.root, filter: 'temp', isExpanded: _defaultExpanded);
      expect(_paths(view), ['', 'home', 'home/kitchen', 'home/kitchen/temp']);
    });

    test('forced ancestors are reported open, the matching leaf is a leaf', () {
      final tree = _sample();
      final view = buildTreeView(tree.root, filter: 'temp', isExpanded: _defaultExpanded);
      final expanded = {for (final row in view.rows) row.node.path: row.expanded};
      expect(expanded['home'], isTrue);
      expect(expanded['home/kitchen'], isTrue);
      expect(expanded['home/kitchen/temp'], isFalse);
    });

    test('matches case-insensitively', () {
      final tree = _sample();
      final lower = buildTreeView(tree.root, filter: 'temp', isExpanded: _defaultExpanded);
      final upper = buildTreeView(tree.root, filter: 'TEMP', isExpanded: _defaultExpanded);
      expect(_paths(upper), _paths(lower));
      expect(upper.matchCount, 1);
    });

    test('a match inside a closed branch is still reached', () {
      final tree = _sample();
      final view = buildTreeView(tree.root, filter: 'door', isExpanded: _defaultExpanded);
      expect(_paths(view), ['', 'garage', 'garage/door']);
    });

    test('no match leaves the root line alone', () {
      final tree = _sample();
      final view = buildTreeView(tree.root, filter: 'nothing', isExpanded: _defaultExpanded);
      expect(_paths(view), ['']);
      expect(view.matchCount, 0);
    });

    test('does not change the stored expand choices', () {
      final tree = _sample();
      buildTreeView(tree.root, filter: 'temp', isExpanded: _defaultExpanded);
      expect(_node(tree, 'home').expandedOverride, isNull);
      expect(_node(tree, 'home/kitchen').expandedOverride, isNull);
    });

    test('clearing the filter restores the user expansion', () {
      final tree = _sample();
      _node(tree, 'home').expandedOverride = true;
      final before = buildTreeView(tree.root, filter: '', isExpanded: _defaultExpanded);
      expect(_paths(before), ['', 'home', 'home/kitchen', 'garage']);

      // Filter forces the branch open, clearing it closes the branch again
      final filtered = buildTreeView(tree.root, filter: 'temp', isExpanded: _defaultExpanded);
      expect(_paths(filtered), contains('home/kitchen/temp'));
      final after = buildTreeView(tree.root, filter: '', isExpanded: _defaultExpanded);
      expect(_paths(after), _paths(before));
    });

    test('counts matching nodes and nodes, root excluded', () {
      final tree = _sample();
      // Not filtering: no survey, no figures
      final all = buildTreeView(tree.root, filter: '', isExpanded: _defaultExpanded);
      expect(all.totalCount, 0);
      expect(all.matchCount, 0);

      // home, home/kitchen, home/kitchen/temp, home/kitchen/hum, garage, garage/door, garage/light

      final kitchen = buildTreeView(tree.root, filter: 'kitchen', isExpanded: _defaultExpanded);
      expect(kitchen.matchCount, 3);
      expect(kitchen.totalCount, 7);
    });

    test('blank filter means no filter', () {
      final tree = _sample();
      final view = buildTreeView(tree.root, filter: '   ', isExpanded: _defaultExpanded);
      expect(view.matchCount, 0);
      expect(_paths(view), ['', 'home', 'garage']);
    });
  });

  group('reveal', () {
    test('opens every ancestor and leaves the node itself alone', () {
      final tree = _sample();
      final temp = _node(tree, 'home/kitchen/temp');
      openAncestors(temp);
      expect(_node(tree, 'home').expandedOverride, isTrue);
      expect(_node(tree, 'home/kitchen').expandedOverride, isTrue);
      expect(tree.root.expandedOverride, isTrue);
      expect(temp.expandedOverride, isNull);

      final view = buildTreeView(tree.root, filter: '', isExpanded: _defaultExpanded);
      expect(_paths(view), contains('home/kitchen/temp'));
    });
  });

  group('topic search', () {
    test('finds paths containing the query, case-insensitively', () {
      final tree = _sample();
      final found = searchTopics(tree.root, 'KIT');
      expect([for (final n in found) n.path], ['home/kitchen', 'home/kitchen/temp', 'home/kitchen/hum']);
    });

    test('lists nodes depth-first and stops at the limit', () {
      final tree = TopicTree('broker');
      for (var i = 0; i < 50; i++) {
        _add(tree, 'sensor/$i/value', '$i');
      }
      final found = searchTopics(tree.root, 'value', limit: 30);
      expect(found.length, 30);
      expect(found.first.path, 'sensor/0/value');
    });

    test('an empty query finds nothing', () {
      final tree = _sample();
      expect(searchTopics(tree.root, '  '), isEmpty);
    });
  });
}
