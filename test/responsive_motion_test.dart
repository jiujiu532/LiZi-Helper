import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lizi_helper/main.dart';
import 'package:lizi_helper/theme.dart';
import 'package:lizi_helper/ui/home_page.dart';
import 'package:lizi_helper/ui/widgets/confetti.dart';
import 'package:lizi_helper/ui/widgets/heatmap.dart';
import 'package:lizi_helper/ui/widgets/lizi_motion.dart';
import 'package:lizi_helper/ui/widgets/page_wipe.dart';
import 'package:lizi_helper/ui/widgets/paper_chrome.dart';

HomeSnapshot _sampleReadySnapshot() {
  final today = DateTime.now();
  return HomeSnapshot(
    phase: HomePhase.ready,
    accountCount: 3,
    todayDone: 9,
    todayLimit: 9,
    lifetimeClaimed: 18,
    okSessionCount: 6,
    successRate: 1.0,
    streakDays: 3,
    scheduleEnabled: true,
    scheduleSummary: '已开启 · 每天 00:05',
    claimLanes: 5,
    heatmapDays: [
      (day: DateTime(today.year, today.month, today.day), count: 3),
    ],
    accountFolios: const [
      HomeAccountFolio(
        id: '1',
        title: 'a1',
        subtitle: 'a1@example.com',
        isCurrent: true,
        done: 3,
        limit: 3,
        claimedTotal: 6,
        successRate: 1.0,
      ),
      HomeAccountFolio(
        id: '2',
        title: 'a2',
        subtitle: 'a2@example.com',
        isCurrent: false,
        done: 3,
        limit: 3,
        claimedTotal: 6,
        successRate: 1.0,
      ),
      HomeAccountFolio(
        id: '3',
        title: 'a3',
        subtitle: 'a3@example.com',
        isCurrent: false,
        done: 3,
        limit: 3,
        claimedTotal: 6,
        successRate: 1.0,
      ),
    ],
  );
}

