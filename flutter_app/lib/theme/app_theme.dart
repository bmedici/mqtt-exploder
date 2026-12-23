import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

// Colors without a Material slot (toolbar, text roles, status and value colors)
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.topBar,
    required this.textSecondary,
    required this.divider,
    required this.hover,
    required this.selected,
    required this.stateOnline,
    required this.stateConnecting,
    required this.stateOffline,
    required this.warning,
    required this.sunken,
    required this.line,
    required this.ink,
    required this.muted,
    required this.faint,
    required this.accentSoft,
    required this.activity,
    required this.ok,
    required this.warn,
    required this.error,
    required this.valueNumber,
    required this.valueString,
    required this.valueBool,
  });

  // Light palette
  static const light = AppColors(
    topBar: Tokens.sunkenLight,
    textSecondary: Tokens.mutedLight,
    divider: Tokens.lineLight,
    hover: Tokens.hoverLight,
    selected: Tokens.accentSoftLight,
    stateOnline: Tokens.okLight,
    stateConnecting: Tokens.warnLight,
    stateOffline: Tokens.errorLight,
    warning: Tokens.warnLight,
    sunken: Tokens.sunkenLight,
    line: Tokens.lineLight,
    ink: Tokens.inkLight,
    muted: Tokens.mutedLight,
    faint: Tokens.faintLight,
    accentSoft: Tokens.accentSoftLight,
    activity: Tokens.activityLight,
    ok: Tokens.okLight,
    warn: Tokens.warnLight,
    error: Tokens.errorLight,
    valueNumber: Tokens.valueNumberLight,
    valueString: Tokens.valueStringLight,
    valueBool: Tokens.valueBoolLight,
  );

  // Dark palette
  static const dark = AppColors(
    topBar: Tokens.sunkenDark,
    textSecondary: Tokens.mutedDark,
    divider: Tokens.lineDark,
    hover: Tokens.hoverDark,
    selected: Tokens.accentSoftDark,
    stateOnline: Tokens.okDark,
    stateConnecting: Tokens.warnDark,
    stateOffline: Tokens.errorDark,
    warning: Tokens.warnDark,
    sunken: Tokens.sunkenDark,
    line: Tokens.lineDark,
    ink: Tokens.inkDark,
    muted: Tokens.mutedDark,
    faint: Tokens.faintDark,
    accentSoft: Tokens.accentSoftDark,
    activity: Tokens.activityDark,
    ok: Tokens.okDark,
    warn: Tokens.warnDark,
    error: Tokens.errorDark,
    valueNumber: Tokens.valueNumberDark,
    valueString: Tokens.valueStringDark,
    valueBool: Tokens.valueBoolDark,
  );

  // Aliases mapped onto the palette roles
  final Color topBar;
  final Color textSecondary;
  final Color divider;
  final Color hover;
  final Color selected;
  final Color stateOnline;
  final Color stateConnecting;
  final Color stateOffline;
  final Color warning;

  // New palette roles
  final Color sunken;
  final Color line;
  final Color ink;
  final Color muted;
  final Color faint;
  final Color accentSoft;
  final Color activity;
  final Color ok;
  final Color warn;
  final Color error;
  final Color valueNumber;
  final Color valueString;
  final Color valueBool;

  // Copy with some colors replaced
  @override
  AppColors copyWith({
    Color? topBar,
    Color? textSecondary,
    Color? divider,
    Color? hover,
    Color? selected,
    Color? stateOnline,
    Color? stateConnecting,
    Color? stateOffline,
    Color? warning,
    Color? sunken,
    Color? line,
    Color? ink,
    Color? muted,
    Color? faint,
    Color? accentSoft,
    Color? activity,
    Color? ok,
    Color? warn,
    Color? error,
    Color? valueNumber,
    Color? valueString,
    Color? valueBool,
  }) {
    return AppColors(
      topBar: topBar ?? this.topBar,
      textSecondary: textSecondary ?? this.textSecondary,
      divider: divider ?? this.divider,
      hover: hover ?? this.hover,
      selected: selected ?? this.selected,
      stateOnline: stateOnline ?? this.stateOnline,
      stateConnecting: stateConnecting ?? this.stateConnecting,
      stateOffline: stateOffline ?? this.stateOffline,
      warning: warning ?? this.warning,
      sunken: sunken ?? this.sunken,
      line: line ?? this.line,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      faint: faint ?? this.faint,
      accentSoft: accentSoft ?? this.accentSoft,
      activity: activity ?? this.activity,
      ok: ok ?? this.ok,
      warn: warn ?? this.warn,
      error: error ?? this.error,
      valueNumber: valueNumber ?? this.valueNumber,
      valueString: valueString ?? this.valueString,
      valueBool: valueBool ?? this.valueBool,
    );
  }

  // Interpolate between two palettes (theme animation)
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) {
    // Different extension type: keep this one
    if (other is! AppColors) {
      return this;
    }
    return AppColors(
      topBar: Color.lerp(topBar, other.topBar, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      divider: Color.lerp(divider, other.divider, t)!,
      hover: Color.lerp(hover, other.hover, t)!,
      selected: Color.lerp(selected, other.selected, t)!,
      stateOnline: Color.lerp(stateOnline, other.stateOnline, t)!,
      stateConnecting: Color.lerp(stateConnecting, other.stateConnecting, t)!,
      stateOffline: Color.lerp(stateOffline, other.stateOffline, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      sunken: Color.lerp(sunken, other.sunken, t)!,
      line: Color.lerp(line, other.line, t)!,
      ink: Color.lerp(ink, other.ink, t)!,
      muted: Color.lerp(muted, other.muted, t)!,
      faint: Color.lerp(faint, other.faint, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
      activity: Color.lerp(activity, other.activity, t)!,
      ok: Color.lerp(ok, other.ok, t)!,
      warn: Color.lerp(warn, other.warn, t)!,
      error: Color.lerp(error, other.error, t)!,
      valueNumber: Color.lerp(valueNumber, other.valueNumber, t)!,
      valueString: Color.lerp(valueString, other.valueString, t)!,
      valueBool: Color.lerp(valueBool, other.valueBool, t)!,
    );
  }
}

// Light theme: Material 3, scheme built by hand from Tokens
ThemeData buildLightTheme() {
  // Scheme values from the light tokens
  final scheme = ColorScheme(
    brightness: Brightness.light,
    primary: Tokens.accentLight,
    onPrimary: Tokens.onAccentLight,
    secondary: Tokens.secondary,
    onSecondary: Tokens.onSecondary,
    error: Tokens.errorLight,
    onError: Colors.white,
    surface: Tokens.paneLight,
    onSurface: Tokens.inkLight,
    onSurfaceVariant: Tokens.mutedLight,
    outline: Tokens.lineLight,
    outlineVariant: Tokens.lineLight,
  );
  return _buildTheme(scheme: scheme, background: Tokens.windowLight, colors: AppColors.light);
}

// Dark theme: Material 3, scheme built by hand from Tokens
ThemeData buildDarkTheme() {
  // Scheme values from the dark tokens
  final scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: Tokens.accentDark,
    onPrimary: Tokens.onAccentDark,
    secondary: Tokens.secondary,
    onSecondary: Tokens.onSecondary,
    error: Tokens.errorDark,
    onError: Tokens.onSecondary,
    surface: Tokens.paneDark,
    onSurface: Tokens.inkDark,
    onSurfaceVariant: Tokens.mutedDark,
    outline: Tokens.lineDark,
    outlineVariant: Tokens.lineDark,
  );
  return _buildTheme(scheme: scheme, background: Tokens.windowDark, colors: AppColors.dark);
}

// Shared theme body: density, radius, borders, text sizes, controls
ThemeData _buildTheme({
  required ColorScheme scheme,
  required Color background,
  required AppColors colors,
}) {
  // Base Material 3 theme, system font
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    visualDensity: VisualDensity.compact,
    scaffoldBackgroundColor: background,
    dividerColor: colors.divider,
    extensions: [colors],
  );

  // Control radius 6 (buttons, inputs)
  final controlShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(Tokens.radiusControl));

  // Card radius 10 with a 1 px line border instead of a shadow
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(Tokens.radiusCard),
    side: BorderSide(color: colors.line),
  );

  // Text sizes 20 / 15 / 13 / 12 / 11
  final text = base.textTheme;
  final textTheme = text.copyWith(
    titleLarge: text.titleLarge!.copyWith(fontSize: 20, fontWeight: FontWeight.w500),
    titleMedium: text.titleMedium!.copyWith(fontSize: 15, fontWeight: FontWeight.w500),
    bodyLarge: text.bodyLarge!.copyWith(fontSize: 15),
    bodyMedium: text.bodyMedium!.copyWith(fontSize: 13),
    bodySmall: text.bodySmall!.copyWith(fontSize: 12),
    labelLarge: text.labelLarge!.copyWith(fontSize: 13, fontWeight: FontWeight.w500),
    labelMedium: text.labelMedium!.copyWith(fontSize: 12),
    labelSmall: text.labelSmall!.copyWith(fontSize: 11),
  );

  // Line-colored control border, accent on focus
  final inputBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(Tokens.radiusControl),
    borderSide: BorderSide(color: colors.line),
  );

  return base.copyWith(
    textTheme: textTheme,
    filledButtonTheme: FilledButtonThemeData(style: _buttonStyle(controlShape)),
    elevatedButtonTheme: ElevatedButtonThemeData(style: _buttonStyle(controlShape)),
    outlinedButtonTheme: OutlinedButtonThemeData(style: _buttonStyle(controlShape)),
    textButtonTheme: TextButtonThemeData(style: _buttonStyle(controlShape)),
    // Cards and dialogs: flat, bordered
    cardTheme: CardThemeData(elevation: 0, color: scheme.surface, shape: cardShape),
    dialogTheme: DialogThemeData(elevation: 0, backgroundColor: scheme.surface, shape: cardShape),
    // Menus: flat, bordered
    popupMenuTheme: PopupMenuThemeData(elevation: 0, color: scheme.surface, shape: cardShape),
    // Tabs: sentence case, 2 px accent indicator
    tabBarTheme: TabBarThemeData(
      labelColor: colors.ink,
      unselectedLabelColor: colors.muted,
      labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      indicator: UnderlineTabIndicator(borderSide: BorderSide(color: scheme.primary, width: 2)),
      dividerColor: colors.line,
    ),
    // Dense inputs on a sunken fill, line border, accent on focus
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: colors.sunken,
      border: inputBorder,
      enabledBorder: inputBorder,
      disabledBorder: inputBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Tokens.radiusControl),
        borderSide: BorderSide(color: scheme.primary),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Tokens.radiusControl),
        borderSide: BorderSide(color: scheme.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Tokens.radiusControl),
        borderSide: BorderSide(color: scheme.error),
      ),
    ),
    // 1 px line dividers
    dividerTheme: DividerThemeData(color: colors.line, thickness: 1, space: 1),
    // Small tooltips, radius 6
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: scheme.inverseSurface,
        borderRadius: BorderRadius.circular(Tokens.radiusControl),
      ),
      textStyle: TextStyle(fontSize: 12, color: scheme.onInverseSurface),
    ),
  );
}

// Button labels: 13 px / 500, sentence case
ButtonStyle _buttonStyle(OutlinedBorder shape) {
  return ButtonStyle(
    shape: WidgetStatePropertyAll<OutlinedBorder>(shape),
    textStyle: const WidgetStatePropertyAll<TextStyle>(
      TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
    ),
  );
}
