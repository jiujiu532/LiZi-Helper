import 'package:material_ui/material_ui.dart';

import 'data/font_manager.dart';
import 'ui/widgets/lizi_motion.dart';
import 'ui/widgets/milk_glass.dart';

/// 首页扉页展示模式。
enum CoverMode {
  defaultArt,
  customImage,
  archiveOnly;

  static CoverMode fromName(String? raw) {
    for (final v in CoverMode.values) {
      if (v.name == raw) return v;
    }
    return CoverMode.defaultArt;
  }

  String get label => switch (this) {
        CoverMode.defaultArt => '默认插画',
        CoverMode.customImage => '相册封面',
        CoverMode.archiveOnly => '纯档案',
      };
}

/// 莫奈全屏配色与极简黑白主题色板。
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
    required this.swatches,
    this.monochrome = false,
    this.preferredMode,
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

  /// 三段色卡预览（主色、柔和中调、浅雾调），用于外观页选择卡。
  final List<Color> swatches;

  /// 纯黑白无色偏主题标记（跳过 HCT 染色，确保纯白 #FFFFFF / 纯黑 #000000 零偏色）。
  final bool monochrome;

  /// 选中此预设时优先联动的明暗模式（如纯白 → 浅色，纯黑 → 深色）。
  final ThemeMode? preferredMode;

  /// 从任意莫奈种子色动态派生一整套柔和色板（图片取色使用）。
  factory LiziPalette.fromSeed(
    Color seed, {
    String id = 'custom',
    String label = '图片取色',
  }) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: Brightness.light,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );
    final primary = scheme.primary;
    final soft = Color.lerp(Colors.white, primary, 0.28)!;
    final mist = Color.lerp(Colors.white, scheme.tertiary, 0.22)!;
    final deep = Color.lerp(primary, const Color(0xFF141616), 0.36)!;
    return LiziPalette(
      id: id,
      label: label,
      seed: primary,
      heatEmpty: Color.lerp(const Color(0xFFECECE8), primary, 0.08)!,
      heat1: Color.lerp(Colors.white, primary, 0.34)!,
      heat2: Color.lerp(Colors.white, primary, 0.66)!,
      heat3: primary,
      snake: deep,
      onPrimary: scheme.onPrimary,
      swatches: [primary, soft, mist],
    );
  }
}

/// 奶白玻璃 × 莫奈柔雾档案设计系统。
abstract final class LiziTheme {
  static const Color paper = Color(0xFFF4F3EF);
  static const Color cream = Color(0xFFFDFCFA);
  static const Color milk = Color(0xFFFEFDF8);
  static const Color ink = Color(0xFF181918);
  static const Color muted = Color(0xFF616762);
  static const Color hairline = Color(0xFFD8DBD5);
  static const Color sage = Color(0xFF4E7A69);
  static const Color darkPaper = Color(0xFF161717);
  static const Color darkCream = Color(0xFF212224);
  static const Color darkInk = Color(0xFFF2F3F4);
  static const Color darkMuted = Color(0xFFB4B7BC);
  static const Color darkHairline = Color(0xFF36383B);

  static const double radiusControl = 12;
  static const double radiusCard = 16;
  static const double radiusDock = 28;
  static const double dockHeight = 56;
  static const double dockBottomGap = 12;

  /// 1. 雾松（默认）
  static const mist = LiziPalette(
    id: 'mist',
    label: '雾松',
    seed: Color(0xFF4E7A69),
    heatEmpty: Color(0xFFE6ECE8),
    heat1: Color(0xFFB1D1C2),
    heat2: Color(0xFF72A48F),
    heat3: Color(0xFF4E7A69),
    snake: Color(0xFF27453A),
    onPrimary: Color(0xFFFCFDFB),
    swatches: [Color(0xFF2D6A56), Color(0xFF9EDEC4), Color(0xFFCDEEF7)],
  );

