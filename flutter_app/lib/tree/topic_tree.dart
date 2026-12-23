import 'dart:typed_data';

import '../decoding/payload_decoder.dart';
import '../decoding/payload_text.dart';

// One topic level: its own last message, its children, and counters for its whole subtree (spec 03-tree §2)
class TopicNode {
  TopicNode._(this.name, this.parent) : depth = _depthOf(parent);

  // Segment name; for the root, the profile name
  final String name;

  // Null for the root only
  final TopicNode? parent;

  // Level in the tree: 0 for the root, 1 for its children
  final int depth;

  // Children in order of first appearance
  final Map<String, TopicNode> children = {};

  // Last message received on this exact topic
  Uint8List? payload;
  bool retain = false;
  int qos = 0;

  // Messages received on this exact topic, empty ones and coalesced ones included
  int messages = 0;

  // Messages of the whole subtree, this node included
  int subtreeMessages = 0;

  // Nodes of the whole subtree with a non-empty value, this node included
  int subtreeTopics = 0;

  // Time of the last message on this node or below (epoch ms)
  int lastUpdateMs = 0;

  // Expansion chosen by the user; null follows the auto-expand rule
  bool? expandedOverride;

  // Set once the node is pruned from the tree
  bool detached = false;

  // Decoded payload and preview, computed on first display and dropped on each new message or settings change
  DecodedPayload? _decoded;
  String? _preview;
  int _decodedGeneration = -1;

  bool get isRoot => parent == null;

  bool get hasChildren => children.isNotEmpty;

  // An empty payload does not count as a value
  bool get hasValue {
    final p = payload;
    return p != null && p.isNotEmpty;
  }

  // Topic path from the root, segments joined by '/'; empty for the root
  String get path {
    final segments = <String>[];
    for (TopicNode? n = this; n != null && !n.isRoot; n = n.parent) {
      segments.add(n.name);
    }
    return segments.reversed.join('/');
  }

  // Payload decoded with the current rules
  DecodedPayload decodedWith(PayloadDecoder decoder) {
    _refresh(decoder);
    return _decoded!;
  }

  // One-line value preview, empty without a value
  String previewWith(PayloadDecoder decoder) {
    _refresh(decoder);
    return _preview!;
  }

  // Decode again when the message or the decoder changed
  void _refresh(PayloadDecoder decoder) {
    // Cached result still valid
    if (_decoded != null && _decodedGeneration == decoder.generation) {
      return;
    }
    final decoded = decoder.decode(path, payload ?? Uint8List(0));
    _decoded = decoded;
    _preview = previewOf(decoded);
    _decodedGeneration = decoder.generation;
  }

  // Depth from the parent's
  static int _depthOf(TopicNode? parent) {
    if (parent == null) {
      return 0;
    }
    return parent.depth + 1;
  }
}

// Tree of the topics seen on one connection
class TopicTree {
  TopicTree(String rootName) : root = TopicNode._(rootName, null);

  final TopicNode root;

  // Merge one received message; count is how many arrivals it stands for once coalesced (spec 03-tree §2.2)
  void add(
    String topic,
    Uint8List payload, {
    required int qos,
    required bool retain,
    required int receivedAtMs,
    int count = 1,
  }) {
    // Walk down the levels, creating the missing ones
    var node = root;
    for (final segment in topic.split('/')) {
      var child = node.children[segment];
      if (child == null) {
        // Empty payload on an unknown topic: nothing to show or remove
        if (payload.isEmpty) {
          return;
        }
        child = TopicNode._(segment, node);
        node.children[segment] = child;
      }
      node = child;
    }

    // Replace the node's message
    final hadValue = node.hasValue;
    node.payload = payload;
    node.qos = qos;
    node.retain = retain;
    node.messages += count;
    node._decoded = null;
    node._preview = null;

    // Update the counters of the node and all its ancestors
    var topicDelta = 0;
    if (node.hasValue && !hadValue) {
      topicDelta = 1;
    } else if (!node.hasValue && hadValue) {
      topicDelta = -1;
    }
    for (TopicNode? n = node; n != null; n = n.parent) {
      n.subtreeMessages += count;
      n.subtreeTopics += topicDelta;
      n.lastUpdateMs = receivedAtMs;
    }

    // Empty payload: remove the node if it became an empty leaf, then its emptied ancestors
    if (payload.isEmpty) {
      _prune(node);
    }
  }

  // Remove empty leaves upwards; the root always stays
  void _prune(TopicNode node) {
    var current = node;
    while (!current.isRoot && !current.hasChildren && !current.hasValue) {
      final parent = current.parent!;
      parent.children.remove(current.name);
      current.detached = true;

      // Its messages leave the ancestors' totals
      for (TopicNode? n = parent; n != null; n = n.parent) {
        n.subtreeMessages -= current.subtreeMessages;
        n.subtreeTopics -= current.subtreeTopics;
      }
      current = parent;
    }
  }
}
