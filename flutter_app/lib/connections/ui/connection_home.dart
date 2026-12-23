import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../mqtt/session_controller.dart';
import '../../shell/activity_log.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import '../model/certificate_file.dart';
import '../model/connection_profile.dart';
import '../model/connection_url.dart';
import '../model/subscription.dart';
import '../state/connections_controller.dart';
import '../state/profile_validation.dart';
import 'dialog_common.dart';

// Smallest and largest accepted certificate or key file
const int _minFileBytes = 64;
const int _maxFileBytes = 64 * 1024;

// Widths: list column share of the window, editor column, port field
const double _listShare = 0.34;
const double _listMinWidth = 220;
const double _listMaxWidth = 320;
const double _editorMaxWidth = 560;
const double _portWidth = 110;

// Tooltips of the QoS values
const _qosTips = {
  0: 'At most once',
  1: 'At least once',
  2: 'Exactly once',
};

// Transport choices of the segmented control
enum _Transport { tcp, tls, websocket, wss }

// Actions of the profile context menu
enum _ProfileAction { connect, delete }

// Protocol behind a transport choice
MqttProtocol _protocolOf(_Transport transport) {
  // WebSocket transports
  if (transport == _Transport.websocket || transport == _Transport.wss) {
    return MqttProtocol.ws;
  }
  return MqttProtocol.mqtt;
}

// TLS behind a transport choice
bool _tlsOf(_Transport transport) {
  return transport == _Transport.tls || transport == _Transport.wss;
}

// Transport choice matching a profile
_Transport _transportOf(ConnectionProfile profile) {
  for (final transport in _Transport.values) {
    final matches = _protocolOf(transport) == profile.protocol && _tlsOf(transport) == profile.tls;

    // Same protocol and TLS
    if (matches) {
      return transport;
    }
  }
  return _Transport.tcp;
}

// Empty text means absent value
String? nullIfEmpty(String value) {
  // Empty text
  if (value.isEmpty) {
    return null;
  }
  return value;
}

// Home of the connections: profiles on the left, the selected profile's editor on the right
class ConnectionHome extends ConsumerStatefulWidget {
  const ConnectionHome({super.key, this.onClose});

  // Closes the host sheet; Escape calls it when no attempt is running
  final VoidCallback? onClose;

  @override
  ConsumerState<ConnectionHome> createState() => _ConnectionHomeState();
}

class _ConnectionHomeState extends ConsumerState<ConnectionHome> {
  // Focus of the URL and subscription topic fields: Enter means "use this field" there
  final _urlFocus = FocusNode();
  final _topicFocus = FocusNode();

  // Captured in initState: ref is no longer usable in dispose
  late final ConnectionsController _connections;

  @override
  void initState() {
    super.initState();
    _connections = ref.read(connectionsControllerProvider.notifier);
  }

