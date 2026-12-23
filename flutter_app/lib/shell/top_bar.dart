import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:window_manager/window_manager.dart';

import '../app_commands.dart';
import '../connections/state/connections_controller.dart';
import '../connections/ui/dialog_common.dart';
import '../mqtt/session_controller.dart';
import '../mqtt/session_state.dart';
import '../mqtt/worker/protocol.dart';
import '../theme/app_theme.dart';
import '../theme/tokens.dart';

// Top bar: connection pill menu, Live placeholder, palette button (spec 01-interface §4)
class TopBar extends ConsumerWidget {
  const TopBar({super.key, required this.onOpenPalette});

  // Opens the command palette (⌘K)
  final VoidCallback onOpenPalette;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return Container(
      height: Tokens.topBarHeight,
      decoration: BoxDecoration(
        color: colors.sunken,
        border: Border(bottom: BorderSide(color: colors.line)),
      ),
      child: Row(
        children: [
          // Left space: traffic lights on macOS, plain padding elsewhere
          _leftSpace(mac),
          // Connection pill and its menu
          const _ConnectionPill(),
          const SizedBox(width: 6),
          // Live placeholder, paused in phase 2
          Tooltip(
            message: 'Pause — coming soon',
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 26),
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              onPressed: null,
              icon: const Icon(Icons.pause_rounded, size: 16),
              label: const Text('Live'),
            ),
          ),
          // Drag area filling the rest of the bar
          const Expanded(child: DragToMoveArea(child: SizedBox.expand())),
          // Palette button, sunken look
          _PaletteButton(onPressed: onOpenPalette),
          const SizedBox(width: 8),
        ],
      ),
    );
  }

  // Left space: a draggable inset on macOS, a small margin elsewhere
  Widget _leftSpace(bool mac) {
    // macOS: keep room for the traffic lights
    if (mac) {
      return DragToMoveArea(
        child: SizedBox(
          width: Tokens.macTrafficLightInset,
          height: Tokens.topBarHeight,
        ),
      );
    }
    return const SizedBox(width: 8);
  }
}

// Connection pill: state dot, profile name, chevron; opens the profiles menu
class _ConnectionPill extends ConsumerWidget {
  const _ConnectionPill();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final profiles = ref.watch(
      connectionsControllerProvider.select((s) => s.profiles),
    );
    final colors = Theme.of(context).extension<AppColors>()!;
    final surface = Theme.of(context).colorScheme.surface;
    return MenuAnchor(
      menuChildren: [
        // Pill menu: one entry per profile
        for (final profile in profiles)
          MenuItemButton(
            leadingIcon: _checkIcon(
              session.isActive && session.profileId == profile.id,
            ),
            onPressed: () => requestConnect(context, ref, profile),
            child: Text(profile.displayName),
          ),
        // Separator before the management actions
        if (profiles.isNotEmpty) const Divider(),
        // Edit connections
        MenuItemButton(
          onPressed: () => manageConnections(ref, context),
          child: const Text('Edit connections…'),
        ),
        // Disconnect, enabled only while a session is open
        MenuItemButton(
          shortcut: const SingleActivator(
            LogicalKeyboardKey.keyD,
            meta: true,
            shift: true,
          ),
          onPressed: _disconnectHandler(ref),
          child: const Text('Disconnect'),
        ),
      ],
      builder: (context, controller, child) {
        return InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => _toggleMenu(controller),
          child: Container(
            height: 28,
            padding: const EdgeInsets.only(left: 10, right: 6),
            decoration: ShapeDecoration(
              color: surface,
              shape: StadiumBorder(side: BorderSide(color: colors.line)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // State dot
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: _dotColor(session.phase, colors),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                // Profile name, or the idle label
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 240),
                  child: Text(
                    _pillLabel(session),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                // Chevron
                Icon(Icons.expand_more_rounded, size: 16, color: colors.faint),
              ],
            ),
          ),
        );
      },
    );
  }

  // Open or close the menu on click
  void _toggleMenu(MenuController controller) {
    // Menu open: close it
    if (controller.isOpen) {
      controller.close();
      return;
    }
    controller.open();
  }

  // Disconnect is enabled only while a session is open or opening
  VoidCallback? _disconnectHandler(WidgetRef ref) {
    // No session: item disabled
    if (!canDisconnect(ref)) {
      return null;
    }
    return () => disconnect(ref);
  }

  // Check mark on the connected profile
  Widget? _checkIcon(bool checked) {
    // Not the connected profile: no mark
    if (!checked) {
      return null;
    }
    return const Icon(Icons.check_rounded, size: 16);
  }

  // Profile name while a session exists, otherwise 'Not connected'
  String _pillLabel(SessionState session) {
    final name = session.profileName;
    // No profile in session
    if (name == null || !(session.isActive || session.isBusy)) {
      return 'Not connected';
    }
    return name;
  }

  // Dot color for each connection phase
  Color _dotColor(ConnectionPhase phase, AppColors colors) {
    switch (phase) {
      case ConnectionPhase.connected:
        return colors.ok;
      case ConnectionPhase.connecting:
      case ConnectionPhase.reconnecting:
        return colors.warn;
      case ConnectionPhase.failed:
        return colors.error;
      case ConnectionPhase.idle:
        return colors.faint;
    }
  }
}

// Search-look button that opens the palette, with the shortcut keycap
class _PaletteButton extends StatelessWidget {
  const _PaletteButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<AppColors>()!;
    final surface = Theme.of(context).colorScheme.surface;
    return InkWell(
      borderRadius: BorderRadius.circular(Tokens.radius),
      onTap: onPressed,
      child: Container(
        width: 240,
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: surface,
          border: Border.all(color: colors.line),
          borderRadius: BorderRadius.circular(Tokens.radius),
        ),
        child: Row(
          children: [
            Icon(Icons.search_rounded, size: 16, color: colors.muted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                'Search or run a command',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: colors.muted),
              ),
            ),
            // Keycap with the platform shortcut
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                border: Border.all(color: colors.line),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                _paletteKeys(),
                style: TextStyle(
                  fontSize: 11,
                  color: colors.faint,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Shortcut keys shown for the current platform
  String _paletteKeys() {
    // macOS shows the Command glyph
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      return '⌘K';
    }
    return 'Ctrl K';
  }
}
