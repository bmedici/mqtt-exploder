import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../mqtt/session_controller.dart';
import '../../mqtt/worker/protocol.dart';
import '../../theme/app_theme.dart';
import '../model/connection_profile.dart';
import '../state/connections_controller.dart';
import '../state/profile_validation.dart';

// Failure of the current connection attempt for this profile, shown above the connect button
class SessionErrorBanner extends ConsumerWidget {
  const SessionErrorBanner({super.key, required this.profileId});

  final String profileId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final error = session.error;
    final colors = Theme.of(context).extension<AppColors>()!;

    // Only a failure of this profile
    if (session.phase != ConnectionPhase.failed || error == null || session.profileId != profileId) {
      return const SizedBox.shrink();
    }
    final detail = error.detail;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(error.message, style: TextStyle(fontSize: 12, color: colors.error)),

          // Technical detail, folded away
          if (detail != null)
            ExpansionTile(
              dense: true,
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: EdgeInsets.zero,
              title: Text('Technical details', style: TextStyle(fontSize: 12, color: colors.muted)),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: SelectableText(detail, style: const TextStyle(fontSize: 11, fontFamily: 'Menlo')),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// Connect, or Cancel with progress while this profile is connecting; disabled on validation errors
class ConnectButton extends ConsumerWidget {
  const ConnectButton({super.key, required this.profile});

  final ConnectionProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(sessionControllerProvider);
    final colors = Theme.of(context).extension<AppColors>()!;

    // Connecting this profile: show Cancel
    if (session.isBusy && session.profileId == profile.id) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: colors.warn, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: () {
              ref.read(sessionControllerProvider.notifier).cancel();
            },
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('Cancel'),
          ),
        ],
      );
    }

    // Validation errors keep Connect disabled
    final enabled = validateProfile(profile).isValid;
    VoidCallback? onPressed;
    if (enabled) {
      onPressed = () {
        requestConnect(context, ref, profile);
      };
    }
    return FilledButton.icon(
      onPressed: onPressed,
      icon: const Icon(Icons.power_settings_new_rounded, size: 18),
      label: const Text('Connect'),
    );
  }
}

// Start a connection; replaces the active one after confirmation
Future<void> requestConnect(BuildContext context, WidgetRef ref, ConnectionProfile profile) async {
  // Validation errors block the connection
  if (!validateProfile(profile).isValid) {
    return;
  }
  final session = ref.read(sessionControllerProvider);

  // Active or busy session: confirm the replacement
  if (session.isActive || session.isBusy) {
    final confirmed = await confirmAction(
      context,
      title: 'Replace the connection',
      message: 'Disconnect from "${session.profileName ?? 'the current broker'}" and connect to "${profile.displayName}"?',
      confirmLabel: 'Connect',
    );
    if (!confirmed) {
      return;
    }
    if (!context.mounted) {
      return;
    }
    final sessionController = ref.read(sessionControllerProvider.notifier);

    // Busy: cancel the attempt; active: disconnect
    if (session.isBusy) {
      sessionController.cancel();
    } else {
      await sessionController.disconnect();
    }
  }
  await ref.read(connectionsControllerProvider.notifier).markUsed(profile.id);

  // Host spaces are ignored
  final resolved = profile.copyWith(host: profile.host.trim());
  await ref.read(sessionControllerProvider.notifier).connect(resolved);
}

// Confirmation before deleting a profile; the neighbour is selected by the controller
Future<void> confirmDelete(BuildContext context, WidgetRef ref, ConnectionProfile profile) async {
  final confirmed = await confirmAction(
    context,
    title: 'Delete connection',
    message: 'Delete the connection "${profile.displayName}"? This cannot be undone.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!confirmed) {
    return;
  }
  if (!context.mounted) {
    return;
  }
  await ref.read(connectionsControllerProvider.notifier).delete(profile.id);
}

// Generic Cancel / confirm dialog; true when confirmed
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  bool destructive = false,
}) async {
  Color? confirmColor;
  if (destructive) {
    confirmColor = Theme.of(context).extension<AppColors>()!.error;
  }
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) {
      return AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(false);
            },
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(confirmLabel, style: TextStyle(color: confirmColor)),
          ),
        ],
      );
    },
  );
  return result ?? false;
}
