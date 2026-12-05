import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lizi_helper/data/store.dart';
import 'package:lizi_helper/theme.dart';
import 'package:lizi_helper/ui/settings_page.dart';

/// 模拟系统返回：发引擎同款 popRoute 消息。
Future<void> _simulateSystemBack() {
  return TestDefaultBinaryMessengerBinding
      .instance.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMessageCodec().encodeMessage(<String, dynamic>{
      'method': 'popRoute',
    }),
    (ByteData? _) {},
  );
}

void main() {
  testWidgets('系统返回从设置二级页回到枢纽，不退出应用', (tester) async {
    final store = Store();
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light(),
        home: SettingsPage(store: store, channel: store.channel),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();
    expect(find.text('版本'), findsOneWidget);

    await _simulateSystemBack();
    await tester.pumpAndSettle();

    expect(find.text('定时'), findsOneWidget);
    expect(find.text('版本'), findsNothing);
    expect(find.text('关于'), findsWidgets);
  });
}
