import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../decoding/payload_decoder.dart';
import '../mqtt/session_controller.dart';
import '../mqtt/session_state.dart';
import '../mqtt/worker/protocol.dart';
import '../settings/preferences.dart';
import 'topic_tree.dart';

// One visible line of the tree
class TreeRow {
  const TreeRow(this.node, this.depth, {required this.expanded});
  final TopicNode node;
  final int depth;
  final bool expanded;
}

// What the tree view shows: the visible lines and the selection
class TopicTreeState {
  const TopicTreeState({
    this.root,
    this.rows = const [],
    this.selected,
    this.revision = 0,
    this.filter = '',
    this.matchCount = 0,
    this.totalCount = 0,
  });

  // Null while no session is open
  final TopicNode? root;
  final List<TreeRow> rows;
  final TopicNode? selected;

  // Bumped on every change, the nodes themselves being mutable
  final int revision;

  // Text of the topic filter, empty when none
  final String filter;

  // Nodes whose path matches the filter; 0 without filter
  final int matchCount;

  // Nodes in the tree, root excluded
  final int totalCount;

  // Line of the selected node, -1 when it is not visible
  int get selectedIndex {
    final target = selected;
    // Nothing selected
    if (target == null) {
      return -1;
    }
    return rows.indexWhere((r) => identical(r.node, target));
  }
}

// Builds the topic tree from the session's message batches; one tree per session (spec 03-tree §2.3)
class TopicTreeController extends Notifier<TopicTreeState> {
  TopicTree? _tree;
  TopicNode? _selected;
  int _revision = 0;

  // Nodes at this depth or above open by themselves (Preferences)
  int _autoExpandLevel = 0;

  // Decoder built from the Preferences rules
  PayloadDecoder _decoder = PayloadDecoder();

  // Topic filter typed in the tree bar
  String _filter = '';

  // Decoder of the current rules, for the lines and the details panel
  PayloadDecoder get decoder => _decoder;

  @override
  TopicTreeState build() {
    // Follow the batches and the session for the provider's lifetime
    final sub = ref.read(sessionControllerProvider.notifier).batches.listen(_onBatch);
    ref.onDispose(sub.cancel);
    ref.listen<SessionState>(sessionControllerProvider, _onSession);

    // Follow the preferences, starting with the current ones
    ref.listen<Preferences>(preferencesProvider, _onPreferences);
    _applyPreferences(ref.read(preferencesProvider));
    return const TopicTreeState();
  }

  // Settings changed: new decoder or new auto-expand level
  void _onPreferences(Preferences? previous, Preferences next) {
    // Level changed: the user's own choices give way to the new level
    if (previous != null && previous.autoExpandLevel != next.autoExpandLevel) {
      final root = _tree?.root;
      if (root != null) {
        _clearOverrides(root);
      }
    }
    _applyPreferences(next);
    _emit();
  }

  // Take the settings in use
  void _applyPreferences(Preferences preferences) {
    _autoExpandLevel = preferences.autoExpandLevel;

    // Decoder rebuilt only when its settings changed
    final same = _decoder.detectSignatures == preferences.detectSignatures &&
        _sameRules(_decoderRules, preferences.decodeRules);
    if (same) {
      return;
    }
    _decoderRules = preferences.decodeRules;
    _decoder = PayloadDecoder(
      rules: preferences.decodeRules,
      detectSignatures: preferences.detectSignatures,
      generation: _decoder.generation + 1,
    );
  }

  // Rules the current decoder was built from
  List<DecodeRule> _decoderRules = defaultDecodeRules;

  // Forget the user's expand and collapse choices
  void _clearOverrides(TopicNode node) {
    node.expandedOverride = null;
    for (final child in node.children.values) {
      _clearOverrides(child);
    }
  }

  // Create the tree once connected, keep it across reconnects, drop it when the session ends
  void _onSession(SessionState? previous, SessionState next) {
    // Session over: empty area
    if (next.phase == ConnectionPhase.idle || next.phase == ConnectionPhase.failed) {
      if (_tree == null) {
        return;
      }
      _tree = null;
      _selected = null;
      _emit();
      return;
    }

    // First connection of the session: a tree named after the profile
    if (next.isConnected && _tree == null) {
      _tree = TopicTree(_rootNameOf(next));
      _emit();
    }
  }

