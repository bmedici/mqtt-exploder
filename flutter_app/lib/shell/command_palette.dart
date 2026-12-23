import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_commands.dart';
import '../connections/state/connections_controller.dart';
import '../connections/ui/dialog_common.dart';
import '../settings/preferences_dialog.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../tree/topic_tree_controller.dart';
import 'layout_state.dart';

// Opens the command palette (⌘K) over the window, top-aligned
Future<void> showCommandPalette(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _CommandPalette(ref: ref, outer: context),
  );
}

// One line of the palette: an action or a topic
class _Entry {
  const _Entry({required this.label, required this.run, this.shortcut, this.highlight = ''});

  // Text shown; the topic path for topics
  final String label;

  // Runs the line, closing the palette first
  final VoidCallback run;

  // Shortcut shown on the right, when there is one
  final String? shortcut;

  // Query to bold inside the label (topics)
  final String highlight;
}

class _CommandPalette extends StatefulWidget {
  const _CommandPalette({required this.ref, required this.outer});

  // Reads and actions of the app, from the caller
  final WidgetRef ref;

  // Caller's context, for the follow-up dialogs
  final BuildContext outer;

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  final TextEditingController _text = TextEditingController();
  late final FocusNode _focus = FocusNode(debugLabel: 'command palette', onKeyEvent: _onKey);
  final List<GlobalKey> _keys = [];
  int _highlight = 0;

  // Lines of the last build, in display order
  List<_Entry> _entries = const [];

  @override
  void initState() {
    super.initState();
    _text.addListener(_onQueryChanged);
  }

