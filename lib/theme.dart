import 'package:material_ui/material_ui.dart';

import 'ui/widgets/lizi_motion.dart';

/// 热力图色阶。壳层始终是纸面墨绿，不跟 Forui / 高饱和 Material 走。
class LiziPalette {
  const LiziPalette({
    required this.id,
    required this.label,
    required this.seed,
    required this.heatEmpty,
    required this.heat1,
    required this.heat2,
    required this.heat3,
    required this.snake,
    required this.onPrimary,
  });

  final String id;
  final String label;
  final Color seed;
  final Color heatEmpty;
  final Color heat1;
  final Color heat2;
  final Color heat3;
  final Color snake;
  final Color onPrimary;
}

/// 参考 Wenku8：纸面底、墨色字、细描边、小圆角。
abstract final class LiziTheme {
  static const Color paper = Color(0xFFF4F3EF);
  static const Color cream = Color(0xFFFDFCFA);
  static const Color milk = Color(0xFFFEFDF8);
  static const Color ink = Color(0xFF181818);
  static const Color muted = Color(0xFF646B62);
  static const Color hairline = Color(0xFFD8DBD5);
  static const Color sage = Color(0xFF607D71);
  static const Color darkPaper = Color(0xFF191919);
  static const Color darkCream = Color(0xFF242424);
  static const Color darkInk = Color(0xFFF2F2F2);
  static const Color darkMuted = Color(0xFFB7B7B7);
  static const Color darkHairline = Color(0xFF3C3C3C);

  static const double radiusControl = 8;
  static const double radiusCard = 8;
  static const double radiusDock = 28;
  static const double dockHeight = 54;
  static const double dockBottomGap = 12;

  static const paperSage = LiziPalette(
    id: 'paper',
    label: '纸面',
    seed: sage,
    heatEmpty: Color(0xFFE7EBE6),
    heat1: Color(0xFFB7C9BE),
    heat2: Color(0xFF7A9A88),
    heat3: sage,
    snake: Color(0xFF2F4A3F),
    onPrimary: milk,
  );

  static const amber = LiziPalette(
    id: 'amber',
    label: '琥珀',
    seed: Color(0xFFB45309),
    heatEmpty: Color(0xFFEDE8DF),
    heat1: Color(0xFFFCD34D),
    heat2: Color(0xFFF59E0B),
    heat3: Color(0xFFB45309),
    snake: Color(0xFF7C2D12),
    onPrimary: Color(0xFFFFFBEB),
  );

  static const forest = LiziPalette(
    id: 'forest',
    label: '林绿',
    seed: Color(0xFF166534),
    heatEmpty: Color(0xFFE7EBE6),
    heat1: Color(0xFF9BE9A8),
    heat2: Color(0xFF40C463),
    heat3: Color(0xFF216E39),
    snake: Color(0xFF14532D),
    onPrimary: Color(0xFFF0FDF4),
  );

  static const zinc = LiziPalette(
    id: 'zinc',
    label: '锌灰',
    seed: Color(0xFF3F3F46),
    heatEmpty: Color(0xFFE4E4E7),
    heat1: Color(0xFFA1A1AA),
    heat2: Color(0xFF71717A),
    heat3: Color(0xFF3F3F46),
    snake: Color(0xFF18181B),
    onPrimary: Color(0xFFFAFAFA),
  );

  static const rose = LiziPalette(
    id: 'rose',
    label: '玫瑰',
    seed: Color(0xFF9F1239),
    heatEmpty: Color(0xFFF3E8EB),
    heat1: Color(0xFFF9A8D4),
    heat2: Color(0xFFF43F5E),
    heat3: Color(0xFF9F1239),
    snake: Color(0xFF881337),
    onPrimary: Color(0xFFFFF1F2),
  );

  static const List<LiziPalette> all = [
    paperSage,
    amber,
    forest,
    zinc,
    rose,
  ];

  static LiziPalette of(String id) {
    for (final p in all) {
      if (p.id == id) return p;
    }
    return paperSage;
  }

  static String nextId(String id) {
    final i = all.indexWhere((p) => p.id == id);
    return all[(i < 0 ? 0 : i + 1) % all.length].id;
  }

  static ThemeData light([String id = 'paper']) =>
      _build(Brightness.light, of(id));

  static ThemeData dark([String id = 'paper']) =>
      _build(Brightness.dark, of(id));