  // Merge a batch of messages
  void _onBatch(MessageBatch batch) {
    // Empty batch
    if (batch.messages.isEmpty) {
      return;
    }

    // Messages may arrive just before the connected state
    var tree = _tree;
    if (tree == null) {
      final session = ref.read(sessionControllerProvider);
      if (!session.isActive) {
        return;
      }
      tree = TopicTree(_rootNameOf(session));
      _tree = tree;
    }

    // Merge, then show
    for (final m in batch.messages) {
      tree.add(m.topic, m.payload, qos: m.qos, retain: m.retain, receivedAtMs: m.receivedAtMs, count: m.count);
    }
    _emit();
  }

  // Effective expansion: the user's choice, else open down to the auto-expand level (root always open)
  bool isExpanded(TopicNode node) {
    final override = node.expandedOverride;
    if (override != null) {
      return override;
    }
    return node.depth <= _autoExpandLevel;
  }

  // Click on a line: select it and open or close it
  void tap(TopicNode node) {
    _selected = node;
    if (node.hasChildren) {
      node.expandedOverride = !isExpanded(node);
    }
    _emit();
  }

  // Filter the tree on the path; empty text shows everything again
  void setFilter(String text) {
    // Same text: nothing changes
    if (text == _filter) {
      return;
    }
    _filter = text;
    _emit();
  }

  // Show a node: open its ancestors and select it (command palette)
  void reveal(TopicNode node) {
    openAncestors(node);
    _selected = node;
    _emit();
  }

  // ↓: next visible line, or the root when nothing is selected
  void selectNext() {
    _moveSelection(1);
  }

  // ↑: previous visible line, or the root when nothing is selected
  void selectPrevious() {
    _moveSelection(-1);
  }

  // →: open a closed node, otherwise go down
  void expandOrNext() {
    final node = _selected;
    if (node != null && node.hasChildren && !isExpanded(node)) {
      node.expandedOverride = true;
      _emit();
      return;
    }
    selectNext();
  }

  // ←: close an open node, otherwise go to the parent
  void collapseOrParent() {
    final node = _selected;
    // Nothing selected: start at the root
    if (node == null) {
      selectNext();
      return;
    }

    // Open node: close it
    if (node.hasChildren && isExpanded(node)) {
      node.expandedOverride = false;
      _emit();
      return;
    }

    // Otherwise up to the parent
    final parent = node.parent;
    if (parent == null) {
      return;
    }
    _selected = parent;
    _emit();
  }

  // Move the selection by one visible line
  void _moveSelection(int delta) {
    final rows = state.rows;
    // Empty tree
    if (rows.isEmpty) {
      return;
    }

    // Nothing selected, or selection hidden: start at the root
    final index = state.selectedIndex;
    if (index < 0) {
      _selected = rows.first.node;
      _emit();
      return;
    }

    // Stay inside the list
    final next = index + delta;
    if (next < 0 || next >= rows.length) {
      return;
    }
    _selected = rows[next].node;
    _emit();
  }

  // Publish a new state with the visible lines recomputed
  void _emit() {
    // Forget a selection removed by an empty payload
    if (_selected?.detached ?? false) {
      _selected = null;
    }
    final root = _tree?.root;
    var view = const TreeView(rows: []);
    // Lines only while a tree exists
    if (root != null) {
      view = buildTreeView(root, filter: _filter, isExpanded: isExpanded);
    }
    _revision++;
    state = TopicTreeState(
      root: root,
      rows: view.rows,
      selected: _selected,
      revision: _revision,
      filter: _filter,
      matchCount: view.matchCount,
      totalCount: view.totalCount,
    );
  }
}

// Lines of a tree and the filter figures
class TreeView {
  const TreeView({required this.rows, this.matchCount = 0, this.totalCount = 0});
  final List<TreeRow> rows;
  final int matchCount;
  final int totalCount;
}

