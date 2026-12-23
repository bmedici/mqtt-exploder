import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mqtt_exploder/shell/layout_state.dart';

// Container with a store pointing nowhere: the debounced save never fires in these tests
ProviderContainer _container() {
  return ProviderContainer(
    overrides: [
      initialUiStateProvider.overrideWithValue(const UiStateFile(layout: LayoutState())),
      uiStateStoreProvider.overrideWithValue(UiStateStore('/nonexistent-dir/ui_state.json')),
    ],
  );
}

void main() {
  // Under 30 px the panel closes and keeps its last width
  test('side panel closes under 30 px and keeps its width', () {
    final c = _container();
    addTearDown(c.dispose);
    final ctrl = c.read(layoutProvider.notifier);
    ctrl.setSidePanelWidth(400);
    ctrl.setSidePanelWidth(20);
    final state = c.read(layoutProvider);
    expect(state.sidePanelOpen, isFalse);
    expect(state.sidePanelWidth, 400);
  });

  // Between 30 and 250 px the panel opens at the 250 px minimum
  test('side panel opens at least 250 px wide', () {
    final c = _container();
    addTearDown(c.dispose);
    final ctrl = c.read(layoutProvider.notifier);
    ctrl.setSidePanelWidth(100);
    final state = c.read(layoutProvider);
    expect(state.sidePanelOpen, isTrue);
    expect(state.sidePanelWidth, 250);
  });

  // Toggle reverses the open state
  test('toggles drawer, side panel and log', () {
    final c = _container();
    addTearDown(c.dispose);
    final ctrl = c.read(layoutProvider.notifier);
    ctrl.toggleDrawer();
    ctrl.toggleSidePanel();
    ctrl.toggleLog();
    final state = c.read(layoutProvider);
    expect(state.drawerOpen, isTrue);
    expect(state.sidePanelOpen, isFalse);
    expect(state.logOpen, isFalse);
  });

  // Log height never below 80 px
  test('log height has a minimum of 80 px', () {
    final c = _container();
    addTearDown(c.dispose);
    c.read(layoutProvider.notifier).setLogHeight(10);
    expect(c.read(layoutProvider).logHeight, 80);
  });
}
