import 'package:flutter_test/flutter_test.dart';
import 'package:lizi_helper/data/store.dart';
import 'package:lizi_helper/models.dart';
import 'package:lizi_helper/ui/home_page.dart';
import 'package:lizi_helper/theme.dart';
import 'package:lizi_helper/ui/lanes_page.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('今日进度按账号数合计，每号 3 次', () {
    final store = Store();
    store.accounts = const [
      Account(id: 'a', email: 'a@x.com', password: 'p'),
      Account(id: 'b', email: 'b@x.com', password: 'p'),
    ];
    final empty = store.todayTotals();
    expect(empty, (0, 6));

    store.sessions = [
      Session(
        id: 's1',
        accountId: 'a',
        startedAt: DateTime.now(),
        ok: true,
        fromCount: 0,
        toCount: 3,
        dailyLimit: 3,
      ),
    ];
    expect(store.todayTotals(), (3, 6));

    expect(
      store.todayTotals(live: const {'b': (2, 3)}),
      (5, 6),
    );
  });

  test('路数夹在 1..20，默认 1，toJson 带上', () {
    final store = Store();
    expect(store.claimLanes, 1);
    expect(Store.clampLanes(0), 1);
    expect(Store.clampLanes(21), 20);
    expect(Store.clampLanes(8), 8);
    expect(Store.lanesLabel(1), '1 线程');
    expect(Store.lanesLabel(3), '3 线程');
    expect(Store.lanesLabel(20), '20 线程');
    store.claimLanes = 8;
    expect(store.toJson()['claimLanes'], 8);
    expect(store.scheduleHubLabel, '已关闭');
    expect(store.backupHubLabel, '暂无账号');
  });

  test('带账号前缀的领取日志对上号', () {
    final home = HomeController();
    home.beginClaim('acc-a');
    home.beginClaim('acc-b');
    home.appendClaimLog('[acc-b] 上报#1 code=200 → 进度 1/3');
    expect(home.liveOf('acc-b'), (1, 3));
    expect(home.liveOf('acc-a'), isNull);
    expect(home.snapshot.lastClaimStatus, contains('进度 1/3'));
    expect(home.snapshot.claimLogs.last.accountId, 'acc-b');
  });

  test('无前缀的进度行不对到正在领的号', () {
    final home = HomeController();
    home.beginClaim('acc-a');
    home.appendClaimLog('进度 2/3');
    expect(home.liveOf('acc-a'), isNull);
    expect(home.snapshot.claimLogs.last.accountId, isNull);
  });

  test('同号一天多次会话按当日最大累计，全部三个号是 9', () {
    final now = DateTime(2026, 11, 26, 10);
    final sessions = [
      for (final id in ['a', 'b', 'c']) ...[
        Session(
          id: 's-$id-1',
          accountId: id,
          startedAt: now,
          ok: true,
          fromCount: 0,
          toCount: 1,
          dailyLimit: 3,
        ),
        Session(
          id: 's-$id-2',
          accountId: id,
          startedAt: now.add(const Duration(minutes: 5)),
          ok: true,
          fromCount: 0,
          toCount: 3,
          dailyLimit: 3,
        ),
      ],
    ];
    expect(Store.claimedOnDay(sessions, null, '2026-11-26'), 9);
    expect(Store.claimedOnDay(sessions, 'a', '2026-11-26'), 3);
  });

  testWidgets('并发线程控件显示当前线程数并支持微调', (tester) async {
    var current = 3;
    await tester.pumpWidget(
      MaterialApp(
        theme: LiziTheme.light(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) {
              return LanesControl(
                value: current,
                tierLabel: '省电稳定',
                onChanged: (v) => setState(() => current = v),
              );
            },
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('并发线程'), findsOneWidget);
    final semantics = tester.getSemantics(find.bySemanticsLabel('并发线程'));
    expect(semantics.label, '并发线程');
    expect(semantics.value, '3 线程');

    await tester.tap(find.byIcon(Icons.add_rounded));
    await tester.pumpAndSettle();
    expect(current, 4);
  });
}