  /// 2. 浅海
  static const sea = LiziPalette(
    id: 'sea',
    label: '浅海',
    seed: Color(0xFF2B6F93),
    heatEmpty: Color(0xFFE5EEF4),
    heat1: Color(0xFFA8D3EC),
    heat2: Color(0xFF59A2CC),
    heat3: Color(0xFF2B6F93),
    snake: Color(0xFF19425B),
    onPrimary: Color(0xFFF9FCFF),
    swatches: [Color(0xFF216485), Color(0xFFB8E2FA), Color(0xFFDFD8FB)],
  );

  /// 3. 鸢尾
  static const iris = LiziPalette(
    id: 'iris',
    label: '鸢尾',
    seed: Color(0xFF6B5A94),
    heatEmpty: Color(0xFFECE8F4),
    heat1: Color(0xFFC9BCE8),
    heat2: Color(0xFF9380C4),
    heat3: Color(0xFF6B5A94),
    snake: Color(0xFF3E315C),
    onPrimary: Color(0xFFFCF9FF),
    swatches: [Color(0xFF61518A), Color(0xFFE0D4FC), Color(0xFFFADAE4)],
  );

  /// 4. 胭脂
  static const rouge = LiziPalette(
    id: 'rouge',
    label: '胭脂',
    seed: Color(0xFF9C4E62),
    heatEmpty: Color(0xFFF3E9EC),
    heat1: Color(0xFFE9BCC8),
    heat2: Color(0xFFC57B8F),
    heat3: Color(0xFF9C4E62),
    snake: Color(0xFF5D2736),
    onPrimary: Color(0xFFFFFAFB),
    swatches: [Color(0xFF8F4758), Color(0xFFFCD6DF), Color(0xFFFDE0C8)],
  );

  /// 5. 麦穗
  static const wheat = LiziPalette(
    id: 'wheat',
    label: '麦穗',
    seed: Color(0xFF957232),
    heatEmpty: Color(0xFFF1ECE2),
    heat1: Color(0xFFE6D09B),
    heat2: Color(0xFFC19B52),
    heat3: Color(0xFF957232),
    snake: Color(0xFF5A4318),
    onPrimary: Color(0xFFFFFCF5),
    swatches: [Color(0xFF83621E), Color(0xFFF5D88B), Color(0xFFC8EBC9)],
  );

  /// 6. 石墨
  static const graphite = LiziPalette(
    id: 'graphite',
    label: '石墨',
    seed: Color(0xFF475A6E),
    heatEmpty: Color(0xFFE7EAEE),
    heat1: Color(0xFFB5C4D4),
    heat2: Color(0xFF7992AA),
    heat3: Color(0xFF475A6E),
    snake: Color(0xFF253240),
    onPrimary: Color(0xFFFAFCFF),
    swatches: [Color(0xFF365E84), Color(0xFFC8E4FC), Color(0xFFEAD4FA)],
  );

  /// 7. 樱吹
  static const sakura = LiziPalette(
    id: 'sakura',
    label: '樱吹',
    seed: Color(0xFFC86884),
    heatEmpty: Color(0xFFF6ECF0),
    heat1: Color(0xFFF3C3D3),
    heat2: Color(0xFFDC91A8),
    heat3: Color(0xFFC86884),
    snake: Color(0xFF773147),
    onPrimary: Color(0xFFFFFAFC),
    swatches: [Color(0xFFC86884), Color(0xFFF9CFDC), Color(0xFFFDEBF1)],
  );

  /// 8. 晴岚
  static const sky = LiziPalette(
    id: 'sky',
    label: '晴岚',
    seed: Color(0xFF2A7BB8),
    heatEmpty: Color(0xFFE6F0F8),
    heat1: Color(0xFFAAD3F3),
    heat2: Color(0xFF5FA2D8),
    heat3: Color(0xFF2A7BB8),
    snake: Color(0xFF174970),
    onPrimary: Color(0xFFF8FCFF),
    swatches: [Color(0xFF2A7BB8), Color(0xFFB3DBFA), Color(0xFFE2F2FE)],
  );

