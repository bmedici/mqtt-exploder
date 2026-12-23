import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../decoding/json_highlight.dart';
import '../decoding/payload_decoder.dart';
import '../decoding/payload_text.dart';
import '../settings/preferences.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import '../tree/topic_tree.dart';
import '../tree/topic_tree_controller.dart';

const TextStyle _mono = TextStyle(
  fontFamily: 'Menlo',
  fontFamilyFallback: ['Consolas', 'monospace'],
  fontSize: Tokens.payloadFontSize,
);

// Panel width from which the facts sit on two columns
const double _twoColumnsMinWidth = 300;

// Details tab: the selected topic, its technical facts, and its payload as received and decoded
class DetailsPanel extends ConsumerWidget {
  const DetailsPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Rebuild on a new selection, a new message on it, or new decoding settings
    final node = ref.watch(topicTreeProvider.select((s) => s.selected));
    ref.watch(topicTreeProvider.select((s) => s.selected?.messages));
    ref.watch(preferencesProvider);
    final colors = Theme.of(context).extension<AppColors>()!;

    // Nothing selected
    if (node == null) {
      return Center(child: Text('Select a topic to see its details', style: TextStyle(color: colors.textSecondary)));
    }

    // Node without a value of its own
    if (!node.hasValue) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _TopicHeader(node: node),
            const SizedBox(height: 6),
            Text('No value on this topic', style: TextStyle(color: colors.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            _FactGrid(facts: [
              _Fact('Topics below', '${node.subtreeTopics}'),
              _Fact('Messages below', '${node.subtreeMessages}'),
            ]),
          ],
        ),
      );
    }

    // Node with a value: header, then the payload tabs
    final decoded = node.decodedWith(ref.read(topicTreeProvider.notifier).decoder);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _TopicHeader(node: node),
          const SizedBox(height: 6),
          _Tags(node: node, decoded: decoded),
          const SizedBox(height: 6),
          _FactGrid(facts: _factsOf(node, decoded)),
          // Decoding failure
          if (decoded.error != null) ...[
            const SizedBox(height: 4),
            Text(
              'Not decoded as ${decoded.format?.label}: ${decoded.error}',
              style: TextStyle(color: colors.warning, fontSize: 12),
            ),
          ],
          const SizedBox(height: 4),
          Expanded(child: _PayloadTabs(decoded: decoded)),
        ],
      ),
    );
  }

  // Size, count, time and detection of a node with a value
  static List<_Fact> _factsOf(TopicNode node, DecodedPayload decoded) {
    // Raw size, with the decoded one when something was decoded
    var size = formatSize(decoded.raw.length);
    if (decoded.isDecoded) {
      size = '$size → ${formatSize(decoded.bytes.length)}';
    }
    final facts = [
      _Fact('Size', size),
      _Fact('Messages', '${node.messages}'),
      _Fact('Received', _timeOf(node.lastUpdateMs)),
    ];

    // How the format was chosen
    if (decoded.format != null) {
      if (decoded.source == DetectionSource.rule) {
        facts.add(_Fact('Rule', decoded.rulePattern ?? '', mono: true));
      } else {
        facts.add(const _Fact('Detected', 'by signature'));
      }
    }
    return facts;
  }
}

// Topic path, selectable
class _TopicHeader extends StatelessWidget {
  const _TopicHeader({required this.node});

  final TopicNode node;

  @override
  Widget build(BuildContext context) {
    var path = node.path;
    // Root: the broker itself
    if (node.isRoot) {
      path = node.name;
    }
    return SelectableText(path, style: _mono.copyWith(fontWeight: FontWeight.bold, fontSize: 13));
  }
}

// Short tags: format, content kind, QoS, retained
class _Tags extends StatelessWidget {
  const _Tags({required this.node, required this.decoded});

  final TopicNode node;
  final DecodedPayload decoded;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final colors = Theme.of(context).extension<AppColors>()!;
    final tags = <Widget>[];

    // Format, in the warning color when decoding failed
    final format = decoded.format;
    if (format != null) {
      var background = scheme.tertiaryContainer;
      var foreground = scheme.onTertiaryContainer;
      if (!decoded.isDecoded) {
        background = colors.warning;
        foreground = Colors.black;
      }
      tags.add(_Tag(label: format.label, background: background, foreground: foreground));
    }

    // Content kind, QoS, retained
    final neutral = scheme.surfaceContainerHighest;
    final onNeutral = scheme.onSurfaceVariant;
    tags.add(_Tag(label: _kindLabel(decoded.kind), background: neutral, foreground: onNeutral));
    tags.add(_Tag(label: 'QoS ${node.qos}', background: neutral, foreground: onNeutral));
    if (node.retain) {
      tags.add(_Tag(label: 'retained', background: neutral, foreground: onNeutral));
    }
    return Wrap(spacing: 4, runSpacing: 4, children: tags);
  }
}

