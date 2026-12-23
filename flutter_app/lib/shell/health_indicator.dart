import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

// Connection state shown by the health indicator
enum HealthState { hidden, online, connecting, offline }

// Connection dot: device_hub icon on a pane disc, colored by state (AppColors, dark-mode aware)
class HealthIndicator extends StatelessWidget {
  const HealthIndicator({super.key, required this.state});

  final HealthState state;

  @override
  Widget build(BuildContext context) {
    // Nothing to show when hidden
    if (state == HealthState.hidden) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).extension<AppColors>()!;
    final disc = Theme.of(context).colorScheme.surface;
    return Tooltip(
      message: 'Connection: $_label',
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(color: disc, shape: BoxShape.circle),
        child: Icon(Icons.device_hub, size: 20, color: _color(colors)),
      ),
    );
  }

  // Word used in the tooltip
  String get _label => switch (state) {
    HealthState.hidden => 'hidden',
    HealthState.online => 'online',
    HealthState.connecting => 'connecting',
    HealthState.offline => 'offline',
  };

  // Icon color for the state
  Color _color(AppColors colors) {
    switch (state) {
      case HealthState.hidden:
        return colors.faint;
      case HealthState.online:
        return colors.ok;
      case HealthState.connecting:
        return colors.warn;
      case HealthState.offline:
        return colors.error;
    }
  }
}