  /// 9. 翠竹
  static const jade = LiziPalette(
    id: 'jade',
    label: '翠竹',
    seed: Color(0xFF2D7D60),
    heatEmpty: Color(0xFFE5F0EB),
    heat1: Color(0xFFA6DBC4),
    heat2: Color(0xFF5DAE8E),
    heat3: Color(0xFF2D7D60),
    snake: Color(0xFF174A38),
    onPrimary: Color(0xFFF8FDFA),
    swatches: [Color(0xFF2D7D60), Color(0xFFA6DFC7), Color(0xFFDBF4E9)],
  );

  /// 10. 琥珀
  static const amberTea = LiziPalette(
    id: 'amber_tea',
    label: '琥珀',
    seed: Color(0xFFB86034),
    heatEmpty: Color(0xFFF5ECE6),
    heat1: Color(0xFFF0C3A8),
    heat2: Color(0xFFD68D64),
    heat3: Color(0xFFB86034),
    snake: Color(0xFF6E3519),
    onPrimary: Color(0xFFFFFAF7),
    swatches: [Color(0xFFB86034), Color(0xFFF4C4A4), Color(0xFFFCE7D6)],
  );

  /// 11. 纯白（极简画廊白，零色偏）
  static const pureWhite = LiziPalette(
    id: 'pure_white',
    label: '纯白',
    seed: Color(0xFF181A1F),
    heatEmpty: Color(0xFFECEEF2),
    heat1: Color(0xFFC2C7D0),
    heat2: Color(0xFF6B7280),
    heat3: Color(0xFF181A1F),
    snake: Color(0xFF0C0D10),
    onPrimary: Color(0xFFFFFFFF),
    swatches: [Color(0xFFFFFFFF), Color(0xFFECEFF4), Color(0xFF181A1F)],
    monochrome: true,
    preferredMode: ThemeMode.light,
  );

  /// 12. 纯黑（极致 OLED 纯黑，零色偏）
  static const pureBlack = LiziPalette(
    id: 'pure_black',
    label: '纯黑',
    seed: Color(0xFF0A0B0E),
    heatEmpty: Color(0xFF1F2229),
    heat1: Color(0xFF5A606E),
    heat2: Color(0xFFAAB1BE),
    heat3: Color(0xFFF3F5F8),
    snake: Color(0xFFFFFFFF),
    onPrimary: Color(0xFF08090B),
    swatches: [Color(0xFF050608), Color(0xFF20232A), Color(0xFFF3F5F8)],
    monochrome: true,
    preferredMode: ThemeMode.dark,
  );

  // 向后兼容旧命名
  static const paperSage = mist;
  static const amber = wheat;
  static const forest = mist;
  static const zinc = graphite;
  static const rose = rouge;

  static const List<LiziPalette> all = [
    mist,
    sea,
    iris,
    rouge,
    wheat,
    graphite,
    sakura,
    sky,
    jade,
    amberTea,
    pureWhite,
    pureBlack,
  ];

  /// 将旧版 themeId 平滑映射到新版 12 套配色体系。
  static String normalizeId(String? raw) {
    final id = (raw ?? '').trim();
    switch (id) {
      case 'paper':
      case 'forest':
      case 'mist':
        return 'mist';
      case 'sea':
        return 'sea';
      case 'iris':
        return 'iris';
      case 'rose':
      case 'rouge':
        return 'rouge';
      case 'amber':
      case 'wheat':
        return 'wheat';
      case 'zinc':
      case 'graphite':
        return 'graphite';
      case 'sakura':
        return 'sakura';
      case 'sky':
        return 'sky';
      case 'jade':
        return 'jade';
      case 'amber_tea':
        return 'amber_tea';
      case 'white':
      case 'pure_white':
        return 'pure_white';
      case 'black':
      case 'pure_black':
        return 'pure_black';
      case 'custom':
        return 'custom';
      default:
        return 'mist';
    }
  }