// One rounded tag
class _Tag extends StatelessWidget {
  const _Tag({required this.label, required this.background, required this.foreground});

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(3)),
      child: Text(label, style: TextStyle(fontSize: 11, color: foreground, fontWeight: FontWeight.w600)),
    );
  }
}

// One label and its value
class _Fact {
  const _Fact(this.label, this.value, {this.mono = false});

  final String label;
  final String value;

  // Value shown in monospace (patterns)
  final bool mono;
}

// Facts as "label value" cells, two per line when the panel is wide enough
class _FactGrid extends StatelessWidget {
  const _FactGrid({required this.facts});

  final List<_Fact> facts;

  @override
  Widget build(BuildContext context) {
    final secondary = Theme.of(context).extension<AppColors>()!.textSecondary;
    return LayoutBuilder(
      builder: (context, constraints) {
        // Narrow panel: one fact per line
        var columns = 1;
        if (constraints.maxWidth >= _twoColumnsMinWidth) {
          columns = 2;
        }
        final lines = <Widget>[];
        for (var i = 0; i < facts.length; i += columns) {
          final cells = <Widget>[];
          for (var c = 0; c < columns; c++) {
            final index = i + c;
            Widget cell = const SizedBox.shrink();
            if (index < facts.length) {
              cell = _cell(facts[index], secondary);
            }
            cells.add(Expanded(child: cell));
          }
          lines.add(Padding(padding: const EdgeInsets.only(bottom: 2), child: Row(children: cells)));
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: lines);
      },
    );
  }

  // "Label value" on one line, the value cut when too long
  Widget _cell(_Fact fact, Color secondary) {
    var valueStyle = const TextStyle(fontSize: 12);
    if (fact.mono) {
      valueStyle = _mono;
    }
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${fact.label}  ', style: TextStyle(color: secondary, fontSize: 12)),
          TextSpan(text: fact.value, style: valueStyle),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}

// RAW and DECODED views of the payload; texts kept until the payload or the theme changes
class _PayloadTabs extends StatefulWidget {
  const _PayloadTabs({required this.decoded});

  final DecodedPayload decoded;

  @override
  State<_PayloadTabs> createState() => _PayloadTabsState();
}

class _PayloadTabsState extends State<_PayloadTabs> {
  DecodedPayload? _for;
  Brightness? _brightness;
  TextSpan _raw = const TextSpan();
  TextSpan _decoded = const TextSpan();

  // Spans of the current payload, built once per payload and brightness
  void _refresh(Brightness brightness) {
    // Same payload and theme as last build
    if (identical(_for, widget.decoded) && _brightness == brightness) {
      return;
    }
    _for = widget.decoded;
    _brightness = brightness;
    _raw = TextSpan(text: rawTextOf(widget.decoded.raw, maxBytes: Tokens.payloadDisplayMax));

    // JSON colored, anything else plain
    final text = decodedTextOf(widget.decoded, maxBytes: Tokens.payloadDisplayMax);
    if (widget.decoded.kind == PayloadKind.json) {
      _decoded = highlightJson(text, JsonPalette.of(brightness));
    } else {
      _decoded = TextSpan(text: text);
    }
  }

  @override
  Widget build(BuildContext context) {
    _refresh(Theme.of(context).brightness);
    return DefaultTabController(
      length: 2,
      initialIndex: 1,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Tab bar, left aligned
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Raw', height: 32),
              Tab(text: 'Decoded', height: 32),
            ],
          ),
          // Tab bodies
          Expanded(
            child: TabBarView(
              children: [
                _PayloadText(span: _raw),
                _PayloadText(span: _decoded),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// Monospace payload, selectable and scrollable
class _PayloadText extends StatelessWidget {
  const _PayloadText({required this.span});

  final TextSpan span;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: SelectableText.rich(span, style: _mono),
    );
  }
}

// Name of a content kind
String _kindLabel(PayloadKind kind) {
  switch (kind) {
    case PayloadKind.empty:
      return 'empty';
    case PayloadKind.json:
      return 'JSON';
    case PayloadKind.text:
      return 'text';
    case PayloadKind.binary:
      return 'binary';
  }
}

// Local time with milliseconds, e.g. 14:03:27.512
String _timeOf(int epochMs) {
  // Never received
  if (epochMs == 0) {
    return '—';
  }
  final t = DateTime.fromMillisecondsSinceEpoch(epochMs);
  String two(int v) => v.toString().padLeft(2, '0');
  final ms = t.millisecond.toString().padLeft(3, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.$ms';
}