  @override
  void dispose() {
    // Write pending profile edits right away
    _connections.flush();
    _urlFocus.dispose();
    _topicFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(connectionsControllerProvider);
    final profile = state.selected;

    // Left column width follows the window, within its limits
    return LayoutBuilder(
      builder: (context, constraints) {
        final listWidth = _listWidth(constraints.maxWidth);
        return CallbackShortcuts(
          bindings: _bindings(),
          child: Focus(
            autofocus: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _listColumn(state, listWidth),
                Expanded(child: _editorColumn(state, profile)),
              ],
            ),
          ),
        );
      },
    );
  }

  // Share of the window for the list, clamped
  double _listWidth(double total) {
    final share = total * _listShare;

    // Below the minimum
    if (share < _listMinWidth) {
      return _listMinWidth;
    }

    // Above the maximum
    if (share > _listMaxWidth) {
      return _listMaxWidth;
    }
    return share;
  }

  // Left column: title, profiles, New connection at the bottom
  Widget _listColumn(ConnectionsState state, double width) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Container(
      width: width,
      decoration: BoxDecoration(
        color: colors.sunken,
        border: Border(right: BorderSide(color: colors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(
              'Connections',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: colors.ink),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: [
                for (final profile in state.profiles) _profileRow(profile, profile.id == state.selectedId),
              ],
            ),
          ),
          Divider(height: 1, color: colors.line),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _createProfile,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New connection'),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // One profile row: initials, name, host:port; tap selects, double tap connects, right click or long press opens the menu
  Widget _profileRow(ConnectionProfile profile, bool selected) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final scheme = Theme.of(context).colorScheme;
    Color background = Colors.transparent;

    // Selected row: accent tint
    if (selected) {
      background = colors.accentSoft;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: GestureDetector(
        onSecondaryTapDown: (details) {
          _openMenu(details.globalPosition, profile);
        },
        onLongPressStart: (details) {
          _openMenu(details.globalPosition, profile);
        },
        child: Material(
          color: background,
          borderRadius: BorderRadius.circular(Tokens.radiusControl),
          child: InkWell(
            borderRadius: BorderRadius.circular(Tokens.radiusControl),
            onTap: () {
              _select(profile);
            },
            onDoubleTap: () {
              _select(profile);
              requestConnect(context, ref, profile);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                children: [
                  // Initials in a round badge
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: colors.accentSoft, shape: BoxShape.circle),
                    child: Text(
                      _initials(profile.displayName),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: scheme.primary),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          profile.displayName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: colors.ink),
                        ),
                        Text(
                          _hostPort(profile),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: colors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Right column: close button when hosted in a sheet, then the editor or the empty state
  Widget _editorColumn(ConnectionsState state, ConnectionProfile? profile) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Close button, top right (sheet only)
        if (widget.onClose != null)
          Align(
            alignment: Alignment.centerRight,
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: IconButton(
                tooltip: 'Close (Esc)',
                icon: const Icon(Icons.close_rounded),
                onPressed: widget.onClose,
              ),
            ),
          ),
        Expanded(child: _editorBody(state, profile)),
      ],
    );
  }

  // Editor of the selected profile, or the empty state when there is none
  Widget _editorBody(ConnectionsState state, ConnectionProfile? profile) {
    // Nothing selected
    if (profile == null) {
      return _emptyState(state);
    }
    return _ProfileEditor(
      key: ValueKey(profile.id),
      profile: profile,
      urlFocus: _urlFocus,
      topicFocus: _topicFocus,
    );
  }

  // No profile at all: message and New connection; nothing while loading
  Widget _emptyState(ConnectionsState state) {
    // Still loading
    if (!state.loaded) {
      return const SizedBox.shrink();
    }

    // Profiles exist but none is selected
    if (state.profiles.isNotEmpty) {
      return const SizedBox.shrink();
    }
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('No connections yet', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _createProfile,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('New connection'),
          ),
        ],
      ),
    );
  }

  // Keyboard map of the whole screen (phase-1 §5.6)
  Map<ShortcutActivator, VoidCallback> _bindings() {
    return {
      const SingleActivator(LogicalKeyboardKey.enter): _onEnter,
      const SingleActivator(LogicalKeyboardKey.numpadEnter): _onEnter,
      const SingleActivator(LogicalKeyboardKey.escape): _onEscape,
      const SingleActivator(LogicalKeyboardKey.backspace, meta: true): _deleteSelected,
    };
  }

  // Enter connects, except in the URL and topic fields
  void _onEnter() {
    // URL or topic field: Enter is handled there
    if (_urlFocus.hasFocus || _topicFocus.hasFocus) {
      return;
    }
    final profile = ref.read(connectionsControllerProvider).selected;

    // No profile selected
    if (profile == null) {
      return;
    }
    requestConnect(context, ref, profile);
  }

  // Escape cancels a running attempt; otherwise closes the sheet when hosted in one
  void _onEscape() {
    final session = ref.read(sessionControllerProvider);

    // Running attempt: cancel it, keep the view
    if (session.isBusy) {
      ref.read(sessionControllerProvider.notifier).cancel();
      return;
    }
    widget.onClose?.call();
  }

  // ⌘⌫: delete the selected profile after confirmation
  void _deleteSelected() {
    final profile = ref.read(connectionsControllerProvider).selected;

    // No profile selected
    if (profile == null) {
      return;
    }
    confirmDelete(context, ref, profile);
  }

  // New empty profile, selected
  void _createProfile() {
    ref.read(connectionsControllerProvider.notifier).create();
  }

  // Select a profile from the list
  void _select(ConnectionProfile profile) {
    ref.read(connectionsControllerProvider.notifier).select(profile.id);
  }

  // Context menu at the pointer: Connect, Delete…
  Future<void> _openMenu(Offset position, ConnectionProfile profile) async {
    final colors = Theme.of(context).extension<AppColors>()!;
    _select(profile);
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final anchor = RelativeRect.fromRect(position & const Size(1, 1), Offset.zero & overlay.size);
    final action = await showMenu<_ProfileAction>(
      context: context,
      position: anchor,
      items: [
        const PopupMenuItem(value: _ProfileAction.connect, child: Text('Connect')),
        PopupMenuItem(
          value: _ProfileAction.delete,
          child: Text('Delete…', style: TextStyle(color: colors.error)),
        ),
      ],
    );

    // Dismissed, or the screen is gone
    if (action == null || !mounted) {
      return;
    }
    if (action == _ProfileAction.connect) {
      requestConnect(context, ref, profile);
      return;
    }
    confirmDelete(context, ref, profile);
  }

  // Host and port on one line; no host yet is said plainly
  String _hostPort(ConnectionProfile profile) {
    // No host yet
    if (profile.host.trim().isEmpty) {
      return 'No host';
    }
    return '${profile.host.trim()}:${profile.port}';
  }

  // Up to two initials of the display name
  String _initials(String name) {
    final words = name.trim().split(RegExp(r'[\s._\-/]+')).where((w) => w.isNotEmpty).toList();

    // Nothing to take letters from
    if (words.isEmpty) {
      return '?';
    }
    final buffer = StringBuffer();
    for (final word in words.take(2)) {
      buffer.write(word[0].toUpperCase());
    }
    return buffer.toString();
  }
}

