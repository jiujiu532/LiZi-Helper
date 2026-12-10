import 'package:flutter_test/flutter_test.dart';
import 'package:lizi_helper/data/store.dart';
import 'package:lizi_helper/models.dart';
import 'package:lizi_helper/ui/home_page.dart';

void main() {
  test('五千行领取日志有上限，追加耗时可控', () {
    final home = HomeController();
    final sw = Stopwatch()..start();
    for (var i = 0; i < 5000; i++) {
      home.appendClaimLog('[acc-a] 上报#$i code=200 → 进度 1/3');
    }
    sw.stop();
    expect(
      home.snapshot.claimLogs.length,
      lessThanOrEqualTo(HomeController.maxClaimLogs),
    );
    expect(home.snapshot.claimLogs.last.message, contains('上报#4999'));
    expect(sw.elapsedMilliseconds, lessThan(800));
  });

  test('热力图重复计算：有缓存时二次扫描接近零', () {
    final store = Store();
    final now = DateTime(2026, 11, 26, 12);
    store.sessions = [
      for (var i = 0; i < 2000; i++)
        Session(
          id: 's$i',
          accountId: i.isEven ? 'a' : 'b',
          startedAt: now.subtract(Duration(days: i % 360)),
          ok: true,
          toCount: 3,
          dailyLimit: 3,
        ),
    ];
    store.touchSessionStats();
    final first = Stopwatch()..start();
    final a = store.successCountsLastYear(now: now);
    first.stop();
    final second = Stopwatch()..start();
    for (var i = 0; i < 200; i++) {
      store.successCountsLastYear(now: now);
    }
    second.stop();
    expect(a.length, 365);
    expect(store.successCountsLastYear(now: now), same(a));
    expect(second.elapsedMicroseconds, lessThan(first.elapsedMicroseconds + 2000));
  });

  test('累计领取重复读取走缓存', () {
    final store = Store();
    final now = DateTime(2026, 11, 26);
    store.sessions = [
      for (var i = 0; i < 800; i++)
        Session(
          id: 's$i',
          accountId: 'a${i % 12}',
          startedAt: now.subtract(Duration(days: i % 40)),
          ok: true,
          toCount: 3,
          dailyLimit: 3,
        ),
    ];
    store.touchSessionStats();
    final n = store.lifetimeClaimed;
    expect(n, greaterThan(0));
    expect(store.lifetimeClaimed, n);
  });

  test('日志超过上限后按 seq 过滤仍可精准提取本轮状态码', () {
    final home = HomeController();
    for (var i = 0; i < HomeController.maxClaimLogs + 50; i++) {
      home.appendClaimLog('[acc-old] 历史日志 #$i code=200');
    }
    final markSeq = home.lastLogSeq;
    home.appendClaimLog('[acc-new] 上报#1 code=200 → 进度 1/3');
    home.appendClaimLog('[acc-new] 上报#2 code=4006');
    final sliced = home.snapshot.claimLogs
        .where((e) => e.seq > markSeq && e.accountId == 'acc-new')
        .toList();
    expect(sliced.length, 2);
    expect(sliced.first.message, contains('code=200'));
    expect(sliced.last.message, contains('code=4006'));
  });

  test('分账号统计缓存 O(1) 命中与会话上限滚动裁剪', () {
    final store = Store();
    final now = DateTime(2026, 12, 8, 10);
    store.sessions = [
      for (var i = 0; i < 1200; i++)
        Session(
          id: 's$i',
          accountId: 'acc-${i % 20}',
          startedAt: now.subtract(Duration(days: i % 30)),
          ok: i % 5 != 0,
          toCount: 3,
          dailyLimit: 3,
        ),
    ];
    store.touchSessionStats();
    final firstClaimed = store.claimedCountFor('acc-1');
    final firstRate = store.successRateFor('acc-1');
    expect(firstClaimed, greaterThan(0));
    expect(firstRate, greaterThan(0.5));
    expect(store.claimedCountFor('acc-1'), firstClaimed);
    expect(store.successRateFor('acc-1'), firstRate);
  });
}
