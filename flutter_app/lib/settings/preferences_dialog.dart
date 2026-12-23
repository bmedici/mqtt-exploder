import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../decoding/payload_decoder.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';
import 'preferences.dart';

// Same size and line height in the pattern field and the format menu, so both boxes are as tall
const TextStyle _mono = TextStyle(fontFamily: 'Menlo', fontFamilyFallback: ['Consolas', 'monospace'], fontSize: 13, height: 1.2);
const TextStyle _menuText = TextStyle(fontSize: 13, height: 1.2);
const EdgeInsets _fieldPadding = EdgeInsets.symmetric(horizontal: 10, vertical: 10);
const InputDecorationThemeData _menuDecoration = InputDecorationThemeData(
  isDense: true,
  contentPadding: _fieldPadding,
  border: OutlineInputBorder(),
);

// Only one Preferences dialog at a time
bool _open = false;

// Shows the Preferences dialog; changes apply and save as they are made
Future<void> showPreferencesDialog(BuildContext context) async {
  // Already on screen
  if (_open) {
    return;
  }
  _open = true;
  try {
    await showDialog<void>(
      context: context,
      barrierColor: Tokens.scrim,
      builder: (context) => const PreferencesDialog(),
    );
  } finally {
    _open = false;
  }
}

// Tree auto-expand level, history clean-up, signature detection and the decoding rules
class PreferencesDialog extends ConsumerStatefulWidget {
  const PreferencesDialog({super.key});

  @override
  ConsumerState<PreferencesDialog> createState() => _PreferencesDialogState();
}

// One editable rule line; the key keeps its field when lines above are removed
class _RuleDraft {
  _RuleDraft(DecodeRule rule) : pattern = TextEditingController(text: rule.pattern), format = rule.format;

  final Key key = UniqueKey();
  final TextEditingController pattern;
  PayloadFormat format;

  DecodeRule get rule => DecodeRule(pattern.text, format);
}

class _PreferencesDialogState extends ConsumerState<PreferencesDialog> {
  late List<_RuleDraft> _rules;

  @override
  void initState() {
    super.initState();
    // Lines from the saved rules
    _rules = [for (final rule in ref.read(preferencesProvider).decodeRules) _RuleDraft(rule)];
  }

  @override
  void dispose() {
    for (final draft in _rules) {
      draft.pattern.dispose();
    }
    super.dispose();
  }

  // Push the edited lines to the preferences
  void _commit() {
    ref.read(preferencesProvider.notifier).setRules([for (final draft in _rules) draft.rule]);
    setState(() {});
  }

  // New empty line at the end
  void _addRule() {
    _rules.add(_RuleDraft(const DecodeRule('', PayloadFormat.gzip)));
    _commit();
  }

  // Drop one line
  void _removeRule(_RuleDraft draft) {
    _rules.remove(draft);
    draft.pattern.dispose();
    _commit();
  }

  // Back to the rules of first launch
  void _resetRules() {
    for (final draft in _rules) {
      draft.pattern.dispose();
    }
    _rules = [for (final rule in defaultDecodeRules) _RuleDraft(rule)];
    _commit();
  }