// Editor of one profile: one scrolling column, then the footer (spec 02-connections §5.2)
class _ProfileEditor extends ConsumerStatefulWidget {
  const _ProfileEditor({
    super.key,
    required this.profile,
    required this.urlFocus,
    required this.topicFocus,
  });

  final ConnectionProfile profile;

  // Owned by the home screen: Enter in these fields does not connect
  final FocusNode urlFocus;
  final FocusNode topicFocus;

  @override
  ConsumerState<_ProfileEditor> createState() => _ProfileEditorState();
}

class _ProfileEditorState extends ConsumerState<_ProfileEditor> {
  final _urlText = TextEditingController();
  final _nameText = TextEditingController();
  final _hostText = TextEditingController();
  final _portText = TextEditingController();
  final _usernameText = TextEditingController();
  final _passwordText = TextEditingController();
  final _pathText = TextEditingController();
  final _clientIdText = TextEditingController();

  final _nameFocus = FocusNode();
  final _hostFocus = FocusNode();
  final _portFocus = FocusNode();
  final _usernameFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _pathFocus = FocusNode();
  final _clientIdFocus = FocusNode();

  String? _urlError;
  bool _obscurePassword = true;

  @override
  void initState() {
    super.initState();
    _syncTexts(widget.profile);
  }

  @override
  void didUpdateWidget(covariant _ProfileEditor oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Profile edited elsewhere: fields follow it, except the one being typed in
    _syncTexts(widget.profile);
  }

