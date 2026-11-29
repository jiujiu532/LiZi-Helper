import 'package:flutter_test/flutter_test.dart';

import 'package:lizi_helper/main.dart';

void main() {
  testWidgets('壳层启动并显示底栏', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('首页'), findsOneWidget);
    expect(find.text('账号'), findsWidgets);
    expect(find.text('历史'), findsWidgets);
    expect(find.text('设置'), findsWidgets);
  });
}