// Visible lines of a tree: the open nodes, or with a filter the matches and their ancestors
TreeView buildTreeView(TopicNode root, {required String filter, required bool Function(TopicNode) isExpanded}) {
  // Case-insensitive needle, empty when not filtering
  final needle = filter.trim().toLowerCase();
  final survey = _Survey(needle);

  // One pass while filtering: matches, visible nodes and ancestors of matches (skipped otherwise, it runs per batch)
  if (needle.isNotEmpty) {
    survey.visit(root);
  }

  // Walk the open nodes, skipping those hidden by the filter
  final rows = <TreeRow>[];
  _flatten(root, 0, rows, survey, isExpanded);
  return TreeView(rows: rows, matchCount: survey.matches, totalCount: survey.nodes);
}

// Result of the filter pass over a tree
class _Survey {
  _Survey(this.needle);

  // Lowercase filter text, empty when not filtering
  final String needle;

  // Nodes below the root, and nodes whose path matches
  int nodes = 0;
  int matches = 0;

  // Matches and their ancestors
  final Set<TopicNode> visible = {};

  // Ancestors of matches, opened whatever the user chose
  final Set<TopicNode> forcedOpen = {};

  // Whether the filter hides this node
  bool hides(TopicNode node) {
    // Not filtering: nothing hidden
    if (needle.isEmpty) {
      return false;
    }
    return !visible.contains(node);
  }

  // Post-order walk: a node is visible when it matches or a child is visible
  bool visit(TopicNode node) {
    var childVisible = false;
    for (final child in node.children.values) {
      nodes++;
      // Every child is visited, so each one's visibility is recorded
      if (visit(child)) {
        childVisible = true;
      }
    }

    // Keep the node when its path matches
    var matched = false;
    if (needle.isNotEmpty && node.path.toLowerCase().contains(needle)) {
      matched = true;
      matches++;
    }

    // Ancestors of visible nodes open
    if (childVisible) {
      forcedOpen.add(node);
    }
    final keep = matched || childVisible;
    if (keep) {
      visible.add(node);
    }
    return keep;
  }
}

// Depth-first walk of the open nodes
void _flatten(
  TopicNode node,
  int depth,
  List<TreeRow> out,
  _Survey survey,
  bool Function(TopicNode) isExpanded,
) {
  // Ancestors of matches are open
  final expanded = survey.forcedOpen.contains(node) || isExpanded(node);
  out.add(TreeRow(node, depth, expanded: expanded));

  // Closed or leaf: children stay hidden
  if (!expanded || !node.hasChildren) {
    return;
  }
  for (final child in node.children.values) {
    // Filtered out: skip the line
    if (survey.hides(child)) {
      continue;
    }
    _flatten(child, depth + 1, out, survey, isExpanded);
  }
}

// Open every ancestor of the node, the root included
void openAncestors(TopicNode node) {
  for (var p = node.parent; p != null; p = p.parent) {
    p.expandedOverride = true;
  }
}

// Nodes whose path contains the query, depth-first, at most limit of them
List<TopicNode> searchTopics(TopicNode root, String query, {int limit = 30}) {
  final needle = query.trim().toLowerCase();
  final found = <TopicNode>[];
  // Empty query: nothing to search for
  if (needle.isEmpty) {
    return found;
  }
  _collect(root, needle, limit, found);
  return found;
}

// Depth-first collection, stopping at the limit
void _collect(TopicNode node, String needle, int limit, List<TopicNode> found) {
  for (final child in node.children.values) {
    // Limit reached
    if (found.length >= limit) {
      return;
    }
    if (child.path.toLowerCase().contains(needle)) {
      found.add(child);
    }
    _collect(child, needle, limit, found);
  }
}

// Same rules in the same order
bool _sameRules(List<DecodeRule> a, List<DecodeRule> b) {
  // Different lengths
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}

// Profile name shown on the root line, the broker host when the session has none
String _rootNameOf(SessionState session) {
  final name = session.profileName?.trim() ?? '';

  // No profile name: fall back to the host
  if (name.isEmpty) {
    return _hostOf(session.url);
  }
  return name;
}

// Broker host from the session URL
String _hostOf(String? url) {
  // No URL known
  if (url == null) {
    return '';
  }
  final host = Uri.tryParse(url)?.host ?? '';
  if (host.isEmpty) {
    return url;
  }
  return host;
}

final topicTreeProvider = NotifierProvider<TopicTreeController, TopicTreeState>(TopicTreeController.new);
