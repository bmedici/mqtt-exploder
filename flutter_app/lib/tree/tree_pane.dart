import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'topic_tree_controller.dart';
import 'topic_tree_view.dart';
import 'tree_filter_bar.dart';

// Topic tree with its filter bar on top; ⌘F (Ctrl+F elsewhere) focuses the filter
class TreePane extends ConsumerStatefulWidget {
  const TreePane({super.key});

  @override
  ConsumerState<TreePane> createState() => _TreePaneState();
}

class _TreePaneState extends ConsumerState<TreePane> {
  final FocusNode _filterFocus = FocusNode(debugLabel: 'topic filter');

  @override
  void dispose() {
    _filterFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Filter bar only while a tree exists
    final hasTree = ref.watch(topicTreeProvider.select((s) => s.root != null));
    return CallbackShortcuts(
      bindings: {_focusActivator(): _focusFilter},
      child: Column(
        children: [
          _bar(hasTree),
          const Expanded(child: TopicTreeView()),
        ],
      ),
    );
  }

  // Filter bar when a tree exists, nothing otherwise
  Widget _bar(bool hasTree) {
    // No tree: no filter
    if (!hasTree) {
      return const SizedBox.shrink();
    }
    return TreeFilterBar(focusNode: _filterFocus);
  }

  // Focus the filter field, when there is a tree to filter
  void _focusFilter() {
    final hasTree = ref.read(topicTreeProvider).root != null;
    // No tree: the field is not on screen
    if (!hasTree) {
      return;
    }
    _filterFocus.requestFocus();
  }
}

// ⌘F on macOS, Ctrl+F elsewhere
SingleActivator _focusActivator() {
  final isMac = defaultTargetPlatform == TargetPlatform.macOS;
  if (isMac) {
    return const SingleActivator(LogicalKeyboardKey.keyF, meta: true);
  }
  return const SingleActivator(LogicalKeyboardKey.keyF, control: true);
}
