import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../details/details_panel.dart';
import '../publish/publish_panel.dart';
import '../tree/topic_tree.dart';
import '../tree/topic_tree_controller.dart';

// Side panel: DETAILS and PUBLISH tabs; opens on PUBLISH, moves to DETAILS when a topic with a value is selected
class SidePanelPlaceholder extends ConsumerStatefulWidget {
  const SidePanelPlaceholder({super.key});

  @override
  ConsumerState<SidePanelPlaceholder> createState() => _SidePanelPlaceholderState();
}

class _SidePanelPlaceholderState extends ConsumerState<SidePanelPlaceholder> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, initialIndex: 1, vsync: this);

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // New selection with a value: show its details
    ref.listen<TopicNode?>(topicTreeProvider.select((s) => s.selected), (previous, next) {
      if (next == null || !next.hasValue) {
        return;
      }
      _tabs.animateTo(0);
    });
    return Column(
      children: [
        // Tab bar
        TabBar(
          controller: _tabs,
          tabs: const [
            Tab(text: 'Details'),
            Tab(text: 'Publish'),
          ],
        ),
        // Tab bodies
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: const [
              DetailsPanel(),
              PublishPanel(),
            ],
          ),
        ),
      ],
    );
  }
}