  static LiziPalette of(String id, {int? customSeed}) {
    final norm = normalizeId(id);
    if (norm == 'custom' && customSeed != null) {
      return LiziPalette.fromSeed(Color(customSeed));
    }
    for (final p in all) {
      if (p.id == norm) return p;
    }
    return mist;
  }

  static String nextId(String id) {
    final norm = normalizeId(id);
    final i = all.indexWhere((p) => p.id == norm);
    return all[(i < 0 ? 0 : i + 1) % all.length].id;
  }

  static ThemeData light([
    String id = 'mist',
    int? customSeed,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  ]) =>
      _build(
        Brightness.light,
        of(id, customSeed: customSeed),
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      );

  static ThemeData dark([
    String id = 'mist',
    int? customSeed,
    String? fontFamily,
    List<String>? fontFamilyFallback,
  ]) =>
      _build(
        Brightness.dark,
        of(id, customSeed: customSeed),
        fontFamily: fontFamily,
        fontFamilyFallback: fontFamilyFallback,
      );

  /// 磨砂玻璃底色：浅色为奶白/纯白柔雾，深色为高不透明度烟熏曜石/纯黑玻璃（拒绝透色发虚）。
  static Color glassTint(BuildContext context, {double opacity = 0.76}) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final mono = LiziAppearanceScope.maybeOf(context)?.palette.monochrome ?? false;
    final Color base;
    if (mono) {
      base = dark ? const Color(0xFF141519) : const Color(0xFFFFFFFF);
    } else {
      base = dark
          ? Color.lerp(const Color(0xFF1F2228), scheme.primary, 0.03)!
          : Color.lerp(const Color(0xFFFEFEFC), scheme.surface, 0.32)!;
    }
    return base.withValues(alpha: opacity.clamp(0.0, 1.0));
  }

  /// 莫奈 5 阶色条预览（用于「主题与外观」页的实时预览卡）。
  static List<Color> previewBar(BuildContext context) {
    final s = Theme.of(context).colorScheme;
    return [
      s.primary,
      s.secondary,
      s.tertiary,
      s.primaryContainer,
      s.surfaceContainerHighest,
    ];
  }

  static ThemeData _build(
    Brightness brightness,
    LiziPalette palette, {
    String? fontFamily,
    List<String>? fontFamilyFallback,
  }) {
    final dark = brightness == Brightness.dark;
    final seeded = ColorScheme.fromSeed(
      seedColor: palette.seed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
    );

    // 莫奈柔雾全屏染色：背景、卡片、描边均轻柔吸收主色色相
    final Color surface;
    final Color containerLowest;
    final Color containerLow;
    final Color container;
    final Color containerHigh;
    final Color containerHighest;
    final Color outline;
    final Color outlineVariant;
    final Color onSurface;
    final Color onSurfaceVariant;
    final Color primary;
    final Color onPrimary;
    Color? secondaryOverride;
    Color? tertiaryOverride;
    Color? primaryContainerOverride;
    Color? onPrimaryContainerOverride;

    if (palette.monochrome) {
      if (dark) {
        final isPureBlack = palette.id == 'pure_black';
        // 纯黑：真 OLED #000000 漆黑底 + 极净银白高对比；纯白深色态：高对比冷炭黑
        surface = isPureBlack
            ? const Color(0xFF000000)
            : const Color(0xFF0D0E11);
        containerLowest = isPureBlack
            ? const Color(0xFF08090B)
            : const Color(0xFF13151A);
        containerLow = isPureBlack
            ? const Color(0xFF101115)
            : const Color(0xFF181A20);
        container = isPureBlack
            ? const Color(0xFF17191F)
            : const Color(0xFF20232B);
        containerHigh = isPureBlack
            ? const Color(0xFF21242C)
            : const Color(0xFF292D36);
        containerHighest = isPureBlack
            ? const Color(0xFF2C303A)
            : const Color(0xFF333843);
        outline = const Color(0xFF727885);
        outlineVariant = const Color(0xFF2D313B);
        onSurface = const Color(0xFFF6F7F9);
        onSurfaceVariant = const Color(0xFF9EA5B2);
        primary = const Color(0xFFF3F5F8);
        onPrimary = const Color(0xFF08090B);
        secondaryOverride = const Color(0xFFD0D5DD);
        tertiaryOverride = const Color(0xFFB0B7C3);
        primaryContainerOverride = const Color(0xFF23262E);
        onPrimaryContainerOverride = const Color(0xFFF3F5F8);
      } else {
        final isPureWhite = palette.id == 'pure_white';
        // 纯白：真画廊 #FFFFFF 极净雪白底 + 墨黑高对比；纯黑浅色态：极简银灰纸面 + 纯黑主色
        surface = isPureWhite
            ? const Color(0xFFFFFFFF)
            : const Color(0xFFF5F6F8);
        containerLowest = const Color(0xFFFFFFFF);
        containerLow = isPureWhite
            ? const Color(0xFFF8F9FB)
            : const Color(0xFFFDFDFE);
        container = const Color(0xFFF1F3F6);
        containerHigh = const Color(0xFFE8EBF0);
        containerHighest = const Color(0xFFDDE1E8);
        outline = const Color(0xFF8B929E);
        outlineVariant = const Color(0xFFDCE0E8);
        onSurface = const Color(0xFF111317);
        onSurfaceVariant = const Color(0xFF5F6672);
        primary = isPureWhite
            ? const Color(0xFF181A1F)
            : const Color(0xFF0B0C0F);
        onPrimary = const Color(0xFFFFFFFF);
        secondaryOverride = const Color(0xFF474D57);
        tertiaryOverride = const Color(0xFF6B7280);
        primaryContainerOverride = const Color(0xFFECEEF2);
        onPrimaryContainerOverride = const Color(0xFF111317);
      }
    } else if (dark) {
      // 深色曜石阶梯体系：极克制 3–5% 莫奈色相呼吸 + 明确明度分离，杜绝透色、发灰、脏蒙。
      surface = Color.lerp(const Color(0xFF0E0F12), palette.seed, 0.035)!;
      containerLowest =
          Color.lerp(const Color(0xFF14161A), palette.seed, 0.038)!;
      containerLow =
          Color.lerp(const Color(0xFF1A1D22), palette.seed, 0.042)!;
      container = Color.lerp(const Color(0xFF21242B), palette.seed, 0.045)!;
      containerHigh =
          Color.lerp(const Color(0xFF282C34), palette.seed, 0.052)!;
      containerHighest =
          Color.lerp(const Color(0xFF323741), palette.seed, 0.058)!;
      outline = Color.lerp(const Color(0xFF6B717B), palette.seed, 0.12)!;
      outlineVariant = Color.lerp(const Color(0xFF363B44), palette.seed, 0.10)!;
      onSurface = const Color(0xFFF3F4F6);
      onSurfaceVariant = const Color(0xFFA0A6B0);
      primary = Color.lerp(seeded.primary, palette.seed, 0.24)!;
      onPrimary =
          ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
              ? const Color(0xFFFCFDFF)
              : const Color(0xFF101315);
    } else {
      final mistyTone = Color.lerp(Colors.white, seeded.primary, 0.13)!;
      surface = Color.lerp(paper, mistyTone, 0.54)!;
      containerLowest = Color.lerp(const Color(0xFFFEFDFB), surface, 0.22)!;
      containerLow = Color.lerp(const Color(0xFFFCFBFA), surface, 0.40)!;
      container = Color.lerp(const Color(0xFFF8F7F4), surface, 0.62)!;
      containerHigh = Color.lerp(surface, seeded.primary, 0.068)!;
      containerHighest = Color.lerp(surface, seeded.primary, 0.125)!;
      outline = Color.lerp(const Color(0xFFA8AEA7), seeded.primary, 0.22)!;
      outlineVariant = Color.lerp(hairline, seeded.primary, 0.18)!;
      onSurface = Color.lerp(ink, seeded.onSurface, 0.35)!;
      onSurfaceVariant = Color.lerp(muted, seeded.onSurfaceVariant, 0.48)!;
      primary = palette.seed;
      onPrimary = palette.onPrimary;
    }

    final scheme = seeded.copyWith(
      surface: surface,
      onSurface: onSurface,
      onSurfaceVariant: onSurfaceVariant,
      surfaceContainerLowest: containerLowest,
      surfaceContainerLow: containerLow,
      surfaceContainer: container,
      surfaceContainerHigh: containerHigh,
      surfaceContainerHighest: containerHighest,
      outline: outline,
      outlineVariant: outlineVariant,
      surfaceTint: Colors.transparent,
      primary: primary,
      onPrimary: onPrimary,
      secondary: secondaryOverride ?? seeded.secondary,
      tertiary: tertiaryOverride ?? seeded.tertiary,
      primaryContainer: primaryContainerOverride ?? seeded.primaryContainer,
      onPrimaryContainer:
          onPrimaryContainerOverride ?? seeded.onPrimaryContainer,
    );

    const r = radiusControl;
    const rc = radiusCard;
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      brightness: brightness,
      fontFamily: fontFamily,
      fontFamilyFallback: fontFamilyFallback,
      scaffoldBackgroundColor: scheme.surface,
      splashFactory: InkRipple.splashFactory,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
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
        color: dark
            ? scheme.surfaceContainerLow
            : (palette.monochrome && palette.id == 'pure_white'
                ? const Color(0xFFFAFBFD)
                : scheme.surfaceContainerLowest),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rc),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: palette.monochrome ? 0.11 : 0.085)
                : (palette.monochrome
                    ? const Color(0xFFE2E5EC)
                    : scheme.outlineVariant.withValues(alpha: 0.38)),
            width: dark ? 0.85 : (palette.monochrome ? 0.9 : 0.7),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor:
            dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.10)
                : scheme.outlineVariant.withValues(alpha: 0.4),
            width: 0.8,
          ),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor:
            dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        modalBarrierColor: Colors.black.withValues(alpha: dark ? 0.62 : 0.38),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: dark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.10)
                : scheme.outlineVariant.withValues(alpha: 0.45),
            width: 0.8,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          foregroundColor: scheme.onPrimary,
          backgroundColor: scheme.primary,
          elevation: 0,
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
        fillColor:
            dark ? scheme.surfaceContainer : scheme.surfaceContainerLowest,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(
            color: dark
                ? Colors.white.withValues(alpha: 0.09)
                : scheme.outlineVariant.withValues(alpha: 0.42),
            width: 0.8,
          ),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.primary, width: 1.4),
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
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.onPrimary;
          return scheme.onSurfaceVariant;
        }),
        trackColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return scheme.primary;
          return scheme.surfaceContainerHighest;
        }),
        trackOutlineColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return Colors.transparent;
          return scheme.outlineVariant;
        }),
      ),
      dividerColor: scheme.outlineVariant,
    );
  }

  static double dockClearance(BuildContext context) {
    return MediaQuery.paddingOf(context).bottom + dockHeight + dockBottomGap + 20;
  }

  /// 二级页没有底栏，只留安全区。
  static double nestedClearance(BuildContext context) {
    return MediaQuery.paddingOf(context).bottom + 24;
  }
}

