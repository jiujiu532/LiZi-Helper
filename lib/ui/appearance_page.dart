import 'dart:async';
import 'dart:io';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

import '../data/cover_palette.dart';
import '../data/font_manager.dart';
import '../data/store.dart';
import '../theme.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/paper_chrome.dart';
import 'widgets/paper_icons.dart';

/// 主题与外观页：100% 对齐全站 PaperGroupCard + PaperSwitch 统一设计语言。
class AppearancePage extends StatefulWidget {
  const AppearancePage({
    super.key,
    required this.store,
    this.appearance,
  });

  final Store store;
  final LiziAppearance? appearance;

  @override
  State<AppearancePage> createState() => _AppearancePageState();
}

class _AppearancePageState extends State<AppearancePage> {
  bool _picking = false;
  bool _pickingFont = false;
  String? _loadingFontId;
  String _checkedCoverPath = '';
  bool _checkedCoverExists = false;
  bool _highRefresh = true;
  double? _currentHz;
  double? _maxHz;
  double? _transitionScale;

  @override
  void initState() {
    super.initState();
    unawaited(_loadDisplayRate());
  }

  Future<void> _loadDisplayRate() async {
    try {
      final info = await widget.store.channel.getDisplayRate();
      if (!mounted || info.isEmpty) return;
      setState(() {
        _highRefresh = info['highRefreshEnabled'] != false;
        _currentHz = (info['current'] as num?)?.toDouble();
        _maxHz = (info['maximum'] as num?)?.toDouble();
        _transitionScale = (info['transitionScale'] as num?)?.toDouble();
      });
    } catch (_) {
      // 非 Android / 测试环境无刷新率通道时保持默认
    }
  }

  Future<void> _setHighRefresh(bool v) async {
    LiziHaptics.selection(context);
    setState(() => _highRefresh = v);
    try {
      final info = await widget.store.channel.setHighRefreshRate(v);
      if (!mounted || info.isEmpty) return;
      setState(() {
        _highRefresh = info['highRefreshEnabled'] != false;
        _currentHz = (info['current'] as num?)?.toDouble();
        _maxHz = (info['maximum'] as num?)?.toDouble();
        _transitionScale = (info['transitionScale'] as num?)?.toDouble();
      });
    } catch (_) {}
  }

  String get _refreshSubtitle {
    final maxR = _maxHz?.round();
    final curR = _currentHz?.round();
    final osDisabled = (_transitionScale != null && _transitionScale! <= 0.001) ||
        SemanticsBinding.instance.disableAnimations;
    final keepAliveTag = osDisabled ? ' · 已绕过系统 0x 缩放限制' : '';
    if (!_highRefresh) {
      return curR != null
          ? '已交还系统调度（当前 $curR Hz$keepAliveTag）'
          : '已交还系统自动调度$keepAliveTag';
    }
    if (maxR != null && maxR > 60) {
      return '优先向窗口与渲染层请求 $maxR Hz（当前 ${curR ?? maxR} Hz$keepAliveTag）';
    }
    return '优先请求本机最高刷新率（120Hz / 90Hz 丝滑动效$keepAliveTag）';
  }

  bool _coverExists(String path) {
    if (path.isEmpty) return false;
    if (path == _checkedCoverPath) return _checkedCoverExists;
    _checkedCoverPath = path;
    _checkedCoverExists = File(path).existsSync();
    return _checkedCoverExists;
  }

  LiziAppearance? get _appearance =>
      widget.appearance ?? LiziAppearanceScope.maybeOf(context);

  Future<void> _persistSafe(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {
      // 测试/沙盒无本地路径通道时仍保留内存态
    }
  }

  Future<void> _selectPreset(String id) async {
    LiziHaptics.selection(context);
    final norm = LiziTheme.normalizeId(id);
    final palette = LiziTheme.of(norm);
    final prefMode = palette.preferredMode;
    widget.store.themeId = norm;
    if (prefMode != null) {
      widget.store.themeMode = LiziAppearance.themeModeName(prefMode);
    }
    _appearance?.update(themeId: norm, themeMode: prefMode);
    if (mounted) setState(() {});
    await _persistSafe(
      () => widget.store.setAppearance(
        themeId: norm,
        themeMode: prefMode == null
            ? null
            : LiziAppearance.themeModeName(prefMode),
      ),
    );
  }