  static ThemeData _build(Brightness brightness, LiziPalette palette) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(
      seedColor: palette.seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    ).copyWith(
      surface: dark ? darkPaper : paper,
      onSurface: dark ? darkInk : ink,
      onSurfaceVariant: dark ? darkMuted : muted,
      surfaceContainerLowest: dark ? const Color(0xFF141414) : milk,
      surfaceContainerLow: dark ? darkCream : cream,
      surfaceContainer: dark ? const Color(0xFF2D2D2D) : cream,
      surfaceContainerHigh: dark ? const Color(0xFF333333) : const Color(0xFFF7F6F2),
      surfaceContainerHighest: dark ? const Color(0xFF3A3A3A) : const Color(0xFFEEEDE8),
      outline: dark ? const Color(0xFF7A7A7A) : const Color(0xFFB8BDB4),
      outlineVariant: dark ? darkHairline : hairline,
      surfaceTint: Colors.transparent,
      primary: palette.seed,
      onPrimary: palette.onPrimary,
    );
    final r = radiusControl;
    final rc = radiusCard;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        titleTextStyle: TextStyle(
          fontSize: 23,
          height: 1.18,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.7,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        color: scheme.surfaceContainerLow,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rc),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: scheme.onPrimary,
          backgroundColor: scheme.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(r),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outlineVariant),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(r),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          foregroundColor: scheme.onSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(r),
          ),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(r),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(r),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(r),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        elevation: 0,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: TextStyle(color: scheme.onInverseSurface, height: 1.5),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
        ),
      ),
      expansionTileTheme: ExpansionTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rc),
        ),
        collapsedShape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rc),
        ),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(r),
        ),
      ),
      dividerColor: scheme.outlineVariant,
    );
  }

  static double dockClearance(BuildContext context) {
    return MediaQuery.paddingOf(context).bottom + dockHeight + dockBottomGap + 16;
  }

  /// 二级页没有底栏，只留安全区。
  static double nestedClearance(BuildContext context) {
    return MediaQuery.paddingOf(context).bottom + 24;
  }
}

/// 当前外观，给 MaterialApp 听。
class LiziAppearance extends ChangeNotifier {
  LiziAppearance({this._themeId = 'paper'});

  String _themeId;

  String get themeId => _themeId;

  LiziPalette get palette => LiziTheme.of(_themeId);

  void apply(String id) {
    final next = LiziTheme.of(id).id;
    if (next == _themeId) return;
    _themeId = next;
    notifyListeners();
  }
}

/// 圆钮：参考库子页左回、右操作。
class PaperCircleButton extends StatelessWidget {
  const PaperCircleButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.tooltip,
    this.filled = false,
    this.foregroundColor,
    this.backgroundColor,
    this.size = 40,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final String? tooltip;
  final bool filled;
  final Color? foregroundColor;
  final Color? backgroundColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final rawBg = backgroundColor ??
        (filled ? scheme.primary : scheme.surfaceContainerLowest);
    final rawFg = foregroundColor ?? (filled ? scheme.onPrimary : scheme.onSurface);
    final bg = enabled ? rawBg : rawBg.withValues(alpha: 0.45);
    final fg = enabled ? rawFg : rawFg.withValues(alpha: 0.4);
    final iconSize = size >= 48 ? 22.0 : 18.0;
    final button = Material(
      color: bg,
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox(
          width: size,
          height: size,
          child: IconTheme(
            data: IconThemeData(color: fg, size: iconSize),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: fg),
              child: Center(child: child),
            ),
          ),
        ),
      ),
    );
    if (tooltip == null) {
      return PressScale(enabled: enabled, child: button);
    }
    return Tooltip(
      message: tooltip!,
      child: PressScale(enabled: enabled, child: button),
    );
  }
}

/// 页眉。子页用 [onBack] 时：左圆钮、中标题、可选右圆钮。
class LiziMasthead extends StatelessWidget {
  const LiziMasthead({
    super.key,
    required this.title,
    required this.code,
    this.actions = const [],
    this.onBack,
    this.trailing,
  });

  final String title;
  final String code;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (onBack != null) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            PaperCircleButton(
              onPressed: onBack!,
              child: Icon(Icons.chevron_left, color: scheme.onSurface),
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    code,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 9,
                      letterSpacing: 1.2,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            trailing ??
                (actions.isEmpty
                    ? const SizedBox(width: 44, height: 44)
                    : Row(mainAxisSize: MainAxisSize.min, children: actions)),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 8, 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 23,
                    height: 1.18,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.7,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  code,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9,
                    height: 1.35,
                    letterSpacing: 1.05,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
        ],
      ),
    );
  }
}
