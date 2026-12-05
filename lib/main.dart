import 'package:material_ui/material_ui.dart';

import 'app_shell.dart';
import 'theme.dart';
import 'ui/widgets/heatmap.dart';
import 'ui/widgets/paper_chrome.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyApp());
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final LiziAppearance _appearance = LiziAppearance();

  @override
  void dispose() {
    _appearance.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _appearance,
      builder: (context, _) {
        return MaterialApp(
          title: '栗子助手',
          theme: LiziTheme.light(_appearance.themeId),
          darkTheme: LiziTheme.dark(_appearance.themeId),
          themeMode: ThemeMode.system,
          builder: (context, child) {
            return PaletteScope(
              palette: _appearance.palette,
              child: PaperToastLayer(
                child: child ?? const SizedBox.shrink(),
              ),
            );
          },
          home: AppShell(appearance: _appearance),
        );
      },
    );
  }
}