/// 当前外观配置，驱动全屏莫奈/黑白配色、明暗模式、字体风格、顶部自定义背景与玻璃性能。
class LiziAppearance extends ChangeNotifier {
  LiziAppearance({
    String themeId = 'mist',
    this.customSeed,
    this.themeMode = ThemeMode.system,
    String fontId = 'system',
    this.customFontPath = '',
    this.customFontName = '',
    this.coverMode = CoverMode.defaultArt,
    this.customCoverPath = '',
    double coverOpacity = 0.75,
    this.lowPerformance = false,
    this.hapticsEnabled = true,
  })  : _themeId = LiziTheme.normalizeId(themeId),
        _fontId = LiziFontRegistry.normalizeId(fontId),
        coverOpacity = coverOpacity.clamp(0.20, 1.0);

  String _themeId;
  int? customSeed;
  ThemeMode themeMode;
  String _fontId;
  String customFontPath;
  String customFontName;
  CoverMode coverMode;
  String customCoverPath;
  double coverOpacity;
  bool lowPerformance;
  bool hapticsEnabled;

  String get fontId => _fontId;

  String? get fontFamily => LiziFontRegistry.resolvedFamily(
        _fontId,
        customFontPath: customFontPath,
      );

  List<String>? get fontFamilyFallback =>
      fontFamily == null ? null : LiziFontRegistry.fallbackFor(_fontId);