  @override
  void dispose() {
    _text.removeListener(_onQueryChanged);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final query = _text.text;
    final actions = _actions(query, widget.ref, widget.outer);
    final topics = _topics(query, widget.ref);

    // Flat list drives the keyboard
    _entries = [...actions, ...topics];
    _ensureKeys(_entries.length);
    if (_highlight >= _entries.length) {
      _highlight = 0;
    }

    // Groups with their headers
    final rows = <Widget>[];
    var index = _addSection(rows, 'Actions', actions, 0, colors);
    _addSection(rows, 'Topics', topics, index, colors);

    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.fromLTRB(24, 80, 24, 24),
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.radiusCard),
        side: BorderSide(color: colors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _searchField(colors),
            Divider(height: 1, color: colors.line),
            _body(rows, colors),
          ],
        ),
      ),
    );
  }

  // Search field with the list keys
  Widget _searchField(AppColors colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      child: Row(
        children: [
          Icon(Icons.search_rounded, size: 16, color: colors.faint),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _text,
              focusNode: _focus,
              autofocus: true,
              style: TextStyle(fontSize: 14, color: colors.ink),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                hintText: 'Search or run a command',
                hintStyle: TextStyle(fontSize: 14, color: colors.faint),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Scrollable list, or a notice when nothing matches
  Widget _body(List<Widget> rows, AppColors colors) {
    // Nothing matches
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text('No match', style: TextStyle(fontSize: 13, color: colors.muted)),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 360),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: rows),
      ),
    );
  }

  // Header and lines of one group; returns the next line index
  int _addSection(List<Widget> rows, String title, List<_Entry> entries, int start, AppColors colors) {
    // Empty group: no header
    if (entries.isEmpty) {
      return start;
    }
    rows.add(
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
        child: Text(
          title,
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: colors.muted),
        ),
      ),
    );
    var index = start;
    for (final entry in entries) {
      rows.add(_row(entry, index, colors));
      index++;
    }
    return index;
  }

  // One line: label, shortcut on the right, highlighted when current
  Widget _row(_Entry entry, int index, AppColors colors) {
    final active = index == _highlight;
    final labelStyle = TextStyle(fontSize: 13, color: colors.ink);
    final boldStyle = labelStyle.copyWith(fontWeight: FontWeight.w700);
    final shortcut = entry.shortcut;
    return Padding(
      key: _keys[index],
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: InkWell(
        borderRadius: BorderRadius.circular(Tokens.radiusControl),
        onTap: entry.run,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: _fill(active, colors),
            borderRadius: BorderRadius.circular(Tokens.radiusControl),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: _spans(entry.label, entry.highlight, labelStyle, boldStyle)),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (shortcut != null) ...[
                const SizedBox(width: 12),
                Text(shortcut, style: TextStyle(fontSize: 12, color: colors.faint)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Selection fill of a line
  Color? _fill(bool active, AppColors colors) {
    // Not the current line: no fill
    if (!active) {
      return null;
    }
    return colors.accentSoft;
  }

  // Query the list is filtered on
  void _onQueryChanged() {
    setState(() {
      _highlight = 0;
    });
  }

  // Keys of the list lines, grown as needed
  void _ensureKeys(int count) {
    while (_keys.length < count) {
      _keys.add(GlobalKey());
    }
  }

  // Arrows move, Enter runs, Escape closes
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    // Key release: nothing to do
    if (event is KeyUpEvent) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowDown) {
      _move(1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.arrowUp) {
      _move(-1);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter) {
      _runHighlighted();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.escape) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // Move the highlight within the list
  void _move(int delta) {
    final count = _entries.length;
    // Nothing to highlight
    if (count == 0) {
      return;
    }
    var next = _highlight + delta;
    if (next < 0) {
      next = 0;
    }
    if (next >= count) {
      next = count - 1;
    }
    setState(() {
      _highlight = next;
    });
    _scrollToHighlight();
  }

  // Keep the highlighted line visible
  void _scrollToHighlight() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // Palette closed meanwhile
      if (!mounted) {
        return;
      }
      final context = _keys[_highlight].currentContext;
      // Line not built
      if (context == null) {
        return;
      }
      Scrollable.ensureVisible(context, duration: const Duration(milliseconds: 80), alignment: 0.5);
    });
  }

  // Run the highlighted line
  void _runHighlighted() {
    // Nothing listed
    if (_entries.isEmpty) {
      return;
    }
    _entries[_highlight].run();
  }

  // Close the palette, then run the action
  void _invoke(VoidCallback action) {
    Navigator.of(context).pop();
    action();
  }

  // Actions matching the query, plus Filter topics for any typed text
  List<_Entry> _actions(String query, WidgetRef ref, BuildContext outer) {
    final needle = query.trim().toLowerCase();
    final all = <_Entry>[];

    // One line per saved profile
    for (final profile in ref.read(connectionsControllerProvider).profiles) {
      all.add(
        _Entry(
          label: 'Connect to ${profile.displayName}',
          run: () => _invoke(() => requestConnect(outer, ref, profile)),
        ),
      );
    }

    // Only while a session is active or opening
    if (canDisconnect(ref)) {
      all.add(_Entry(label: 'Disconnect', shortcut: '⇧⌘D', run: () => _invoke(() => disconnect(ref))));
    }
    all.add(
      _Entry(
        label: 'Edit connections…',
        shortcut: '⇧⌘O',
        run: () => _invoke(() => manageConnections(ref, outer)),
      ),
    );
    all.add(
      _Entry(
        label: 'Toggle side panel',
        shortcut: '⌘⌥S',
        run: () => _invoke(() => ref.read(layoutProvider.notifier).toggleSidePanel()),
      ),
    );
    all.add(
      _Entry(
        label: 'Toggle debug log',
        shortcut: '⌘⇧L',
        run: () => _invoke(() => ref.read(layoutProvider.notifier).toggleLog()),
      ),
    );
    all.add(
      _Entry(
        label: 'Preferences…',
        shortcut: '⌘,',
        run: () => _invoke(() => showPreferencesDialog(outer)),
      ),
    );

    // Keep the actions whose label matches
    final shown = all.where((e) => e.label.toLowerCase().contains(needle)).toList();

    // Typed text: filter the tree with it
    if (needle.isNotEmpty) {
      shown.add(
        _Entry(
          label: 'Filter topics',
          run: () => _invoke(() => ref.read(topicTreeProvider.notifier).setFilter(query)),
        ),
      );
    }
    return shown;
  }

  // Topics whose path contains the query, from two characters on
  List<_Entry> _topics(String query, WidgetRef ref) {
    final root = ref.read(topicTreeProvider).root;
    final needle = query.trim();
    // No tree, or query too short
    if (root == null || needle.length < 2) {
      return const [];
    }
    final nodes = searchTopics(root, needle);
    return [
      for (final node in nodes)
        _Entry(
          label: node.path,
          highlight: needle,
          run: () => _invoke(() => ref.read(topicTreeProvider.notifier).reveal(node)),
        ),
    ];
  }
}

// Text split into plain and bold runs around each occurrence of the query
List<TextSpan> _spans(String text, String query, TextStyle plain, TextStyle bold) {
  final spans = <TextSpan>[];
  final lower = text.toLowerCase();
  final needle = query.toLowerCase();
  var start = 0;

  // Empty query: one plain run
  if (needle.isEmpty) {
    return [TextSpan(text: text, style: plain)];
  }
  while (true) {
    final at = lower.indexOf(needle, start);
    // No more occurrences
    if (at < 0) {
      break;
    }
    if (at > start) {
      spans.add(TextSpan(text: text.substring(start, at), style: plain));
    }
    spans.add(TextSpan(text: text.substring(at, at + needle.length), style: bold));
    start = at + needle.length;
  }

  // Rest of the text
  if (start < text.length) {
    spans.add(TextSpan(text: text.substring(start), style: plain));
  }
  return spans;
}
