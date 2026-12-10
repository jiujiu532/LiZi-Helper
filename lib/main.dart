import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'theme.dart';
import 'ui/widgets/heatmap.dart';
import 'ui/widgets/lizi_motion.dart';
import 'ui/widgets/paper_chrome.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 收紧全局图片解码缓存上限（默认 100 MiB / 1000 张 -> 24 MiB / 40 张），控制常驻纹理内存
  final cache = PaintingBinding.instance.imageCache;
  cache.maximumSize = 40;
  cache.maximumSizeBytes = 24 << 20;
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> with WidgetsBindingObserver {
  final LiziAppearance _appearance = LiziAppearance();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _appearance.dispose();
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() {
    final cache = PaintingBinding.instance.imageCache;
    cache.clear();
    cache.clearLiveImages();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      // 退到后台时释放非活跃图片与常驻解码缓存，降低后台驻留 PSS
      final cache = PaintingBinding.instance.imageCache;
      cache.clear();
      cache.clearLiveImages();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appearance,
      builder: (context, _) {
        return MaterialApp(
          title: '栗子助手',
          debugShowCheckedModeBanner: false,
          theme: LiziTheme.light(
            _appearance.themeId,
            _appearance.customSeed,
            _appearance.fontFamily,
            _appearance.fontFamilyFallback,
          ),
          darkTheme: LiziTheme.dark(
            _appearance.themeId,
            _appearance.customSeed,
            _appearance.fontFamily,
            _appearance.fontFamilyFallback,
          ),
          themeMode: _appearance.themeMode,
          themeAnimationDuration: const Duration(milliseconds: 360),
          themeAnimationCurve: LiziMotion.settle,
          builder: (context, child) {
            final dark = Theme.of(context).brightness == Brightness.dark;
            final overlay = SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness:
                  dark ? Brightness.light : Brightness.dark,
              statusBarBrightness: dark ? Brightness.dark : Brightness.light,
              systemNavigationBarColor: Colors.transparent,
              systemNavigationBarIconBrightness:
                  dark ? Brightness.light : Brightness.dark,
              systemNavigationBarContrastEnforced: false,
            );
            final media = MediaQuery.of(context);
            return MediaQuery(
              // 由应用内「低性能模式」统一决定动效开关，避免 Android 开发者选项
              // transition_animation_scale=0 时将全站动效一刀切静音。
              data: media.copyWith(
                disableAnimations: _appearance.lowPerformance,
              ),
              child: AnnotatedRegion<SystemUiOverlayStyle>(
                value: overlay,
                child: LiziAppearanceScope(
                  appearance: _appearance,
                  child: PaletteScope(
                    palette: _appearance.palette,
                    child: BackdropGroup(
                      child: PaperToastLayer(
                        child: child ?? const SizedBox.shrink(),
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
          home: AppShell(appearance: _appearance),
        );
      },
    );
  }
}
