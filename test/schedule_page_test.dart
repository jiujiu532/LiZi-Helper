import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lizi_helper/data/store.dart';
import 'package:lizi_helper/theme.dart';
import 'package:lizi_helper/ui/schedule_page.dart';
import 'package:lizi_helper/ui/settings_page.dart';

void main() {
  testWidgets('定时页直接打开能看到启用开关', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light(),
        home: const SchedulePage(),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('启用定时'), findsOneWidget);
    expect(find.text('每天固定时刻'), findsOneWidget);
    expect(find.text('保存并生效'), findsOneWidget);
  });

  testWidgets('从设置枢纽推进去也能看到启用开关', (tester) async {
    final store = Store();
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light(),
        home: SettingsPage(store: store, channel: store.channel),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('定时'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('启用定时'), findsOneWidget);
    expect(find.text('每天固定时刻'), findsOneWidget);
    expect(find.text('保存并生效'), findsOneWidget);
  });

  testWidgets('设置枢纽入口叫线程', (tester) async {
    final store = Store();
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light(),
        home: SettingsPage(store: store, channel: store.channel),
      ),
    );
    await tester.pump();
    expect(find.text('定时'), findsOneWidget);
    expect(find.text('已关闭'), findsOneWidget);
    expect(find.text('线程'), findsOneWidget);
    expect(find.text('1 线程'), findsOneWidget);
    expect(find.text('备份与恢复'), findsOneWidget);
    expect(find.text('暂无账号'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);
    expect(find.text('赞助与反馈'), findsOneWidget);
    expect(find.text('助手'), findsNothing);
    expect(find.text('关于栗子助手'), findsNothing);
  });
}