void main() {
  const viewports = <(String, Size, double)>[
    ('1220x2712@3x (407x904)', Size(1220, 2712), 3.0),
    ('1220x2712@2.75x (444x986)', Size(1220, 2712), 2.75),
    ('1220x2712@2.625x (465x1033)', Size(1220, 2712), 2.625),
    ('900x1600@2x (450x800)', Size(900, 1600), 2.0),
    ('720x1280@2x (360x640)', Size(720, 1280), 2.0),
    ('Tablet/Fold 1536x2048@2x (768x1024)', Size(1536, 2048), 2.0),
    ('Landscape 1800x840@2x (900x420)', Size(1800, 840), 2.0),
  ];

  for (final (label, physSize, dpr) in viewports) {
    testWidgets('首页多分辨率适配零溢出且间距紧凑：$label', (tester) async {
      tester.view.physicalSize = physSize;
      tester.view.devicePixelRatio = dpr;
      addTearDown(tester.view.reset);

      final appearance = LiziAppearance();
      await tester.pumpWidget(
        LiziAppearanceScope(
          appearance: appearance,
          child: MaterialApp(
            theme: LiziTheme.light(),
            darkTheme: LiziTheme.dark(),
            home: HomePage(
              snapshot: _sampleReadySnapshot(),
              onClaimAll: () {},
              onAccountTap: () {},
              onOpenSchedule: () {},
              onOpenLanes: () {},
              onOpenAppearance: () {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('栗子助手'), findsOneWidget);
      expect(find.text('今日已领满'), findsOneWidget);
      expect(find.text('自动定时'), findsOneWidget);
      expect(find.text('并发泳道'), findsOneWidget);
      expect(find.text('近 7 日节律'), findsOneWidget);

      final logicalW = physSize.width / dpr;
      final logicalH = physSize.height / dpr;

      // 校验 Bento 卡片与底部统计卡始终紧耦合（间距固定 12dp，绝不被大屏拉成 45dp 稀疏断层）
      final bentoCard = find.ancestor(
        of: find.text('自动定时'),
        matching: find.byType(Card),
      );
      final statsCard = find.ancestor(
        of: find.text('近 7 日节律'),
        matching: find.byType(Card),
      );
      final seamGap =
          tester.getRect(statsCard).top - tester.getRect(bentoCard).bottom;
      expect(
        seamGap,
        inInclusiveRange(8.0, 18.0),
        reason: '$label 下 Bento 与节律卡间距应紧耦合在 12dp 左右',
      );

      if (logicalW >= 680) {
        // 大屏/平板/折叠屏下自动切换为左右双栏
        final dialLeft = tester.getRect(find.text('今日已领满')).left;
        final bentoLeft = tester.getRect(bentoCard).left;
        expect(bentoLeft, greaterThan(dialLeft + 120));
      } else if (logicalH >= 780) {
        // 手机标准屏与 2712x1220 全面屏一屏内均能完整看到 4 大模块
        final rhythmRect = tester.getRect(find.text('近 7 日节律'));
        expect(
          rhythmRect.bottom,
          lessThan(logicalH - 72),
          reason: '$label 下节律卡应自然落在底栏上方一屏内',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('PaperToast 带透明 Material 且文本无黄色双下划线', (tester) async {
    final appearance = LiziAppearance();
    late BuildContext captured;
    await tester.pumpWidget(
      LiziAppearanceScope(
        appearance: appearance,
        child: MaterialApp(
          theme: LiziTheme.dark(),
          builder: (context, child) => PaperToastLayer(
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            body: Builder(
              builder: (ctx) {
                captured = ctx;
                return const SizedBox.shrink();
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    showPaperToast(captured, '这些号今天都领过了');
    await tester.pump(const Duration(milliseconds: 250));

    final toastFinder = find.text('这些号今天都领过了');
    expect(toastFinder, findsOneWidget);

    final textWidget = tester.widget<Text>(toastFinder);
    expect(textWidget.style?.decoration, TextDecoration.none);
    expect(
      find.ancestor(of: toastFinder, matching: find.byType(Material)),
      findsWidgets,
    );

    // 等待自动收起，确保无残余 timer
    await tester.pump(const Duration(milliseconds: 2000));
    await tester.pumpAndSettle();
  });

  testWidgets('AppShell 斜向擦除切页动画与 ArchivePlaneTransition 零异常', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.text('设置').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byType(ArchivePlaneTransition), findsWidgets);
    await tester.pump(const Duration(milliseconds: 420));
    // 动画落定后释放斜向擦除层，零常驻图层开销
    expect(find.byType(ArchivePlaneTransition), findsNothing);

    await tester.tap(find.text('首页').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 160));
    expect(find.byType(ArchivePlaneTransition), findsWidgets);
    await tester.pump(const Duration(milliseconds: 420));
    expect(find.byType(ArchivePlaneTransition), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      '系统 transition_animation_scale=0 (disableAnimations=true) 下斜擦、礼花与表盘仍完整播放',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
    );
    expect(SemanticsBinding.instance.disableAnimations, isTrue);

    // 1. AppShell 底栏斜向擦除不坍缩为 1 帧
    await tester.pumpWidget(const MyApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    await tester.tap(find.text('设置').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(
      find.byType(ArchivePlaneTransition),
      findsWidgets,
      reason: '系统 disableAnimations=true 时底栏斜擦应由 AnimationBehavior.preserve 保活',
    );
    await tester.pump(const Duration(milliseconds: 350));
    expect(find.byType(ArchivePlaneTransition), findsNothing);

    // 2. PaperPageRoute 路由斜擦 + 礼花 + PreservedTweenBuilder 均保持完整时长
    final appearance = LiziAppearance();
    double observedDial = 0.0;
    late BuildContext routeCtx;

    await tester.pumpWidget(
      LiziAppearanceScope(
        appearance: appearance,
        child: PaletteScope(
          palette: appearance.palette,
          child: MaterialApp(
            theme: LiziTheme.dark(),
            home: Builder(
              builder: (ctx) {
                routeCtx = ctx;
                return Scaffold(
                  body: Column(
                    children: [
                      PreservedTweenBuilder(
                        begin: 0.0,
                        end: 1.0,
                        duration: const Duration(milliseconds: 860),
                        curve: LiziMotion.settle,
                        builder: (_, v, _) {
                          observedDial = v;
                          return const SizedBox(height: 12);
                        },
                      ),
                      Expanded(
                        child: HomePage(
                          snapshot: _sampleReadySnapshot(),
                          onClaimAll: () {},
                          onAccountTap: () {},
                          onOpenSchedule: () {},
                          onOpenLanes: () {},
                          onOpenAppearance: () {},
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );

    // 250ms 时表盘补间仍在平滑推进，未被压缩成 43ms 瞬跳 1.0
    await tester.pump(const Duration(milliseconds: 250));
    expect(observedDial, inExclusiveRange(0.10, 0.96));

    // 点击「今日已领满」按钮触发礼花；450ms 时仍应存活绘制（未坍缩到 41ms 秒没）
    await tester.tap(find.text('今日已领满'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 450));
    expect(
      find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_ConfettiLayer',
      ),
      findsOneWidget,
      reason: '系统 disableAnimations=true 时礼花应在 450ms 仍在空中绽放',
    );
    await tester.pump(const Duration(milliseconds: 650));
    expect(
      find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_ConfettiLayer',
      ),
      findsNothing,
      reason: '礼花播完后应自动卸载 Overlay 零残留',
    );

    // PaperPageRoute 二级页斜向擦除在 180ms 仍处于过渡中（未坍缩成 21ms）
    final route = PaperPageRoute<void>(
      builder: (_) => const Scaffold(body: Center(child: Text('二级页测试'))),
    );
    Navigator.of(routeCtx).push(route);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    expect(find.text('二级页测试'), findsOneWidget);
    expect(route.animation!.value, inExclusiveRange(0.15, 0.90));
    await tester.pump(const Duration(milliseconds: 350));
    expect(route.animation!.value, closeTo(1.0, 0.001));

    // 3. 应用内开启「低性能模式」后，应立刻尊重用户意愿跳过礼花与斜擦
    appearance.update(lowPerformance: true);
    await tester.pump();
    burstConfetti(routeCtx, const Offset(100, 100));
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_ConfettiLayer',
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });
}
