import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'package:lizi_helper/main.dart';
import 'package:lizi_helper/theme.dart';
import 'package:lizi_helper/ui/widgets/paper_chrome.dart';

void main() {
  testWidgets('提示钉在屏幕上半，不贴底栏', (tester) async {
    await tester.pumpWidget(const MyApp());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    final ctx = tester.element(find.text('首页'));
    showPaperToast(ctx, '今日已领满');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final toast = find.text('今日已领满');
    expect(toast, findsOneWidget);

    final top = tester.getTopLeft(toast).dy;
    final screen = tester.getSize(find.byType(MaterialApp));
    expect(top, lessThan(screen.height * 0.25));
    expect(top, lessThan(120));
  });

  testWidgets('没有宿主时 Overlay 回退也在顶部', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showPaperToast(context, '已切换'),
                child: const Text('触发'),
              );
            },
          ),
        ),
      ),
    );
    await tester.tap(find.text('触发'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));

    final toast = find.text('已切换');
    expect(toast, findsOneWidget);
    final top = tester.getTopLeft(toast).dy;
    expect(top, lessThan(120));
  });
}