  Future<void> _pickAnimeImage({required bool alsoExtractMonet}) async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final res = await CoverPaletteHelper.pickAndExtract();
      if (res == null) return;
      final nextTheme = alsoExtractMonet ? 'custom' : widget.store.themeId;
      final nextSeed = alsoExtractMonet
          ? res.seedArgb
          : (widget.store.customSeed ?? res.seedArgb);
      widget.store.themeId = LiziTheme.normalizeId(nextTheme);
      widget.store.customSeed = nextSeed;
      widget.store.coverMode = CoverMode.customImage.name;
      widget.store.customCoverPath = res.path;
      _checkedCoverPath = res.path;
      _checkedCoverExists = true;
      _appearance?.update(
        themeId: nextTheme,
        customSeed: nextSeed,
        coverMode: CoverMode.customImage,
        customCoverPath: res.path,
      );
      await _persistSafe(
        () => widget.store.setAppearance(
          themeId: nextTheme,
          customSeed: nextSeed,
          coverMode: CoverMode.customImage.name,
          customCoverPath: res.path,
        ),
      );
      if (mounted) {
        LiziHaptics.light(context);
        showPaperToast(
          context,
          alsoExtractMonet ? '已设为首页背景并提取全屏莫奈色' : '已更换首页自定义背景',
        );
        setState(() {});
      }
    } catch (e) {
      if (mounted) showPaperToast(context, '读取图片失败：$e');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    LiziHaptics.selection(context);
    final name = LiziAppearance.themeModeName(mode);
    widget.store.themeMode = name;
    _appearance?.update(themeMode: mode);
    if (mounted) setState(() {});
    await _persistSafe(() => widget.store.setAppearance(themeMode: name));
  }

  Future<void> _selectFont(String id) async {
    final norm = LiziFontRegistry.normalizeId(id);
    if (_loadingFontId != null) return;
    LiziHaptics.selection(context);
    if (!LiziFontRegistry.isLoaded(
      norm,
      customFontPath: widget.store.customFontPath,
    )) {
      setState(() => _loadingFontId = norm);
      try {
        await LiziFontRegistry.ensureLoaded(
          fontId: norm,
          customFontPath: widget.store.customFontPath,
        );
      } catch (e) {
        if (mounted) {
          setState(() => _loadingFontId = null);
          showPaperToast(context, '加载字体失败：$e');
        }
        return;
      }
    }
    widget.store.fontId = norm;
    _appearance?.update(fontId: norm, bumpFont: true);
    if (mounted) {
      setState(() => _loadingFontId = null);
    }
    await _persistSafe(() => widget.store.setAppearance(fontId: norm));
  }

  Future<void> _pickCustomFont() async {
    if (_pickingFont || _loadingFontId != null) return;
    setState(() => _pickingFont = true);
    try {
      final res = await LiziFontRegistry.pickCustomFont();
      if (res == null) return;
      widget.store.fontId = 'custom';
      widget.store.customFontPath = res.path;
      widget.store.customFontName = res.name;
      _appearance?.update(
        fontId: 'custom',
        customFontPath: res.path,
        customFontName: res.name,
        bumpFont: true,
      );
      await _persistSafe(
        () => widget.store.setAppearance(
          fontId: 'custom',
          customFontPath: res.path,
          customFontName: res.name,
        ),
      );
      if (mounted) {
        LiziHaptics.light(context);
        showPaperToast(context, '已启用本地字体：${res.name}');
        setState(() {});
      }
    } on FormatException catch (e) {
      if (mounted) showPaperToast(context, e.message);
    } catch (e) {
      if (mounted) showPaperToast(context, '导入字体失败：$e');
    } finally {
      if (mounted) setState(() => _pickingFont = false);
    }
  }

  Future<void> _setCoverMode(CoverMode mode) async {
    if (mode == CoverMode.customImage &&
        (widget.store.customCoverPath.isEmpty ||
            !File(widget.store.customCoverPath).existsSync())) {
      await _pickAnimeImage(alsoExtractMonet: false);
      return;
    }
    LiziHaptics.selection(context);
    widget.store.coverMode = mode.name;
    _appearance?.update(coverMode: mode);
    if (mounted) setState(() {});
    await _persistSafe(() => widget.store.setAppearance(coverMode: mode.name));
  }

  void _previewCoverOpacity(double v) {
    final clamped = v.clamp(0.20, 1.0);
    widget.store.coverOpacity = clamped;
    _appearance?.update(coverOpacity: clamped);
    setState(() {});
  }

  Future<void> _commitCoverOpacity(double v) async {
    final clamped = v.clamp(0.20, 1.0);
    LiziHaptics.selection(context);
    widget.store.coverOpacity = clamped;
    _appearance?.update(coverOpacity: clamped);
    await _persistSafe(
      () => widget.store.setAppearance(coverOpacity: clamped),
    );
  }

  Future<void> _setLowPerf(bool v) async {
    LiziHaptics.selection(context);
    widget.store.lowPerformance = v;
    _appearance?.update(lowPerformance: v);
    if (mounted) setState(() {});
    await _persistSafe(() => widget.store.setAppearance(lowPerformance: v));
  }

  Future<void> _setHaptics(bool v) async {
    widget.store.hapticsEnabled = v;
    _appearance?.update(hapticsEnabled: v);
    if (v && mounted) LiziHaptics.selection(context);
    if (mounted) setState(() {});
    await _persistSafe(() => widget.store.setAppearance(hapticsEnabled: v));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final store = widget.store;
    final activeId = LiziTheme.normalizeId(store.themeId);
    final palette = LiziTheme.of(activeId, customSeed: store.customSeed);
    final themeMode = LiziAppearance.parseThemeMode(store.themeMode);
    final activeFontId = LiziFontRegistry.normalizeId(store.fontId);
    final coverMode = CoverMode.fromName(store.coverMode);
    final coverOpacity = store.coverOpacity.clamp(0.20, 1.0);
    final hex = scheme.primary
        .toARGB32()
        .toRadixString(16)
        .padLeft(8, '0')
        .substring(2)
        .toUpperCase();
    final hasCustomFile = _coverExists(store.customCoverPath);

    // 使用当前色板自身的和谐 5 阶色阶（黑白主题呈现极净五阶灰度）
    final harmonicBars = palette.monochrome
        ? <Color>[
            scheme.primary,
            palette.heat2,
            palette.heat1,
            palette.heatEmpty,
            scheme.surface,
          ]
        : <Color>[
            palette.seed,
            palette.heat2,
            palette.heat1,
            palette.swatches.last,
            scheme.surfaceContainerHighest,
          ];

    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LiziMasthead(
                title: '主题与外观',
                code: 'APPEARANCE / MONET',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: ScrollEdgeMist(
                  bottomHeight: 24,
                  child: ListView(
                    primary: false,
                    padding: EdgeInsets.fromLTRB(
                      16,
                      4,
                      16,
                      LiziTheme.nestedClearance(context),
                    ),
                    children: [
                      const PaperSection(
                        code: '01 / MONET PALETTE',
                        title: '莫奈配色',
                      ),
                      // 一体化配色面板：和谐色阶预览 + 6 套主色网格 + 图片取色操作（与全站 PaperGroupCard 100% 统一）
                      ArchiveStagger(
                        index: 0,
                        child: PaperGroupCard(
                          dividerIndent: 16,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 16, 16, 15),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        palette.label,
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w700,
                                          color: scheme.onSurface,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '#$hex',
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: scheme.primary,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        activeId == 'custom'
                                            ? '来自图片取色'
                                            : (palette.monochrome
                                                ? '零色偏极简'
                                                : '浅深自动配套'),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      for (var i = 0;
                                          i < harmonicBars.length;
                                          i++) ...[
                                        if (i > 0) const SizedBox(width: 6),
                                        Expanded(
                                          child: Container(
                                            height: 22,
                                            decoration: BoxDecoration(
                                              color: harmonicBars[i],
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              border: Border.all(
                                                color: scheme.outlineVariant
                                                    .withValues(alpha: 0.36),
                                                width: 0.6,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(16, 14, 16, 14),
                              child: GridView.count(
                                crossAxisCount: 3,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: 10,
                                crossAxisSpacing: 10,
                                childAspectRatio: 1.32,
                                children: [
                                  for (final p in LiziTheme.all)
                                    _PresetSwatchTile(
                                      palette: p,
                                      selected: activeId == p.id,
                                      onTap: () => _selectPreset(p.id),
                                    ),
                                ],
                              ),
                            ),
                            PaperGroupRow(
                              leading: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: _picking
                                    ? Padding(
                                        padding: const EdgeInsets.all(9),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.8,
                                          color: scheme.primary,
                                        ),
                                      )
                                    : Icon(
                                        Icons.photo_library_outlined,
                                        size: 18,
                                        color: scheme.primary,
                                      ),
                              ),
                              title: '二次元图片取色',
                              subtitle: '从手机相册选图，设为首页柔雾顶幕并提取全屏色系',
                              onTap: _picking
                                  ? null
                                  : () => _pickAnimeImage(
                                        alsoExtractMonet: true,
                                      ),
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '02 / APPEARANCE MODE',
                        title: '明暗外观',
                      ),
                      ArchiveStagger(
                        index: 1,
                        child: PaperGroupCard(
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 12, 12, 12),
                              child: _ThemeModeSegmentBar(
                                value: themeMode,
                                onChanged: _setThemeMode,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '03 / TYPOGRAPHY',
                        title: '字体风格',
                      ),
                      ArchiveStagger(
                        index: 2,
                        child: PaperGroupCard(
                          dividerIndent: 16,
                          children: [
                            _FontSpecimenHeader(
                              fontId: activeFontId,
                              customName: store.customFontName,
                              loading: _loadingFontId != null,
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(14, 12, 14, 12),
                              child: GridView.count(
                                crossAxisCount: 2,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                mainAxisSpacing: 8,
                                crossAxisSpacing: 8,
                                childAspectRatio: 2.38,
                                children: [
                                  for (final f in LiziFontRegistry.presets)
                                    _FontPresetTile(
                                      preset: f,
                                      selected: activeFontId == f.id,
                                      loading: _loadingFontId == f.id,
                                      onTap: () => _selectFont(f.id),
                                    ),
                                ],
                              ),
                            ),
                            PaperGroupRow(
                              leading: Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: activeFontId == 'custom'
                                      ? scheme.primary.withValues(alpha: 0.16)
                                      : scheme.primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: _pickingFont
                                    ? Padding(
                                        padding: const EdgeInsets.all(9),
                                        child: CircularProgressIndicator(
                                          strokeWidth: 1.8,
                                          color: scheme.primary,
                                        ),
                                      )
                                    : Icon(
                                        Icons.font_download_outlined,
                                        size: 18,
                                        color: scheme.primary,
                                      ),
                              ),
                              title: '导入本地字体',
                              subtitle: activeFontId == 'custom' &&
                                      store.customFontName.trim().isNotEmpty
                                  ? '当前已启用：${store.customFontName}（轻点更换）'
                                  : '选择手机内的 .ttf / .otf 字体文件，实时替换全站字体',
                              onTap: _pickingFont ? null : _pickCustomFont,
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '04 / TOP BACKDROP',
                        title: '首页顶部背景',
                      ),
                      ArchiveStagger(
                        index: 3,
                        child: PaperGroupCard(
                          dividerIndent: 16,
                          children: [
                            Padding(
                              padding:
                                  const EdgeInsets.fromLTRB(12, 12, 12, 12),
                              child: _BackdropSegmentBar(
                                value: coverMode == CoverMode.customImage
                                    ? CoverMode.customImage
                                    : CoverMode.defaultArt,
                                onChanged: _setCoverMode,
                              ),
                            ),
                            AnimatedSize(
                              duration: LiziMotion.enter,
                              curve: LiziMotion.settle,
                              alignment: Alignment.topCenter,
                              child: (hasCustomFile &&
                                      coverMode == CoverMode.customImage)
                                  ? Padding(
                                      key: ValueKey(store.customCoverPath),
                                      padding: const EdgeInsets.fromLTRB(
                                        14,
                                        0,
                                        14,
                                        14,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _BackdropLivePreview(
                                            path: store.customCoverPath,
                                            opacity: coverOpacity,
                                            picking: _picking,
                                            onPick: () => _pickAnimeImage(
                                              alsoExtractMonet: false,
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          _CoverOpacitySliderRow(
                                            opacity: coverOpacity,
                                            onChanged: _previewCoverOpacity,
                                            onChangeEnd: _commitCoverOpacity,
                                          ),
                                        ],
                                      ),
                                    )
                                  : const SizedBox.shrink(
                                      key: ValueKey('no-custom-preview'),
                                    ),
                            ),
                          ],
                        ),
                      ),
                      const PaperSection(
                        code: '05 / MOTION & GLASS',
                        title: '玻璃与微动效',
                      ),
                      ArchiveStagger(
                        index: 4,
                        child: PaperGroupCard(
                          dividerIndent: 16,
                          children: [
                            _AppearanceSwitchRow(
                              icon: Icons.speed_rounded,
                              title: '高刷新率动效',
                              subtitle: _refreshSubtitle,
                              value: _highRefresh,
                              onChanged: _setHighRefresh,
                            ),
                            _AppearanceSwitchRow(
                              icon: Icons.bolt_outlined,
                              title: '低性能模式',
                              subtitle: '关闭实时毛玻璃模糊与切页动效，老设备更省电',
                              value: store.lowPerformance,
                              onChanged: _setLowPerf,
                            ),
                            _AppearanceSwitchRow(
                              icon: Icons.vibration_rounded,
                              title: '细腻触觉反馈',
                              subtitle: '底栏拖滑切页、滑轨与滚轮刻度时的轻震动提示',
                              value: store.hapticsEnabled,
                              onChanged: _setHaptics,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemeModeSegmentBar extends StatelessWidget {
  const _ThemeModeSegmentBar({
    required this.value,
    required this.onChanged,
  });

  final ThemeMode value;
  final ValueChanged<ThemeMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = const [
      (
        mode: ThemeMode.system,
        label: '跟随系统',
        icon: Icons.brightness_auto_rounded,
      ),
      (
        mode: ThemeMode.light,
        label: '浅色',
        icon: Icons.light_mode_outlined,
      ),
      (
        mode: ThemeMode.dark,
        label: '深色',
        icon: Icons.dark_mode_outlined,
      ),
    ];
    final activeIdx = options
        .indexWhere((o) => o.mode == value)
        .clamp(0, options.length - 1);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotW = (constraints.maxWidth - 4.0 * (options.length - 1)) /
              options.length;
          return SizedBox(
            height: 38,
            child: Stack(
              children: [
                PreservedTweenBuilder(
                  end: activeIdx.toDouble(),
                  duration: LiziMotion.enter,
                  curve: LiziMotion.springOut,
                  builder: (context, pos, child) {
                    final maxLeft = (constraints.maxWidth - slotW)
                        .clamp(0.0, double.infinity);
                    final left = (pos * (slotW + 4.0)).clamp(0.0, maxLeft);
                    return Positioned(
                      left: left,
                      top: 0,
                      bottom: 0,
                      width: slotW,
                      child: child!,
                    );
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: PressScale(
                          scaleTo: 0.96,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onChanged(options[i].mode),
                            child: Center(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    options[i].icon,
                                    size: 15,
                                    color: value == options[i].mode
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    options[i].label,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: value == options[i].mode
                                          ? scheme.onPrimary
                                          : scheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BackdropSegmentBar extends StatelessWidget {
  const _BackdropSegmentBar({
    required this.value,
    required this.onChanged,
  });

  final CoverMode value;
  final ValueChanged<CoverMode> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final options = const [
      (
        mode: CoverMode.defaultArt,
        label: '纯色纸面',
        icon: Icons.layers_outlined,
      ),
      (
        mode: CoverMode.customImage,
        label: '相册背景',
        icon: Icons.wallpaper_outlined,
      ),
    ];
    final activeIdx = options
        .indexWhere((o) => o.mode == value)
        .clamp(0, options.length - 1);
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final slotW = (constraints.maxWidth - 4.0 * (options.length - 1)) /
              options.length;
          return SizedBox(
            height: 38,
            child: Stack(
              children: [
                PreservedTweenBuilder(
                  end: activeIdx.toDouble(),
                  duration: LiziMotion.enter,
                  curve: LiziMotion.springOut,
                  builder: (context, pos, child) {
                    final maxLeft = (constraints.maxWidth - slotW)
                        .clamp(0.0, double.infinity);
                    final left = (pos * (slotW + 4.0)).clamp(0.0, maxLeft);
                    return Positioned(
                      left: left,
                      top: 0,
                      bottom: 0,
                      width: slotW,
                      child: child!,
                    );
                  },
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
                Row(
                  children: [
                    for (var i = 0; i < options.length; i++) ...[
                      if (i > 0) const SizedBox(width: 4),
                      Expanded(
                        child: PressScale(
                          scaleTo: 0.97,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              LiziHaptics.selection(context);
                              onChanged(options[i].mode);
                            },
                            child: Center(
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    options[i].icon,
                                    size: 15,
                                    color: value == options[i].mode
                                        ? scheme.onPrimary
                                        : scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    options[i].label,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: value == options[i].mode
                                          ? scheme.onPrimary
                                          : scheme.onSurface,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _BackdropLivePreview extends StatelessWidget {
  const _BackdropLivePreview({
    required this.path,
    required this.opacity,
    required this.picking,
    required this.onPick,
  });

  final String path;
  final double opacity;
  final bool picking;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final surface = scheme.surface;
    final imgOpacity = opacity.clamp(0.20, 1.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: 16 / 7.5,
            child: ColoredBox(
              color: surface,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Opacity(
                    opacity: imgOpacity,
                    child: Image.file(
                      File(path),
                      fit: BoxFit.cover,
                      alignment: Alignment.topCenter,
                      cacheWidth: 480,
                      filterQuality: FilterQuality.medium,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox(),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          surface.withValues(alpha: 0.0),
                          surface.withValues(alpha: 0.0),
                          surface.withValues(alpha: 0.62),
                          surface,
                        ],
                        stops: const [0.0, 0.58, 0.84, 1.0],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: surface.withValues(alpha: dark ? 0.68 : 0.78),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '顶部渐隐 · ${(imgOpacity * 100).round()}%',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ),
          ),
          Positioned(
            right: 10,
            bottom: 10,
            child: PressScale(
              scaleTo: 0.94,
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  shape: const StadiumBorder(),
                ),
                onPressed: picking ? null : onPick,
                child: const Text(
                  '更换图片',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoverOpacitySliderRow extends StatelessWidget {
  const _CoverOpacitySliderRow({
    required this.opacity,
    required this.onChanged,
    required this.onChangeEnd,
  });

  final double opacity;
  final ValueChanged<double> onChanged;
  final ValueChanged<double> onChangeEnd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final pct = (opacity.clamp(0.20, 1.0) * 100).round();
    final desc = pct >= 90
        ? '通透原图'
        : (pct >= 65 ? '清晰自然' : '轻柔淡影');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              '背景不透明度',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              desc,
              style: TextStyle(
                fontSize: 11.5,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const Spacer(),
            Text(
              '$pct%',
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: scheme.primary,
            inactiveTrackColor: scheme.surfaceContainerHighest,
            thumbColor: scheme.primary,
            overlayColor: scheme.primary.withValues(alpha: 0.12),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
            tickMarkShape: SliderTickMarkShape.noTickMark,
          ),
          child: Slider(
            value: opacity.clamp(0.20, 1.0),
            min: 0.20,
            max: 1.0,
            divisions: 16,
            onChanged: onChanged,
            onChangeEnd: onChangeEnd,
          ),
        ),
      ],
    );
  }
}

class _AppearanceSwitchRow extends StatelessWidget {
  const _AppearanceSwitchRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 13, 14, 13),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: value
                    ? scheme.primary.withValues(alpha: 0.14)
                    : scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: value ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            PaperSwitch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _PresetSwatchTile extends StatelessWidget {
  const _PresetSwatchTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final LiziPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final badgeBg =
        palette.id == 'pure_black' ? const Color(0xFF0A0B0E) : palette.seed;
    const badgeFg = Colors.white;
    return PressScale(
      scaleTo: 0.94,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Expanded(
              child: PreservedTweenBuilder(
                end: selected ? 1.0 : 0.0,
                duration: LiziMotion.enter,
                curve: LiziMotion.springOut,
                builder: (context, selT, child) {
                  return Transform.scale(
                    scale: 1.0 + 0.035 * selT.clamp(0.0, 1.15),
                    child: child,
                  );
                },
                child: Container(
                  padding: const EdgeInsets.all(3.5),
                  decoration: BoxDecoration(
                    color: dark
                        ? scheme.surfaceContainerHigh
                        : scheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: selected
                          ? scheme.primary
                          : (dark
                              ? Colors.white.withValues(alpha: 0.14)
                              : scheme.outlineVariant.withValues(alpha: 0.65)),
                      width: selected ? 1.8 : 0.85,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(6.5),
                    child: SizedBox.expand(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final c in palette.swatches)
                                Expanded(child: ColoredBox(color: c)),
                            ],
                          ),
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: PreservedTweenBuilder(
                              end: selected ? 1.0 : 0.0,
                              duration: LiziMotion.enter,
                              curve: LiziMotion.springOut,
                              builder: (context, t, child) {
                                final s = t.clamp(0.0, 1.15);
                                if (s <= 0.01) return const SizedBox.shrink();
                                return Transform.scale(scale: s, child: child);
                              },
                              child: Container(
                                width: 16,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: badgeFg,
                                    width: 1.3,
                                  ),
                                ),
                                child: Icon(
                                  Icons.check_rounded,
                                  size: 10,
                                  color: badgeFg,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 5),
            Text(
              palette.label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FontSpecimenHeader extends StatelessWidget {
  const _FontSpecimenHeader({
    required this.fontId,
    required this.customName,
    required this.loading,
  });

  final String fontId;
  final String customName;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final label = LiziFontRegistry.labelOf(fontId, customName: customName);
    final subtitle = fontId == 'custom'
        ? '来自手机本地导入字体'
        : LiziFontRegistry.presetOf(fontId).description;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 15, 16, 13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              if (loading)
                SizedBox(
                  width: 13,
                  height: 13,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: scheme.primary,
                  ),
                ),
              const Spacer(),
              Text(
                fontId == 'system' ? '零额外内存' : '全站实时生效',
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 11),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(13, 11, 13, 11),
            decoration: BoxDecoration(
              color: dark
                  ? scheme.surfaceContainer
                  : scheme.surfaceContainerHigh.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: dark
                    ? Colors.white.withValues(alpha: 0.08)
                    : scheme.outlineVariant.withValues(alpha: 0.45),
                width: 0.7,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '栗子助手 · 今日已满 9/9',
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '空里流霜不觉飞，汀上白沙看不见。',
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    color: scheme.onSurface.withValues(alpha: 0.88),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '09:05 · 11 线程 · AaBb 0123456789',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.primary,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FontPresetTile extends StatelessWidget {
  const _FontPresetTile({
    required this.preset,
    required this.selected,
    required this.loading,
    required this.onTap,
  });

  final LiziFontPreset preset;
  final bool selected;
  final bool loading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final previewFamily = LiziFontRegistry.isLoaded(preset.id)
        ? preset.family
        : null;

    return PressScale(
      scaleTo: 0.95,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: dark ? 0.20 : 0.10)
                : (dark
                    ? scheme.surfaceContainer
                    : scheme.surfaceContainerLow),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : (dark
                      ? Colors.white.withValues(alpha: 0.10)
                      : scheme.outlineVariant.withValues(alpha: 0.55)),
              width: selected ? 1.5 : 0.8,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: previewFamily,
                        fontFamilyFallback:
                            previewFamily == null ? null : preset.fallback,
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected ? scheme.primary : scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      preset.tagline,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (loading)
                SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.8,
                    color: scheme.primary,
                  ),
                )
              else if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: scheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
