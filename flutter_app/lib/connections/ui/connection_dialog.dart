import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../mqtt/session_controller.dart';
import '../../mqtt/session_state.dart';
import '../../theme/app_theme.dart';
import '../../theme/tokens.dart';
import 'connection_home.dart';

// Sheet size limits
const double _sheetMaxWidth = 860;
const double _sheetMaxHeight = 560;

// Shows the connection sheet above the window (spec 02-connections §6); closable at any time
Future<void> showConnectionDialog(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Tokens.scrim,
    barrierLabel: 'Connections',
    transitionDuration: Tokens.enter,
    pageBuilder: (context, animation, secondaryAnimation) {
      return const ConnectionDialog();
    },
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      return FadeTransition(
        opacity: CurvedAnimation(parent: animation, curve: Curves.easeInOut),
        child: child,
      );
    },
  );
}

// Sheet hosting the connection home; it closes itself once the session is connected
class ConnectionDialog extends ConsumerWidget {
  const ConnectionDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = Theme.of(context).extension<AppColors>()!;

    // Connected: the sheet has done its job
    ref.listen<SessionState>(sessionControllerProvider, (previous, next) {
      final wasConnected = previous?.isConnected ?? false;

      // Just connected
      if (next.isConnected && !wasConnected) {
        Navigator.of(context).maybePop();
      }
    });
    final size = _sheetSize(context);
    return Center(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: Material(
          color: Theme.of(context).colorScheme.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(Tokens.radiusCard),
            side: BorderSide(color: colors.line),
          ),
          child: ConnectionHome(
            onClose: () {
              Navigator.of(context).maybePop();
            },
          ),
        ),
      ),
    );
  }

  // Up to 860 x 560, never more than 95 % x 85 % of the window
  Size _sheetSize(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final width = min(_sheetMaxWidth, screen.width * 0.95);
    final height = min(_sheetMaxHeight, screen.height * 0.85);
    return Size(width, height);
  }
}