  @override
  void dispose() {
    for (final c in [_urlText, _nameText, _hostText, _portText, _usernameText, _passwordText, _pathText, _clientIdText]) {
      c.dispose();
    }
    for (final f in [_nameFocus, _hostFocus, _portFocus, _usernameFocus, _passwordFocus, _pathFocus, _clientIdFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final profile = widget.profile;
    final websocket = profile.protocol == MqttProtocol.ws;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: _editorMaxWidth),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Scrolling body
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _urlField(),
                      const SizedBox(height: 16),
                      _textField(
                        controller: _nameText,
                        focusNode: _nameFocus,
                        label: 'Name',
                        hint: 'My MQTT Connection',
                        onChanged: (v) => _edit((p) => p.copyWith(name: v)),
                      ),
                      const SizedBox(height: 16),
                      _transportField(profile),
                      const SizedBox(height: 16),
                      _hostPortRow(profile),
                      const SizedBox(height: 16),
                      _userPasswordRow(),

                      // Path only for WebSocket
                      if (websocket) ...[
                        const SizedBox(height: 16),
                        _textField(
                          controller: _pathText,
                          focusNode: _pathFocus,
                          label: 'Path',
                          hint: 'ws',
                          onChanged: (v) => _edit((p) => p.copyWith(basePath: nullIfEmpty(v))),
                        ),
                      ],

                      // Certificate validation only with TLS
                      if (profile.tls) _validateSwitch(profile),
                      const SizedBox(height: 16),

                      // Collapsible sections
                      _CollapsibleSection(
                        title: 'Subscriptions',
                        summary: _subscriptionsSummary(profile.subscriptions),
                        children: [
                          SubscriptionsSection(profile: profile, topicFocus: widget.topicFocus),
                        ],
                      ),
                      _CollapsibleSection(
                        title: 'Certificates',
                        summary: _certificatesSummary(profile),
                        children: [
                          CertificatesSection(profile: profile),
                        ],
                      ),
                      _CollapsibleSection(
                        title: 'Advanced',
                        summary: _advancedSummary(profile),
                        children: [
                          _clientIdField(profile, colors),
                        ],
                      ),
                    ],
                  ),
                ),
              ),

              // Footer: error banner, then Connect or Cancel on the right
              Divider(height: 1, color: colors.line),
              SessionErrorBanner(profileId: profile.id),
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [ConnectButton(profile: profile)],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // Paste a URL: parsed on Enter, then fills the profile
  Widget _urlField() {
    return _textField(
      controller: _urlText,
      focusNode: widget.urlFocus,
      label: 'Paste a URL',
      hint: 'mqtt://user@host:1883',
      errorText: _urlError,
      onChanged: (_) {
        // Typing clears the previous error
        if (_urlError != null) {
          setState(() {
            _urlError = null;
          });
        }
      },
      onSubmitted: (_) {
        _applyUrl();
      },
    );
  }

  // Transport: TCP, TLS, WebSocket, WSS in one segmented control
  Widget _transportField(ConnectionProfile profile) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Transport', style: TextStyle(fontSize: 12, color: colors.muted)),
        const SizedBox(height: 6),
        SegmentedButton<_Transport>(
          segments: const [
            ButtonSegment(value: _Transport.tcp, label: Text('TCP')),
            ButtonSegment(value: _Transport.tls, label: Text('TLS')),
            ButtonSegment(value: _Transport.websocket, label: Text('WebSocket')),
            ButtonSegment(value: _Transport.wss, label: Text('WSS')),
          ],
          selected: {_transportOf(profile)},
          onSelectionChanged: (selection) {
            _applyTransport(selection.first);
          },
        ),
      ],
    );
  }

  // Host, then port of fixed width
  Widget _hostPortRow(ConnectionProfile profile) {
    final validation = validateProfile(profile);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _textField(
            controller: _hostText,
            focusNode: _hostFocus,
            label: 'Host',
            hint: 'broker.example.com',
            errorText: validation.hostError,
            onChanged: (v) => _edit((p) => p.copyWith(host: v)),
          ),
        ),
        const SizedBox(width: 16),
        SizedBox(
          width: _portWidth,
          child: _textField(
            controller: _portText,
            focusNode: _portFocus,
            label: 'Port',
            hint: '1883',
            errorText: validation.portError,
            numeric: true,
            onChanged: (v) => _edit((p) => p.copyWith(port: int.tryParse(v) ?? 0)),
          ),
        ),
      ],
    );
  }

  // Username, then password with its visibility toggle
  Widget _userPasswordRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _textField(
            controller: _usernameText,
            focusNode: _usernameFocus,
            label: 'Username',
            hint: 'Optional',
            onChanged: (v) => _edit((p) => p.copyWith(username: nullIfEmpty(v))),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _textField(
            controller: _passwordText,
            focusNode: _passwordFocus,
            label: 'Password',
            hint: 'Optional',
            obscure: _obscurePassword,
            suffix: IconButton(
              icon: Icon(_eyeIcon()),
              tooltip: _passwordTooltip(),
              onPressed: () {
                setState(() {
                  _obscurePassword = !_obscurePassword;
                });
              },
            ),
            onChanged: (v) => _edit((p) => p.copyWith(password: nullIfEmpty(v))),
          ),
        ),
      ],
    );
  }

  // Validate certificate switch, shown only with TLS
  Widget _validateSwitch(ConnectionProfile profile) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      title: const Text('Validate certificate', style: TextStyle(fontSize: 13)),
      value: profile.validateCertificate,
      onChanged: (value) {
        _edit((p) => p.copyWith(validateCertificate: value));
      },
    );
  }

  // Client ID with regenerate button and length warning
  Widget _clientIdField(ConnectionProfile profile, AppColors colors) {
    return TextField(
      controller: _clientIdText,
      focusNode: _clientIdFocus,
      onChanged: (value) {
        _edit((p) => p.copyWith(clientId: nullIfEmpty(value)));
      },
      decoration: InputDecoration(
        labelText: 'MQTT Client ID',
        hintText: 'Random at each connection',
        helperText: clientIdWarning(profile.clientId),
        helperStyle: TextStyle(color: colors.warn),
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tokens.radiusControl)),
        suffixIcon: IconButton(
          tooltip: 'Generate a new Client ID',
          icon: const Icon(Icons.refresh_rounded),
          onPressed: _regenerateClientId,
        ),
      ),
    );
  }

  // Outlined dense text field
  Widget _textField({
    required TextEditingController controller,
    required FocusNode focusNode,
    required String label,
    required String hint,
    required ValueChanged<String> onChanged,
    ValueChanged<String>? onSubmitted,
    String? errorText,
    bool numeric = false,
    bool obscure = false,
    Widget? suffix,
  }) {
    List<TextInputFormatter>? formatters;
    var keyboard = TextInputType.text;

    // Numeric field: digits only
    if (numeric) {
      formatters = [FilteringTextInputFormatter.digitsOnly];
      keyboard = TextInputType.number;
    }
    return TextField(
      controller: controller,
      focusNode: focusNode,
      obscureText: obscure,
      keyboardType: keyboard,
      inputFormatters: formatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        errorText: errorText,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tokens.radiusControl)),
        suffixIcon: suffix,
      ),
    );
  }

  // Parse the pasted URL and fill the profile with it
  void _applyUrl() {
    final parsed = parseConnectionUrl(_urlText.text);

    // Not a usable URL: say so and keep the profile
    if (parsed == null) {
      setState(() {
        _urlError = 'Not a valid URL: use mqtt, mqtts, ws, wss, tcp or ssl.';
      });
      return;
    }
    setState(() {
      _urlError = null;
    });
    _urlText.clear();
    _edit(
      (p) => p.copyWith(
        protocol: parsed.protocol,
        tls: parsed.tls,
        host: parsed.host,
        port: parsed.port,
        username: parsed.username,
        password: parsed.password,
        basePath: parsed.path,
      ),
    );
  }

  // Transport chosen: protocol and TLS change, the port follows when it was standard
  void _applyTransport(_Transport transport) {
    final protocol = _protocolOf(transport);
    final tls = _tlsOf(transport);
    _edit((p) => applyTransportChange(p, protocol: protocol, tls: tls));
  }

  // Random Client ID: "mqtt-exploder-" followed by 8 hex characters
  void _regenerateClientId() {
    final random = Random.secure();
    final hex = StringBuffer();
    for (var i = 0; i < 8; i++) {
      hex.write(random.nextInt(16).toRadixString(16));
    }
    final id = 'mqtt-exploder-$hex';
    _clientIdText.text = id;
    _edit((p) => p.copyWith(clientId: id));
  }

  // Apply a change to the latest profile of the controller (never a stale copy)
  void _edit(ConnectionProfile Function(ConnectionProfile) change) {
    final current = ref.read(connectionsControllerProvider).selected;

    // Profile vanished
    if (current == null) {
      return;
    }
    ref.read(connectionsControllerProvider.notifier).update(change(current));
  }

  // Write profile values into the controllers; a focused field is left alone
  void _syncTexts(ConnectionProfile profile) {
    _syncOne(_urlText, widget.urlFocus, _urlText.text);
    _syncOne(_nameText, _nameFocus, profile.name);
    _syncOne(_hostText, _hostFocus, profile.host);
    _syncOne(_portText, _portFocus, _portTextOf(profile));
    _syncOne(_usernameText, _usernameFocus, profile.username ?? '');
    _syncOne(_passwordText, _passwordFocus, profile.password ?? '');
    _syncOne(_pathText, _pathFocus, profile.basePath ?? '');
    _syncOne(_clientIdText, _clientIdFocus, profile.clientId ?? '');
  }

  // Set one controller unless its field has the focus or already shows the text
  void _syncOne(TextEditingController controller, FocusNode focus, String text) {
    // Field being typed in: keep its text and cursor
    if (focus.hasFocus) {
      return;
    }
    if (controller.text == text) {
      return;
    }
    controller.text = text;
  }

  // Port 0 (empty or invalid input) shows an empty field
  String _portTextOf(ConnectionProfile profile) {
    // Port not set
    if (profile.port == 0) {
      return '';
    }
    return '${profile.port}';
  }

  // Tooltip of the password eye button
  String _passwordTooltip() {
    // Password hidden
    if (_obscurePassword) {
      return 'Show password';
    }
    return 'Hide password';
  }

  // Icon of the password eye button
  IconData _eyeIcon() {
    // Password hidden
    if (_obscurePassword) {
      return Icons.visibility_outlined;
    }
    return Icons.visibility_off_outlined;
  }
}

