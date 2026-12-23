import 'dart:math' show max, min;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'layout_state.dart';
import 'split_view.dart';
import 'top_bar.dart';

// Minimum width kept for the tree area when the side panel is resized
const double _treeMinWidth = 200;

// Space kept for the tree when computing the log height cap
const double _treeMinHeight = 150;

// Main window: top bar, then connection home or tree | splitter | side panel, log, status bar (spec 01-interface §4, §7)
class MainShell extends ConsumerWidget {
  const MainShell({
    super.key,
    required this.home,
    required this.showHome,
    required this.treeArea,
    required this.sidePanel,
    required this.onOpenPalette,
    required this.statusBar,
    required this.logPanel,
  });

  // Connection home, in place of the tree and side panel while no session is open
  final Widget home;
  final bool showHome;
  final Widget treeArea;
  final Widget sidePanel;
  final VoidCallback onOpenPalette;
  final Widget statusBar;
  final Widget logPanel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final layout = ref.watch(layoutProvider);
    return LayoutBuilder(
      builder: (context, constraints) {
        // Log height cap keeps room for the tree
        final maxLog = max(
          Tokens.activityLogMinHeight,
          constraints.maxHeight - Tokens.topBarHeight - Tokens.statusBarHeight - _treeMinHeight,
        );
        final logHeight = min(layout.logHeight, maxLog);
        return Column(
          children: [
            // Top bar
            TopBar(onOpenPalette: onOpenPalette),
            // Body: connection home, or tree and side panel
            Expanded(child: _body(ref, layout)),
            // Activity log with its splitter on top
            if (layout.logOpen) ...[
              VerticalSplitter(
                onDrag: (dy) => ref.read(layoutProvider.notifier).setLogHeight(min(logHeight - dy, maxLog)),
              ),
              SizedBox(height: logHeight, child: logPanel),
            ],
            // Status bar, full width
            statusBar,
          ],
        );
      },
    );
  }

  // Connection home while no session is open, the session panes otherwise
  Widget _body(WidgetRef ref, LayoutState layout) {
    // No session: the home takes the whole body
    if (showHome) {
      return home;
    }
    return LayoutBuilder(
      builder: (context, bodyConstraints) {
        final panelWidth = _sidePanelWidth(layout, bodyConstraints.maxWidth);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: treeArea),
            HorizontalSplitter(
              onDrag: (dx) => ref.read(layoutProvider.notifier).setSidePanelWidth(panelWidth - dx),
            ),
            // Closed panel takes no room
            if (layout.sidePanelOpen)
              SizedBox(width: panelWidth, child: sidePanel),
          ],
        );
      },
    );
  }
}

// Side panel width for the available width: 40 % default, 250 px minimum, tree keeps room
double _sidePanelWidth(LayoutState layout, double available) {
  // Closed panel takes no room
  if (!layout.sidePanelOpen) {
    return 0;
  }
  // Default is 40 % of the available width
  double width = layout.sidePanelWidth ?? available * Tokens.sidePanelDefaultFraction;
  // Leave the tree its minimum width
  final cap = available - _treeMinWidth - Tokens.splitterHitArea;
  if (width > cap) {
    width = cap;
  }
  // Never narrower than the minimum while open
  if (width < Tokens.sidePanelMinWidth) {
    width = Tokens.sidePanelMinWidth;
  }
  return width;
}
