import 'package:material_ui/material_ui.dart';

// Design tokens shared by the whole application (spec 01-interface §2)
abstract final class Tokens {
  // Accent (selection, focus, primary button, links)
  static const accentLight = Color(0xFF335C67);
  static const accentDark = Color(0xFF8FC3CF);
  static const onAccentLight = Color(0xFFFFFFFF);
  static const onAccentDark = Color(0xFF0E1416);
  static const accentSoftLight = Color(0xFFE3EEF0);
  static const accentSoftDark = Color(0x248FC3CF);

  // Surfaces
  static const windowLight = Color(0xFFF8F9F9);
  static const windowDark = Color(0xFF0E1416);
  static const paneLight = Color(0xFFFFFFFF);
  static const paneDark = Color(0xFF141B1E);
  static const sunkenLight = Color(0xFFF3F5F5);
  static const sunkenDark = Color(0xFF10171A);

  // Lines and text
  static const lineLight = Color(0xFFE2E7E8);
  static const lineDark = Color(0xFF233034);
  static const inkLight = Color(0xFF132022);
  static const inkDark = Color(0xFFE4ECEE);
  static const mutedLight = Color(0xFF5F6F73);
  static const mutedDark = Color(0xFF93A4A8);
  static const faintLight = Color(0xFF95A3A6);
  static const faintDark = Color(0xFF64767A);

  // Activity dot in the topic tree and charts
  static const activityLight = Color(0xFF3D8797);
  static const activityDark = Color(0xFF7FC4D4);

  // Status colors (connected, in progress, failure)
  static const okLight = Color(0xFF1F9D63);
  static const okDark = Color(0xFF4CC38A);
  static const warnLight = Color(0xFFC77A0A);
  static const warnDark = Color(0xFFF0B050);
  static const errorLight = Color(0xFFD14343);
  static const errorDark = Color(0xFFF07171);

  // Value colors in the topic tree and details
  static const valueNumberLight = Color(0xFF2563C9);
  static const valueNumberDark = Color(0xFF7AB0FF);
  static const valueStringLight = Color(0xFFA2501B);
  static const valueStringDark = Color(0xFFE8A070);
  static const valueBoolLight = Color(0xFF8A3FC4);
  static const valueBoolDark = Color(0xFFC9A0FF);

  // Hover tint: ink at 5 % alpha
  static const hoverLight = Color(0x0D132022);
  static const hoverDark = Color(0x0DE4ECEE);

  // Brand colors of the scheme (secondary is not used by the UI)
  static const secondary = Color(0xFFFFC107);
  static const onSecondary = Color(0xDE000000);

  // Aliases of the palette roles above
  static const primaryLight = accentLight;
  static const primaryDark = accentDark;
  static const backgroundLight = windowLight;
  static const backgroundDark = windowDark;
  static const surfaceLight = paneLight;
  static const surfaceDark = paneDark;
  static const topBarLight = sunkenLight;
  static const topBarDark = sunkenDark;
  static const textPrimaryLight = inkLight;
  static const textPrimaryDark = inkDark;
  static const textSecondaryLight = mutedLight;
  static const textSecondaryDark = mutedDark;
  static const dividerLight = lineLight;
  static const dividerDark = lineDark;
  static const selectedLight = accentSoftLight;
  static const selectedDark = accentSoftDark;
  static const stateOnline = okLight;
  static const stateConnecting = warnLight;
  static const stateOffline = errorLight;
  static const warning = warnLight;
  static const treeActivityLight = activityLight;
  static const treeActivityDark = activityDark;
  static const indicatorDisc = Color(0xFFEEEEEE);

  // Modal scrim
  static const scrim = Color(0x80000000);

  // Mono font for topics, values and code
  static const monoFontFamily = 'Menlo';
  static const monoFontFallback = ['SF Mono', 'Consolas', 'monospace'];

  // Corner radii: controls, cards and dialogs or menus, windows
  static const radius = 6.0;
  static const radiusControl = 6.0;
  static const radiusCard = 10.0;
  static const radiusWindow = 12.0;

  // Window chrome: toolbar and status bar heights, traffic lights inset
  static const topBarHeight = 44.0;
  static const statusBarHeight = 26.0;
  static const macTrafficLightInset = 76.0;

  // Topic tree row geometry
  static const treeRowHeight = 26.0;
  static const treeRowHeightCompact = 22.0;
  static const treeRowHeightTouch = 44.0;
  static const treeIndent = 16.0;
  static const treeChevronWidth = 18.0;

  // Other sizes
  static const drawerWidth = 300.0;
  static const sidePanelMinWidth = 250.0;
  static const sidePanelCloseThreshold = 30.0;
  static const sidePanelDefaultFraction = 0.40;
  static const splitterHandle = 1.0;
  static const splitterHitArea = 8.0;
  static const activityLogDefaultHeight = 200.0;
  static const activityLogMinHeight = 80.0;
  static const windowDefaultSize = Size(1024, 720);
  static const windowMinSize = Size(800, 500);
  static const dialogSize = Size(680, 480);
  static const topBarProfileMaxWidth = 280.0;
  static const treeFontSize = 13.0;
  static const treeBadgeFontSize = 10.0;
  static const payloadFontSize = 12.0;

  // Characters or bytes shown in a details tab before cutting
  static const payloadDisplayMax = 256 * 1024;

  // Durations
  static const hover = Duration(milliseconds: 150);
  static const leave = Duration(milliseconds: 195);
  static const enter = Duration(milliseconds: 225);
  static const expand = Duration(milliseconds: 300);
  static const autosaveDelay = Duration(milliseconds: 500);
  static const statusActivityVisible = Duration(seconds: 5);
  static const treeBlink = Duration(milliseconds: 500);
  static const treeBlinkMaxAge = Duration(seconds: 3);
}