// Subscriptions summary: nothing, the single topic with its QoS, or the count
String _subscriptionsSummary(List<Subscription> subscriptions) {
  // Nothing subscribed
  if (subscriptions.isEmpty) {
    return 'None';
  }

  // One topic: show it
  if (subscriptions.length == 1) {
    final only = subscriptions.first;
    return '${only.topic}  ·  QoS ${only.qos}';
  }
  return '${subscriptions.length} topics';
}

// Certificates summary: None, or the file names
String _certificatesSummary(ConnectionProfile profile) {
  final names = [
    profile.caCertificate?.name,
    profile.clientCertificate?.name,
    profile.clientKey?.name,
  ].whereType<String>().toList();

  // No file set
  if (names.isEmpty) {
    return 'None';
  }
  return names.join(', ');
}

// Advanced summary: the client ID, or automatic
String _advancedSummary(ConnectionProfile profile) {
  final clientId = profile.clientId;

  // No fixed client ID
  if (clientId == null || clientId.isEmpty) {
    return 'Automatic client ID';
  }
  return clientId;
}

// Header of a collapsible section: title, one-line summary, chevron that turns with the state
class _CollapsibleSection extends StatefulWidget {
  const _CollapsibleSection({required this.title, required this.summary, required this.children});

  final String title;
  final String summary;
  final List<Widget> children;