  static ThemeMode parseThemeMode(String? raw) {
    return switch ((raw ?? '').trim()) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  static String themeModeName(ThemeMode mode) {
    return switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
  }

  String get themeId => _themeId;

  LiziPalette get palette => LiziTheme.of(_themeId, customSeed: customSeed);

  void apply(String id, {int? customSeed}) {
    final next = LiziTheme.normalizeId(id);
    final seedChanged = customSeed != null && customSeed != this.customSeed;
    if (next == _themeId && !seedChanged) return;
    _themeId = next;
    if (customSeed != null) {
      this.customSeed = customSeed;
    }
    notifyListeners();
  }

  void update({
    String? themeId,
    int? customSeed,
    bool clearCustomSeed = false,
    ThemeMode? themeMode,
    String? fontId,
    String? customFontPath,
    String? customFontName,
    bool bumpFont = false,
    CoverMode? coverMode,
    String? customCoverPath,
    double? coverOpacity,
    bool? lowPerformance,
    bool? hapticsEnabled,
  }) {
    var changed = bumpFont;
    if (themeId != null) {
      final norm = LiziTheme.normalizeId(themeId);
      if (norm != _themeId) {
        _themeId = norm;
        changed = true;
      }
    }
    if (clearCustomSeed && this.customSeed != null) {
      this.customSeed = null;
      changed = true;
    } else if (customSeed != null && customSeed != this.customSeed) {
      this.customSeed = customSeed;
      changed = true;
    }
    if (themeMode != null && themeMode != this.themeMode) {
      this.themeMode = themeMode;
      changed = true;
    }
    if (fontId != null) {
      final norm = LiziFontRegistry.normalizeId(fontId);
      if (norm != _fontId) {
        _fontId = norm;
        changed = true;
      }
    }
    if (customFontPath != null && customFontPath != this.customFontPath) {
      this.customFontPath = customFontPath;
      changed = true;
    }
    if (customFontName != null && customFontName != this.customFontName) {
      this.customFontName = customFontName;
      changed = true;
    }
    if (coverMode != null && coverMode != this.coverMode) {
      this.coverMode = coverMode;
      changed = true;
    }
    if (customCoverPath != null && customCoverPath != this.customCoverPath) {
      this.customCoverPath = customCoverPath;
      changed = true;
    }
    if (coverOpacity != null) {
      final clamped = coverOpacity.clamp(0.20, 1.0);
      if ((clamped - this.coverOpacity).abs() > 0.001) {
        this.coverOpacity = clamped;
        changed = true;
      }
    }
    if (lowPerformance != null && lowPerformance != this.lowPerformance) {
      this.lowPerformance = lowPerformance;
      changed = true;
    }
    if (hapticsEnabled != null && hapticsEnabled != this.hapticsEnabled) {
      this.hapticsEnabled = hapticsEnabled;
      changed = true;
    }
    if (changed) notifyListeners();
  }
}

/// 注入全局 [LiziAppearance]，让任意页面与玻璃/动效组件响应配置变化。
class LiziAppearanceScope extends InheritedNotifier<LiziAppearance> {
  const LiziAppearanceScope({
    super.key,
    required LiziAppearance appearance,
    required super.child,
  }) : super(notifier: appearance);

