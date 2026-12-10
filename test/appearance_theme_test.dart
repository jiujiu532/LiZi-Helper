import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lizi_helper/data/font_manager.dart';
import 'package:lizi_helper/data/store.dart';
import 'package:lizi_helper/theme.dart';
import 'package:lizi_helper/ui/appearance_page.dart';
import 'package:lizi_helper/ui/widgets/paper_dock.dart';
import 'package:lizi_helper/ui/widgets/paper_icons.dart';

void main() {
  test('莫奈全屏配色：不同主色在浅色与深色下都温和染色背景，不再锁死单底色', () {
    final mistLight = LiziTheme.light('mist');
    final irisLight = LiziTheme.light('iris');
    final rougeLight = LiziTheme.light('rouge');

    expect(mistLight.colorScheme.surface, isNot(irisLight.colorScheme.surface));
    expect(irisLight.colorScheme.surface, isNot(rougeLight.colorScheme.surface));

    final mistDark = LiziTheme.dark('mist');
    final irisDark = LiziTheme.dark('iris');
    expect(mistDark.colorScheme.surface, isNot(irisDark.colorScheme.surface));

    // 深色卡片必须与画布背景有明确明度分离，避免镂空/透色感
    final bgLum = mistDark.colorScheme.surface.computeLuminance();
    final cardLum = mistDark.colorScheme.surfaceContainerLow.computeLuminance();
    expect(cardLum, greaterThan(bgLum + 0.004));
    expect(
      mistDark.colorScheme.surfaceContainerLowest.computeLuminance(),
      greaterThanOrEqualTo(bgLum),
    );
  });

  test('明暗外观模式支持跟随系统/浅色/深色序列化与规范化', () {
    expect(LiziAppearance.parseThemeMode('system'), ThemeMode.system);
    expect(LiziAppearance.parseThemeMode('light'), ThemeMode.light);
    expect(LiziAppearance.parseThemeMode('dark'), ThemeMode.dark);
    expect(LiziAppearance.parseThemeMode('unknown'), ThemeMode.system);
    expect(Store.normalizeThemeMode('dark'), 'dark');
    expect(Store.normalizeThemeMode('invalid'), 'system');
  });

  test('12 套预设主题完整可用，纯白为真雪白 #FFFFFF、纯黑为真 OLED #000000 且零偏色', () {
    expect(LiziTheme.all.length, 12);
    expect(
      LiziTheme.all.map((p) => p.id),
      containsAll(<String>[
        'mist',
        'sea',
        'iris',
        'rouge',
        'wheat',
        'graphite',
        'sakura',
        'sky',
        'jade',
        'amber_tea',
        'pure_white',
        'pure_black',
      ]),
    );

    final whiteLight = LiziTheme.light('pure_white');
    expect(whiteLight.colorScheme.surface, const Color(0xFFFFFFFF));
    expect(whiteLight.colorScheme.primary, const Color(0xFF181A1F));
    expect(whiteLight.colorScheme.onPrimary, const Color(0xFFFFFFFF));

    final blackDark = LiziTheme.dark('pure_black');
    expect(blackDark.colorScheme.surface, const Color(0xFF000000));
    expect(blackDark.colorScheme.primary, const Color(0xFFF3F5F8));
    expect(blackDark.colorScheme.onPrimary, const Color(0xFF08090B));
    expect(
      blackDark.colorScheme.surfaceContainerLow.computeLuminance(),
      greaterThan(blackDark.colorScheme.surface.computeLuminance()),
    );

    // 顶部背景透明度边界规范化
    expect(Store.clampCoverOpacity(0.05), 0.20);
    expect(Store.clampCoverOpacity(1.5), 1.0);
    expect(Store.clampCoverOpacity(null), 0.75);

    // 字体注册表：6 套内置预设 + 魔数校验 + 主题字族透传
    expect(LiziFontRegistry.presets.length, 6);
    expect(LiziFontRegistry.normalizeId('wenkai'), 'wenkai');
    expect(LiziFontRegistry.normalizeId('unknown_font'), 'system');
    expect(Store.normalizeFontId('round'), 'round');
    expect(Store.normalizeFontId('bad'), 'system');
    expect(
      LiziFontRegistry.hasValidFontHeader(
        Uint8List.fromList([0x00, 0x01, 0x00, 0x00, 0, 0, 0, 0, 0, 0, 0, 0]),
      ),
      isTrue,
    );
    expect(
      LiziFontRegistry.hasValidFontHeader(
        Uint8List.fromList([0x4F, 0x54, 0x54, 0x4F, 0, 0, 0, 0, 0, 0, 0, 0]),
      ),
      isTrue,
    );
    expect(
      LiziFontRegistry.hasValidFontHeader(
        Uint8List.fromList([0x50, 0x4B, 0x03, 0x04, 0, 0, 0, 0, 0, 0, 0, 0]),
      ),
      isFalse,
    );
    final serifTheme = LiziTheme.light('mist', null, 'serif', const ['serif']);
    expect(serifTheme.textTheme.bodyMedium?.fontFamily, 'serif');
  });

  test('旧版 themeId 平滑迁移到新版莫奈色卡', () {
    expect(LiziTheme.normalizeId('paper'), 'mist');
    expect(LiziTheme.normalizeId('forest'), 'mist');
    expect(LiziTheme.normalizeId('amber'), 'wheat');
    expect(LiziTheme.normalizeId('rose'), 'rouge');
    expect(LiziTheme.normalizeId('zinc'), 'graphite');
    expect(Store.normalizeThemeId('paper'), 'mist');
  });

  test('图片取色自定义种子可正确派生色板与主题', () {
    const customArgb = 0xFF7B61FF;
    final palette = LiziTheme.of('custom', customSeed: customArgb);
    expect(palette.id, 'custom');
    expect(palette.swatches.length, 3);

    final theme = LiziTheme.light('custom', customArgb);
    expect(theme.colorScheme.primary, palette.seed);
  });

  testWidgets('主题与外观页可切换莫奈预设、扉页模式与低性能开关', (tester) async {
    final store = Store();
    final appearance = LiziAppearance();

    await tester.pumpWidget(
      ListenableBuilder(
        listenable: appearance,
        builder: (context, _) {
          return MaterialApp(
            theme: LiziTheme.light(appearance.themeId, appearance.customSeed),
            builder: (ctx, child) => LiziAppearanceScope(
              appearance: appearance,
              child: child ?? const SizedBox.shrink(),
            ),
            home: AppearancePage(store: store, appearance: appearance),
          );
        },
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('莫奈配色'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('鸢尾'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('鸢尾'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('鸢尾'));
    await tester.pumpAndSettle();
    expect(appearance.themeId, 'iris');

    // 切换纯黑主题应自动联动深色外观，切换纯白主题应自动联动浅色外观
    await tester.scrollUntilVisible(
      find.text('纯黑'),
      120,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('纯黑'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('纯黑'));
    await tester.pumpAndSettle();
    expect(appearance.themeId, 'pure_black');
    expect(appearance.themeMode, ThemeMode.dark);

    await tester.ensureVisible(find.text('纯白'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('纯白'));
    await tester.pumpAndSettle();
    expect(appearance.themeId, 'pure_white');
    expect(appearance.themeMode, ThemeMode.light);

    await tester.scrollUntilVisible(
      find.text('二次元图片取色'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('二次元图片取色'), findsOneWidget);

    // 字体风格选择：切到系统衬线与霞鹜漫黑并实时生效
    await tester.scrollUntilVisible(
      find.text('系统衬线'),
      160,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('系统衬线'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('系统衬线'));
    await tester.pumpAndSettle();
    expect(appearance.fontId, 'serif');
    expect(appearance.fontFamily, 'serif');

    // 验证内嵌开源中文字体可正常按需加载进 FontLoader
    await tester.runAsync(() async {
      final fam = await LiziFontRegistry.ensureLoaded(fontId: 'marker');
      expect(fam, 'LiziMarker');
      expect(LiziFontRegistry.isLoaded('marker'), isTrue);
    });

    await tester.scrollUntilVisible(
      find.text('低性能模式'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('低性能模式'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('低性能模式'));
    await tester.pumpAndSettle();
    expect(appearance.lowPerformance, isTrue);
  });

  testWidgets('奶白玻璃底栏支持点击与水平拖滑切换标签', (tester) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light('sea'),
        home: StatefulBuilder(
          builder: (context, setState) {
            return Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: PaperDock(
                  selectedIndex: selected,
                  onSelected: (i) => setState(() => selected = i),
                  items: const [
                    PaperDockItem(glyph: PaperGlyph.home, label: '首页'),
                    PaperDockItem(glyph: PaperGlyph.account, label: '账号'),
                    PaperDockItem(glyph: PaperGlyph.history, label: '历史'),
                    PaperDockItem(glyph: PaperGlyph.settings, label: '设置'),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('历史'));
    await tester.pumpAndSettle();
    expect(selected, 2);

    // 从「历史」向左拖到「首页」
    final start = tester.getCenter(find.text('历史'));
    final end = tester.getCenter(find.text('首页'));
    await tester.dragFrom(start, end - start);
    await tester.pumpAndSettle();
    expect(selected, 0);
  });
}
