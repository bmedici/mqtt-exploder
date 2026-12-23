import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'topic_tree_controller.dart';

// Pause after the last keystroke before the tree is filtered
const _debounce = Duration(milliseconds: 120);

// Filter field above the topic tree: text, match count and clear button
class TreeFilterBar extends ConsumerStatefulWidget {
  const TreeFilterBar({super.key, this.focusNode});

  // Focus of the field, owned by the parent when given
  final FocusNode? focusNode;

  @override
  ConsumerState<TreeFilterBar> createState() => _TreeFilterBarState();
}

class _TreeFilterBarState extends ConsumerState<TreeFilterBar> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _ownFocus = FocusNode(debugLabel: 'topic filter');
  Timer? _timer;

  // Focus used by the field
  FocusNode get _focus => widget.focusNode ?? _ownFocus;

  @override
  void initState() {
    super.initState();
    // Start with the filter already in the tree
    _text.text = ref.read(topicTreeProvider).filter;
    _text.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.removeListener(_onTextChanged);
    _text.dispose();
    _ownFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;

    // Filter set from elsewhere (command palette): show it unless the user is typing
    ref.listen<String>(topicTreeProvider.select((s) => s.filter), (previous, next) {
      final typing = _timer?.isActive ?? false;
      if (typing) {
        return;
      }
      if (_text.text == next) {
        return;
      }
      _text.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
    });

    // Counts shown while a filter is active
    final figures = ref.watch(topicTreeProvider.select((s) => (s.filter, s.matchCount, s.totalCount)));
    final filtering = figures.$1.trim().isNotEmpty;
    final hasText = _text.text.isNotEmpty;

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: colors.sunken,
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Row(
        children: [
          // Search icon
          Icon(Icons.search_rounded, size: 16, color: colors.faint),
          const SizedBox(width: 8),
          // Text field, Escape handled here
          Expanded(
            child: Focus(
              canRequestFocus: false,
              onKeyEvent: _onKey,
              child: TextField(
                controller: _text,
                focusNode: _focus,
                onChanged: (_) => _restartDebounce(),
                style: TextStyle(fontSize: 13, color: colors.ink),
                decoration: InputDecoration(
                  isDense: true,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.zero,
                  hintText: 'Filter topics',
                  hintStyle: TextStyle(fontSize: 13, color: colors.faint),
                ),
              ),
            ),
          ),
          // Matches out of total, while filtering
          if (filtering) ...[
            const SizedBox(width: 8),
            Text(
              '${_formatCount(figures.$2)} of ${_formatCount(figures.$3)}',
              style: TextStyle(
                fontSize: 12,
                color: colors.muted,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
          // Clear button, once there is text
          if (hasText) ...[
            const SizedBox(width: 4),
            IconButton(
              onPressed: _clear,
              tooltip: 'Clear filter',
              icon: Icon(Icons.close_rounded, size: 16, color: colors.muted),
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints.tightFor(width: 24, height: 24),
            ),
          ],
        ],
      ),
    );
  }

  // Rebuild the clear button when the text changes
  void _onTextChanged() {
    setState(() {});
  }

  // Filter after a pause in typing
  void _restartDebounce() {
    _timer?.cancel();
    _timer = Timer(_debounce, () => ref.read(topicTreeProvider.notifier).setFilter(_text.text));
  }

  // Empty the field and the filter at once
  void _clear() {
    _timer?.cancel();
    _text.clear();
    ref.read(topicTreeProvider.notifier).setFilter('');
    _focus.requestFocus();
  }

  // Escape: clear the text, or leave the field when it is already empty
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // Only presses matter
    if (event is! KeyDownEvent) {
      return KeyEventResult.ignored;
    }
    if (event.logicalKey != LogicalKeyboardKey.escape) {
      return KeyEventResult.ignored;
    }

    // Text present: clear it
    if (_text.text.isNotEmpty) {
      _clear();
      return KeyEventResult.handled;
    }

    // Already empty: leave the field
    _focus.unfocus();
    return KeyEventResult.handled;
  }
}

// Thousands separated by a thin space: 53 210
String _formatCount(int value) {
  final digits = value.toString();
  final buffer = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    // Group separator before each block of three digits
    final left = digits.length - i;
    if (i > 0 && left % 3 == 0) {
      buffer.write(' ');
    }
    buffer.write(digits[i]);
  }
  return buffer.toString();
}