  static LiziAppearance? maybeOf(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<LiziAppearanceScope>()
        ?.notifier;
  }

  static bool lowPerfOf(BuildContext context) =>
      maybeOf(context)?.lowPerformance ?? false;

  static bool hapticsOf(BuildContext context) =>
      maybeOf(context)?.hapticsEnabled ?? true;
}

/// 奶白玻璃圆钮：左回、右操作，柔和悬浮感。
class PaperCircleButton extends StatelessWidget {
  const PaperCircleButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.tooltip,
    this.filled = false,
    this.foregroundColor,
    this.backgroundColor,
    this.size = 42,
    this.liveBlur = false,
  });

  final VoidCallback? onPressed;
  final Widget child;
  final String? tooltip;
  final bool filled;
  final Color? foregroundColor;
  final Color? backgroundColor;
  final double size;
  final bool liveBlur;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = onPressed != null;
    final rawFg = foregroundColor ?? (filled ? scheme.onPrimary : scheme.onSurface);
    final fg = enabled ? rawFg : rawFg.withValues(alpha: 0.4);
    final iconSize = size >= 48 ? 22.0 : 19.0;

    final inner = Material(
      type: MaterialType.transparency,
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

    final Widget surface;
    if (filled || backgroundColor != null) {
      final rawBg = backgroundColor ?? scheme.primary;
      surface = Material(
        color: enabled ? rawBg : rawBg.withValues(alpha: 0.45),
        shape: const CircleBorder(),
        elevation: 0,
        child: inner,
      );
    } else {
      surface = MilkGlassSurface(
        borderRadius: BorderRadius.circular(size / 2),
        blurSigma: 18,
        opacity: 0.78,
        subtleShadow: true,
        liveBlur: liveBlur,
        child: inner,
      );
    }

    if (tooltip == null) {
      return PressScale(enabled: enabled, child: surface);
    }
    return Tooltip(
      message: tooltip!,
      child: PressScale(enabled: enabled, child: surface),
    );
  }
}