  @override
  State<_CollapsibleSection> createState() => _CollapsibleSectionState();
}

class _CollapsibleSectionState extends State<_CollapsibleSection> {
  bool _open = false;

  // Chevron points up while the section is open
  double _chevronTurns() {
    // Open: half a turn
    if (_open) {
      return 0.5;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(bottom: 16),
        shape: const Border(),
        collapsedShape: const Border(),
        onExpansionChanged: (open) {
          setState(() {
            _open = open;
          });
        },
        title: Text(widget.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                widget.summary,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: colors.muted),
              ),
            ),
            const SizedBox(width: 8),
            AnimatedRotation(
              turns: _chevronTurns(),
              duration: Tokens.expand,
              child: Icon(Icons.expand_more_rounded, size: 16, color: colors.faint),
            ),
          ],
        ),
        children: widget.children,
      ),
    );
  }
}

// Subscriptions body: topic with QoS and Add, then the list (phase-1 §5.4)
class SubscriptionsSection extends ConsumerStatefulWidget {
  const SubscriptionsSection({super.key, required this.profile, this.topicFocus});

  final ConnectionProfile profile;

  // Owned by the home screen: Enter here adds a subscription instead of connecting
  final FocusNode? topicFocus;

  @override
  ConsumerState<SubscriptionsSection> createState() => _SubscriptionsSectionState();
}

class _SubscriptionsSectionState extends ConsumerState<SubscriptionsSection> {
  final _topicText = TextEditingController();
  int _newQos = 0;
  String? _topicError;

