import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../decoding/payload_decoder.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'topic_tree.dart';
import 'topic_tree_controller.dart';

// Space before the first indent guide, in front of the root's chevron
const double _treeGutter = 4;

// Topic tree area: one line per visible node, virtualized (spec 03-tree §3)
class TopicTreeView extends ConsumerStatefulWidget {
  const TopicTreeView({super.key});

  @override
  ConsumerState<TopicTreeView> createState() => _TopicTreeViewState();
}

class _TopicTreeViewState extends ConsumerState<TopicTreeView> {
  final ScrollController _scroll = ScrollController();
  final FocusNode _focus = FocusNode(debugLabel: 'topic tree');

  @override
  void dispose() {
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Keep the selected line on screen when the selection moves
    ref.listen<TopicTreeState>(topicTreeProvider, (previous, next) {
      if (identical(previous?.selected, next.selected)) {
        return;
      }
      _reveal(next.selectedIndex);
    });
    final tree = ref.watch(topicTreeProvider);
    final colors = Theme.of(context).extension<AppColors>()!;

    // No session: empty area with a hint
    if (tree.root == null) {
      return Center(
        child: Text(
          'Connect to a broker to see its topics',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: Tokens.treeFontSize, color: colors.muted),
        ),
      );
    }

    // Line index of each node, so rows keep their state when lines shift
    final indexOf = <TopicNode, int>{};
    for (var i = 0; i < tree.rows.length; i++) {
      indexOf[tree.rows[i].node] = i;
    }
    final controller = ref.read(topicTreeProvider.notifier);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (node, event) => _onKey(event, controller),
      child: Scrollbar(
        controller: _scroll,
        thumbVisibility: true,
        child: ListView.builder(
          controller: _scroll,
          padding: const EdgeInsets.only(left: 4, top: 4, bottom: 16),
          itemExtent: Tokens.treeRowHeight,
          itemCount: tree.rows.length,
          findChildIndexCallback: (key) => indexOf[(key as ObjectKey).value],
          itemBuilder: (context, index) {
            final row = tree.rows[index];
            return _TreeLine(
              key: ObjectKey(row.node),
              row: row,
              decoder: controller.decoder,
              selected: identical(row.node, tree.selected),
              lastUpdateMs: row.node.lastUpdateMs,
              // Filter text, bolded in the name
              highlight: tree.filter.trim(),
              onTap: () {
                _focus.requestFocus();
                controller.tap(row.node);
              },
            );
          },
        ),
      ),
    );
  }

  // Arrow keys move the selection and open or close nodes
  KeyEventResult _onKey(KeyEvent event, TopicTreeController controller) {
    // Key presses and repeats only
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      controller.selectNext();
    } else if (key == LogicalKeyboardKey.arrowUp) {
      controller.selectPrevious();
    } else if (key == LogicalKeyboardKey.arrowRight) {
      controller.expandOrNext();
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      controller.collapseOrParent();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // Scroll just enough to show a line
  void _reveal(int index) {
    // Hidden selection or list not laid out yet
    if (index < 0 || !_scroll.hasClients) {
      return;
    }
    final position = _scroll.position;
    final top = index * Tokens.treeRowHeight;
    final bottom = top + Tokens.treeRowHeight + 8;
    if (top < position.pixels) {
      _scroll.jumpTo(top);
    } else if (bottom > position.pixels + position.viewportDimension) {
      _scroll.jumpTo((bottom - position.viewportDimension).clamp(0, position.maxScrollExtent));
    }
  }
}

// One line: indent guides, chevron, name, counters, value, retained mark, activity dot, copy button
class _TreeLine extends StatefulWidget {
  const _TreeLine({
    super.key,
    required this.row,
    required this.decoder,
    required this.selected,
    required this.lastUpdateMs,
    required this.onTap,
    required this.highlight,
  });

  final TreeRow row;
  final PayloadDecoder decoder;
  final bool selected;

  // Copied from the mutable node so a change is visible in didUpdateWidget
  final int lastUpdateMs;
  final VoidCallback onTap;

  // Filter text to bold in the name, empty for none
  final String highlight;

  @override
  State<_TreeLine> createState() => _TreeLineState();
}

