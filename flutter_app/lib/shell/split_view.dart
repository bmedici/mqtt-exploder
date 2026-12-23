import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import '../theme/tokens.dart';

// Splitter between columns: 1 px line, 8 px hit area, resizes by horizontal drag
class HorizontalSplitter extends StatelessWidget {
  const HorizontalSplitter({super.key, required this.onDrag});

  // Receives the horizontal drag delta in px
  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) {
    final divider = Theme.of(context).extension<AppColors>()!.divider;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragUpdate: (details) => onDrag(details.delta.dx),
        child: SizedBox(
          width: Tokens.splitterHitArea,
          child: Center(
            child: Container(width: Tokens.splitterHandle, color: divider),
          ),
        ),
      ),
    );
  }
}

// Splitter between rows: 1 px line, 8 px hit area, resizes by vertical drag
class VerticalSplitter extends StatelessWidget {
  const VerticalSplitter({super.key, required this.onDrag});

  // Receives the vertical drag delta in px
  final ValueChanged<double> onDrag;

  @override
  Widget build(BuildContext context) {
    final divider = Theme.of(context).extension<AppColors>()!.divider;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (details) => onDrag(details.delta.dy),
        child: SizedBox(
          height: Tokens.splitterHitArea,
          child: Center(
            child: Container(height: Tokens.splitterHandle, color: divider),
          ),
        ),
      ),
    );
  }
}