  @override
  void dispose() {
    _topicText.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _addRow(),
        const SizedBox(height: 12),
        _subscriptionList(widget.profile.subscriptions),
      ],
    );
  }

  // Topic field, QoS choice and Add
  Widget _addRow() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: TextField(
            controller: _topicText,
            focusNode: widget.topicFocus,
            onChanged: (_) {
              // Typing clears the previous error
              if (_topicError != null) {
                setState(() {
                  _topicError = null;
                });
              }
            },
            onSubmitted: (_) {
              _addSubscription();
            },
            decoration: InputDecoration(
              labelText: 'Topic',
              hintText: 'sensors/#',
              errorText: _topicError,
              isDense: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tokens.radiusControl)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(width: 120, child: _qosField()),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: OutlinedButton.icon(
            onPressed: _addSubscription,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add'),
          ),
        ),
      ],
    );
  }

  // QoS 0, 1, 2 with a tooltip on each value
  Widget _qosField() {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: 'QoS',
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(Tokens.radiusControl)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int>(
          value: _newQos,
          isExpanded: true,
          isDense: true,
          items: [
            for (final qos in _qosTips.keys)
              DropdownMenuItem(
                value: qos,
                child: Tooltip(message: _qosTips[qos] ?? '', child: Text('$qos')),
              ),
          ],
          onChanged: (value) {
            // No change
            if (value == null) {
              return;
            }
            setState(() {
              _newQos = value;
            });
          },
        ),
      ),
    );
  }

  // Scrollable list: topic, QoS, remove; a short message when empty
  Widget _subscriptionList(List<Subscription> subscriptions) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final border = BoxDecoration(
      border: Border.all(color: colors.line),
      borderRadius: BorderRadius.circular(Tokens.radiusControl),
    );

    // Nothing subscribed
    if (subscriptions.isEmpty) {
      return Container(
        height: 96,
        alignment: Alignment.center,
        decoration: border,
        child: Text(
          'No subscription: nothing will be received.',
          style: TextStyle(color: colors.muted),
        ),
      );
    }
    return Container(
      height: 160,
      decoration: border,
      child: ListView.separated(
        itemCount: subscriptions.length,
        separatorBuilder: (_, _) => Divider(height: 1, color: colors.line),
        itemBuilder: (context, index) {
          final subscription = subscriptions[index];
          return Padding(
            padding: const EdgeInsets.only(left: 12, right: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    subscription.topic,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontFamily: Tokens.monoFontFamily,
                      fontFamilyFallback: Tokens.monoFontFallback,
                    ),
                  ),
                ),
                SizedBox(
                  width: 40,
                  child: Text('${subscription.qos}', textAlign: TextAlign.center),
                ),
                IconButton(
                  tooltip: 'Remove subscription',
                  icon: const Icon(Icons.delete_outline, size: 18),
                  onPressed: () {
                    _removeSubscription(index);
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // Validate the topic, then append it with the chosen QoS
  void _addSubscription() {
    final current = _current();

    // Profile vanished
    if (current == null) {
      return;
    }
    final topic = _topicText.text.trim();
    final error = validateTopic(topic, current.subscriptions);

    // Empty or duplicate topic
    if (error != null) {
      setState(() {
        _topicError = error;
      });
      return;
    }
    final qos = _newQos;
    _topicText.clear();
    setState(() {
      _topicError = null;
    });
    _edit((p) => p.copyWith(subscriptions: [...p.subscriptions, Subscription(topic: topic, qos: qos)]));
  }

  // Remove only the clicked line
  void _removeSubscription(int index) {
    _edit((p) {
      // Index out of range after a concurrent change
      if (index >= p.subscriptions.length) {
        return p;
      }
      final next = [...p.subscriptions]..removeAt(index);
      return p.copyWith(subscriptions: next);
    });
  }

  // Latest profile of the controller
  ConnectionProfile? _current() {
    return ref.read(connectionsControllerProvider).selected;
  }

  // Apply a change to the latest profile
  void _edit(ConnectionProfile Function(ConnectionProfile) change) {
    final current = _current();

    // Profile vanished
    if (current == null) {
      return;
    }
    ref.read(connectionsControllerProvider.notifier).update(change(current));
  }
}

// Certificates body: CA, client certificate and client key (phase-1 §5.5)
class CertificatesSection extends ConsumerStatefulWidget {
  const CertificatesSection({super.key, required this.profile});

  final ConnectionProfile profile;

  @override
  ConsumerState<CertificatesSection> createState() => _CertificatesSectionState();
}

// The three certificate slots of a profile
enum _Slot { ca, clientCertificate, clientKey }

class _CertificatesSectionState extends ConsumerState<CertificatesSection> {
  // Error message per slot, shown under its row
  final Map<_Slot, String> _errors = {};

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final colors = Theme.of(context).extension<AppColors>()!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _row(_Slot.ca, 'Server certificate (CA)', profile.caCertificate),
        _row(_Slot.clientCertificate, 'Client certificate', profile.clientCertificate),
        _row(_Slot.clientKey, 'Client key', profile.clientKey),
        const SizedBox(height: 4),
        Row(
          children: [
            Icon(Icons.info_outline, size: 16, color: colors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Certificates are only used when Encryption (TLS) is on.',
                style: TextStyle(fontSize: 12, color: colors.muted),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // One certificate line: label, Select, file name, remove, error below
  Widget _row(_Slot slot, String label, CertificateFile? current) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final error = _errors[slot];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 150,
                child: Text(label, style: const TextStyle(fontSize: 13)),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  _select(slot);
                },
                icon: const Icon(Icons.lock_outline, size: 18),
                label: const Text('Select…'),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  current?.name ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: colors.muted),
                ),
              ),

              // Remove button only when a file is set
              if (current != null)
                IconButton(
                  tooltip: 'Remove',
                  icon: const Icon(Icons.close_rounded, size: 18),
                  onPressed: () {
                    _remove(slot);
                  },
                ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 150),
              child: Text(error, style: TextStyle(fontSize: 12, color: colors.error)),
            ),
        ],
      ),
    );
  }

  // Open the file picker, validate, then store the content (not the path)
  Future<void> _select(_Slot slot) async {
    final file = await openFile(acceptedTypeGroups: _typeGroups());

    // Cancelled: no message at all
    if (file == null) {
      return;
    }
    final bytes = await file.readAsBytes();
    final name = file.name;
    if (!mounted) {
      return;
    }
    final error = _validate(slot, bytes);

    // Refused: keep the previous value and explain
    if (error != null) {
      setState(() {
        _errors[slot] = error;
      });
      ref.read(activityLogProvider.notifier).warning('Certificate refused: $name', detail: error);
      return;
    }
    setState(() {
      _errors.remove(slot);
    });
    final certificate = CertificateFile(name: name, bytes: bytes);
    _edit((p) => _withSlot(p, slot, certificate));
    ref.read(activityLogProvider.notifier).info('Certificate loaded: $name');
  }

  // Remove the file of one slot
  void _remove(_Slot slot) {
    setState(() {
      _errors.remove(slot);
    });
    _edit((p) => _withSlot(p, slot, null));
  }

  // Size check, then parse with the TLS engine; null when valid
  String? _validate(_Slot slot, Uint8List bytes) {
    // Size limits
    if (bytes.length < _minFileBytes || bytes.length > _maxFileBytes) {
      return 'File size must be between 64 bytes and 64 KiB.';
    }
    final context = SecurityContext();
    try {
      // Key slot: private key parsing
      if (slot == _Slot.clientKey) {
        context.usePrivateKeyBytes(bytes);
        return null;
      }

      // Certificate slots: certificate parsing
      context.setTrustedCertificatesBytes(bytes);
      return null;
    } on Exception {
      // Key slot
      if (slot == _Slot.clientKey) {
        return 'Not a valid private key (PEM or DER expected).';
      }
      return 'Not a valid certificate (PEM or DER expected).';
    }
  }

  // Certificate files first, then any file
  List<XTypeGroup> _typeGroups() {
    return [
      const XTypeGroup(label: 'Certificates', extensions: ['crt', 'pem', 'cer', 'der', 'key']),
      const XTypeGroup(label: 'All files'),
    ];
  }

  // Profile with one slot replaced
  ConnectionProfile _withSlot(ConnectionProfile profile, _Slot slot, CertificateFile? value) {
    return switch (slot) {
      _Slot.ca => profile.copyWith(caCertificate: value),
      _Slot.clientCertificate => profile.copyWith(clientCertificate: value),
      _Slot.clientKey => profile.copyWith(clientKey: value),
    };
  }

  // Apply a change to the latest profile
  void _edit(ConnectionProfile Function(ConnectionProfile) change) {
    final current = ref.read(connectionsControllerProvider).selected;

    // Profile vanished
    if (current == null) {
      return;
    }
    ref.read(connectionsControllerProvider.notifier).update(change(current));
  }
}