class _TreeLineState extends State<_TreeLine> with SingleTickerProviderStateMixin {
  // Activity dot: 0 right after a message, 1 once it is older than treeBlinkMaxAge
  late final AnimationController _fade = AnimationController(vsync: this, duration: Tokens.treeBlinkMaxAge);
  bool _hovered = false;
  bool _reduceMotion = false;

  // Message time the fade was last started for
  int _syncedMs = -1;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Reduced motion comes from the media query, so it is read here
    final reduce = MediaQuery.disableAnimationsOf(context);
    final changed = reduce != _reduceMotion || widget.lastUpdateMs != _syncedMs;
    _reduceMotion = reduce;
    if (changed) {
      _syncFade();
    }
  }

  @override
  void didUpdateWidget(_TreeLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // New message on this node or below
    if (widget.lastUpdateMs != oldWidget.lastUpdateMs) {
      _syncFade();
    }
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  // Start the dot at the age of the last message, so it is gone treeBlinkMaxAge after it
  void _syncFade() {
    _syncedMs = widget.lastUpdateMs;
    final maxAge = Tokens.treeBlinkMaxAge.inMilliseconds;
    final age = DateTime.now().millisecondsSinceEpoch - widget.lastUpdateMs;

    // No message yet, reduced motion, or message too old: no dot
    if (widget.lastUpdateMs == 0 || _reduceMotion || age >= maxAge) {
      _fade.stop();
      _fade.value = 1;
      return;
    }

    // Fade on from the current age
    final start = (age / maxAge).clamp(0.0, 1.0).toDouble();
    _fade.forward(from: start);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<AppColors>()!;
    final primary = theme.colorScheme.primary;
    return SizedBox(
      height: Tokens.treeRowHeight,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTapDown: (details) => _showMenu(details.globalPosition),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 6),
            decoration: BoxDecoration(
              color: _background(colors),
              borderRadius: BorderRadius.circular(Tokens.radius),
            ),
            child: Stack(
              children: [
                // Indent guides behind the content, one per ancestor
                if (widget.row.depth > 0)
                  Positioned.fill(
                    child: CustomPaint(painter: _GuidePainter(depth: widget.row.depth, color: colors.line)),
                  ),
                // Line content over the full width, the value capped at its share
                Positioned.fill(
                  child: LayoutBuilder(
                    builder: (context, constraints) => _lineContent(constraints.maxWidth, colors),
                  ),
                ),
                // Accent bar on the selected line
                if (widget.selected)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: 2,
                    child: ColoredBox(color: primary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Row content, left to right
  Widget _lineContent(double width, AppColors colors) {
    final node = widget.row.node;
    return Row(
      children: [
        // Indent per level
        SizedBox(width: _treeGutter + widget.row.depth * Tokens.treeIndent),
        // Chevron column, empty for a leaf
        _chevron(colors),
        // Name, bold for a node with children
        Flexible(
          child: Text.rich(
            _nameSpan(colors),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        // Counters of a closed node
        if (node.hasChildren && !widget.row.expanded)
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: _counts(node, colors),
          ),
        // Space that pushes the value to the right
        const Spacer(),
        // Format badge and value, capped at 52 % of the line
        if (node.hasValue) _valueWidget(node, colors, width * 0.52),
        // Retained mark
        if (node.retain) _retainedMark(colors),
        // Activity dot, in a slot of fixed width
        _activitySlot(colors),
        // Copy button, only under the pointer
        if (_hovered) _copyButton(colors),
      ],
    );
  }

  // Expander: a chevron turned down when open, empty for a leaf
  Widget _chevron(AppColors colors) {
    // Leaf: empty column so the names line up
    if (!widget.row.node.hasChildren) {
      return const SizedBox(width: Tokens.treeChevronWidth, height: Tokens.treeRowHeight);
    }

    // Quarter turn when open
    var turns = 0.0;
    if (widget.row.expanded) {
      turns = 0.25;
    }
    return SizedBox(
      width: Tokens.treeChevronWidth,
      height: Tokens.treeRowHeight,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: Center(
          child: AnimatedRotation(
            turns: turns,
            duration: Tokens.expand,
            child: Icon(Icons.chevron_right_rounded, size: 16, color: colors.muted),
          ),
        ),
      ),
    );
  }

  // Name in the interface font, with the filter text in bold accent
  TextSpan _nameSpan(AppColors colors) {
    final node = widget.row.node;
    final primary = Theme.of(context).colorScheme.primary;
    var nameColor = colors.ink;
    if (widget.selected) {
      nameColor = primary;
    }
    var weight = FontWeight.w500;
    if (node.hasChildren) {
      weight = FontWeight.w600;
    }
    final style = TextStyle(fontSize: Tokens.treeFontSize, fontWeight: weight, color: nameColor, height: 1.1);

    // No filter text, or no match in this name
    final name = node.name;
    final start = _matchStart(name, widget.highlight);
    if (start < 0) {
      return TextSpan(text: name, style: style);
    }
    final end = start + widget.highlight.length;
    return TextSpan(
      style: style,
      children: [
        TextSpan(text: name.substring(0, start)),
        TextSpan(
          text: name.substring(start, end),
          style: style.copyWith(fontWeight: FontWeight.w700, color: primary),
        ),
        TextSpan(text: name.substring(end)),
      ],
    );
  }

  // Counters of a closed node: topics and messages of its subtree
  Widget _counts(TopicNode node, AppColors colors) {
    final topics = _plural(node.subtreeTopics, 'topic');
    final messages = _plural(node.subtreeMessages, 'message');
    return Tooltip(
      message: '$topics, $messages',
      child: Text(
        '${_grouped(node.subtreeTopics)} · ${_grouped(node.subtreeMessages)}',
        style: TextStyle(
          fontSize: 11,
          color: colors.faint,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  // Format badge and value, the whole group no wider than the row share
  Widget _valueWidget(TopicNode node, AppColors colors, double maxWidth) {
    final decoded = node.decodedWith(widget.decoder);
    final format = decoded.format;
    final parts = <Widget>[];

    // Badge naming the format the value was decoded from
    if (format != null) {
      parts.add(_FormatBadge(label: format.badge, failed: !decoded.isDecoded, colors: colors));
      parts.add(const SizedBox(width: 6));
    }

    // Value preview, one line, ellipsized
    parts.add(
      Text(
        node.previewWith(widget.decoder),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: Tokens.monoFontFamily,
          fontFamilyFallback: Tokens.monoFontFallback,
          fontSize: Tokens.payloadFontSize,
          color: _valueColor(decoded, colors),
          height: 1.2,
        ),
      ),
    );
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Row(mainAxisSize: MainAxisSize.min, children: parts),
    );
  }

  // Small R after a retained value
  Widget _retainedMark(AppColors colors) {
    return Tooltip(
      message: 'Retained',
      child: Container(
        margin: const EdgeInsets.only(left: 6),
        padding: const EdgeInsets.symmetric(horizontal: 3),
        decoration: BoxDecoration(
          border: Border.all(color: colors.line),
          borderRadius: BorderRadius.circular(3),
        ),
        child: Text('R', style: TextStyle(fontSize: 10, color: colors.faint, height: 1.3)),
      ),
    );
  }

  // Activity dot at the far right, fading out; the slot keeps its width
  Widget _activitySlot(AppColors colors) {
    return SizedBox(
      width: 14,
      child: AnimatedBuilder(
        animation: _fade,
        builder: (context, child) {
          // Hidden: no message yet, reduced motion, or message too old
          if (_reduceMotion || _fade.value >= 1) {
            return const SizedBox.shrink();
          }
          return Opacity(
            opacity: 1 - _fade.value,
            child: Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: colors.activity, shape: BoxShape.circle),
            ),
          );
        },
      ),
    );
  }

  // Copy button under the pointer, copies the topic path
  Widget _copyButton(AppColors colors) {
    return IconButton(
      tooltip: 'Copy topic',
      icon: Icon(Icons.content_copy_outlined, size: 14, color: colors.muted),
      onPressed: () => _copy(widget.row.node.path),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      constraints: const BoxConstraints.tightFor(width: 20, height: 20),
    );
  }

  // Right-click menu: copy the topic path or its value
  Future<void> _showMenu(Offset at) async {
    final node = widget.row.node;
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final position = RelativeRect.fromRect(Rect.fromLTWH(at.dx, at.dy, 0, 0), Offset.zero & overlay.size);
    final choice = await showMenu<String>(
      context: context,
      position: position,
      items: [
        const PopupMenuItem<String>(value: 'topic', child: Text('Copy topic')),
        PopupMenuItem<String>(
          value: 'value',
          enabled: node.hasValue,
          child: const Text('Copy value'),
        ),
      ],
    );

    // Dismissed without a choice
    if (choice == null) {
      return;
    }

    // Topic path
    if (choice == 'topic') {
      _copy(node.path);
      return;
    }

    // Value preview
    _copy(node.previewWith(widget.decoder));
  }

  // Put text on the clipboard
  void _copy(String text) {
    Clipboard.setData(ClipboardData(text: text));
  }

  // Selected wins over hover
  Color _background(AppColors colors) {
    // Selected line
    if (widget.selected) {
      return colors.accentSoft;
    }

    // Hovered line
    if (_hovered) {
      return colors.hover;
    }
    return Colors.transparent;
  }
}

// One 1 px line per ancestor, centred on its chevron column
class _GuidePainter extends CustomPainter {
  const _GuidePainter({required this.depth, required this.color});

  final int depth;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var i = 0; i < depth; i++) {
      final x = _treeGutter + i * Tokens.treeIndent + Tokens.treeIndent / 2 + 0.5;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(_GuidePainter oldDelegate) {
    return oldDelegate.depth != depth || oldDelegate.color != color;
  }
}

// Small tag on a decoded value: the format, in the warning color when decoding failed (spec 03-tree §9)
class _FormatBadge extends StatelessWidget {
  const _FormatBadge({required this.label, required this.failed, required this.colors});

  final String label;
  final bool failed;
  final AppColors colors;

  @override
  Widget build(BuildContext context) {
    var foreground = colors.muted;
    var border = colors.line;
    if (failed) {
      foreground = colors.warn;
      border = colors.warn;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        border: Border.all(color: border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: Tokens.treeBadgeFontSize, color: foreground, height: 1.3, fontWeight: FontWeight.w600),
      ),
    );
  }
}

// Colour of a value by its type: number, boolean, string, binary; JSON objects and arrays muted
Color _valueColor(DecodedPayload decoded, AppColors colors) {
  // Binary bytes
  if (decoded.kind == PayloadKind.binary) {
    return colors.warn;
  }

  // Decoded JSON: by the parsed type
  if (decoded.kind == PayloadKind.json) {
    return _jsonColor(decoded.json, colors);
  }

  // Plain text that reads as a number or a boolean
  final text = (decoded.text ?? '').trim();
  if (num.tryParse(text) != null) {
    return colors.valueNumber;
  }
  if (text == 'true' || text == 'false') {
    return colors.valueBool;
  }
  return colors.valueString;
}

// Colour of a parsed JSON value
Color _jsonColor(Object? json, AppColors colors) {
  // Number
  if (json is num) {
    return colors.valueNumber;
  }

  // Boolean
  if (json is bool) {
    return colors.valueBool;
  }

  // String
  if (json is String) {
    return colors.valueString;
  }

  // Object, array or null
  return colors.muted;
}

// Index of the filter text in the name, ignoring case; -1 when absent
int _matchStart(String name, String highlight) {
  // No filter text
  if (highlight.isEmpty) {
    return -1;
  }
  final lowerName = name.toLowerCase();
  final lowerHighlight = highlight.toLowerCase();

  // Case folding changed the lengths, positions would not line up
  if (lowerName.length != name.length || lowerHighlight.length != highlight.length) {
    return -1;
  }
  return lowerName.indexOf(lowerHighlight);
}

// Count with thin spaces as thousands separators: 53 210
String _grouped(int value) {
  final digits = value.toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    // Thin space before each group of three
    if (i > 0 && remaining % 3 == 0) {
      out.write(' ');
    }
    out.write(digits[i]);
  }
  return out.toString();
}

// "1 topic", "0 topics", "3 topics"
String _plural(int count, String word) {
  if (count == 1) {
    return '1 $word';
  }
  return '${_grouped(count)} ${word}s';
}