  @override
  Widget build(BuildContext context) {
    final preferences = ref.watch(preferencesProvider);
    final controller = ref.read(preferencesProvider.notifier);
    final colors = Theme.of(context).extension<AppColors>()!;
    final secondary = TextStyle(color: colors.textSecondary, fontSize: 12);
    return CallbackShortcuts(
      bindings: {
        // Esc closes
        const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(context).pop(),
      },
      child: Dialog(
        child: SizedBox(
          width: Tokens.dialogSize.width,
          height: Tokens.dialogSize.height + 150,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Title
                Text('Preferences', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 16),

                // Tree section
                Text('Topic tree', style: secondary.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    const Text('Open automatically down to'),
                    const SizedBox(width: 12),
                    DropdownMenu<int>(
                      width: 190,
                      initialSelection: preferences.autoExpandLevel,
                      requestFocusOnTap: false,
                      textStyle: _menuText,
                      inputDecorationTheme: const InputDecorationThemeData(
                        isDense: true,
                        contentPadding: _fieldPadding,
                        border: OutlineInputBorder(),
                      ),
                      dropdownMenuEntries: const [
                        DropdownMenuEntry(value: 0, label: 'Level 0 (root)'),
                        DropdownMenuEntry(value: 1, label: 'Level 1'),
                        DropdownMenuEntry(value: 2, label: 'Level 2'),
                      ],
                      onSelected: (level) {
                        if (level == null) {
                          return;
                        }
                        controller.setAutoExpandLevel(level);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // History section
                Text('Message history', style: secondary.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                // Clean-up steps, applied one after the other: age, then count
                Row(
                  children: [
                    const Text('Remove messages older than'),
                    const SizedBox(width: 12),
                    DropdownMenu<HistoryMaxAge>(
                      width: 130,
                      initialSelection: preferences.historyMaxAge,
                      requestFocusOnTap: false,
                      textStyle: _menuText,
                      inputDecorationTheme: _menuDecoration,
                      dropdownMenuEntries: [
                        for (final value in HistoryMaxAge.values) DropdownMenuEntry(value: value, label: value.label),
                      ],
                      onSelected: (value) {
                        if (value == null) {
                          return;
                        }
                        controller.setHistoryMaxAge(value);
                      },
                    ),
                    const SizedBox(width: 12),
                    const Text('then keep at most'),
                    const SizedBox(width: 12),
                    DropdownMenu<HistoryMaxMessages>(
                      width: 200,
                      initialSelection: preferences.historyMaxMessages,
                      requestFocusOnTap: false,
                      textStyle: _menuText,
                      inputDecorationTheme: _menuDecoration,
                      dropdownMenuEntries: [
                        for (final value in HistoryMaxMessages.values) DropdownMenuEntry(value: value, label: value.label),
                      ],
                      onSelected: (value) {
                        if (value == null) {
                          return;
                        }
                        controller.setHistoryMaxMessages(value);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Decoding section
                Text('Payload decoding', style: secondary.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(
                  'Each rule is a regular expression tested on the last segment of the topic; '
                  'the first match decodes the payload with its format.',
                  style: secondary,
                ),
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: preferences.detectSignatures,
                  title: const Text('Detect gzip, bzip2 and xz by their signature when no rule matches'),
                  onChanged: (value) => controller.setDetectSignatures(value ?? true),
                ),
                const SizedBox(height: 4),

                // Rule lines
                Expanded(
                  child: ListView(
                    children: [
                      for (final draft in _rules) _RuleLine(key: draft.key, draft: draft, onChanged: _commit, onRemove: () => _removeRule(draft)),
                    ],
                  ),
                ),

                // Rule actions, then close
                Row(
                  children: [
                    TextButton.icon(onPressed: _addRule, icon: const Icon(Icons.add_rounded, size: 18), label: const Text('Add rule')),
                    const SizedBox(width: 8),
                    TextButton(onPressed: _resetRules, child: const Text('Reset to defaults')),
                    const Spacer(),
                    FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Regex field, format menu and delete button
class _RuleLine extends StatelessWidget {
  const _RuleLine({super.key, required this.draft, required this.onChanged, required this.onRemove});

  final _RuleDraft draft;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Pattern
          Expanded(
            child: TextField(
              controller: draft.pattern,
              style: _mono,
              decoration: InputDecoration(
                isDense: true,
                contentPadding: _fieldPadding,
                border: const OutlineInputBorder(),
                hintText: r'\.gz$',
                errorText: _patternError(draft.pattern.text),
              ),
              onChanged: (_) => onChanged(),
            ),
          ),
          const SizedBox(width: 8),
          // Arrow between pattern and format
          const Padding(padding: EdgeInsets.only(top: 10), child: Text('→')),
          const SizedBox(width: 8),
          // Format: a menu anchored to the field, opening without animation
          DropdownMenu<PayloadFormat>(
            width: 170,
            initialSelection: draft.format,
            requestFocusOnTap: false,
            textStyle: _menuText,
            inputDecorationTheme: const InputDecorationThemeData(
              isDense: true,
              contentPadding: _fieldPadding,
              border: OutlineInputBorder(),
            ),
            dropdownMenuEntries: [
              for (final format in PayloadFormat.values) DropdownMenuEntry(value: format, label: format.label),
            ],
            onSelected: (format) {
              if (format == null) {
                return;
              }
              draft.format = format;
              onChanged();
            },
          ),
          // Delete
          IconButton(tooltip: 'Remove rule', visualDensity: VisualDensity.compact, icon: const Icon(Icons.delete_outline, size: 18), onPressed: onRemove),
        ],
      ),
    );
  }
}

// Message under an empty or invalid pattern
String? _patternError(String pattern) {
  // Empty: the rule never matches
  if (pattern.isEmpty) {
    return 'Empty: never matches';
  }
  try {
    RegExp(pattern);
    return null;
  } on FormatException {
    return 'Invalid regular expression';
  }
}
