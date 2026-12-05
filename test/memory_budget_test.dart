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
}