/// 档案式页眉。子页用 [onBack] 时：左玻璃圆钮、中双行标题、可选右圆钮。
class LiziMasthead extends StatelessWidget {
  const LiziMasthead({
    super.key,
    required this.title,
    required this.code,
    this.actions = const [],
    this.onBack,
    this.trailing,
    this.hasBackdrop = false,
  });

  final String title;
  final String code;
  final List<Widget> actions;
  final VoidCallback? onBack;
  final Widget? trailing;
  final bool hasBackdrop;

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
              tooltip: '返回',
              child: Icon(Icons.chevron_left_rounded, color: scheme.onSurface),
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
                      fontSize: 9.5,
                      letterSpacing: 1.25,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            trailing ??
                (actions.isEmpty
                    ? const SizedBox(width: 42, height: 42)
                    : Row(mainAxisSize: MainAxisSize.min, children: actions)),
          ],
        ),
      );
    }
    final titleShadows = hasBackdrop
        ? <Shadow>[
            Shadow(
              color: scheme.surface.withValues(alpha: 0.78),
              blurRadius: 10,
            ),
          ]
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 12, 6),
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
                    shadows: titleShadows,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  code,
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 9.5,
                    height: 1.35,
                    letterSpacing: 1.15,
                    fontWeight: FontWeight.w600,
                    color: hasBackdrop
                        ? scheme.onSurface.withValues(alpha: 0.72)
                        : scheme.onSurfaceVariant,
                    shadows: titleShadows,
                  ),
                ),
              ],
            ),
          ),
          if (actions.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Row(mainAxisSize: MainAxisSize.min, children: actions),
            ),
        ],
      ),
    );
  }
}
