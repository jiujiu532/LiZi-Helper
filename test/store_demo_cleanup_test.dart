import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lizi_helper/data/store.dart';
import 'package:lizi_helper/models.dart';
import 'package:lizi_helper/native/helper_channel.dart';

class _FakeLegacyChannel extends HelperChannel {
  _FakeLegacyChannel(this._legacyCfg);

  final Map<String, Object?> _legacyCfg;
  bool cancelCalled = false;

  @override
  Future<Map<String, Object?>> readLegacyCfg() async => _legacyCfg;

  @override
  Future<bool> cancelLegacyAlarm() async {
    cancelCalled = true;
    return true;
  }
}

Future<File> _tempStoreFile(String tag) async {
  final dir = await Directory.systemTemp.createTemp('lizi_store_$tag');
  addTearDown(() async {
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });
  return File('${dir.path}${Platform.pathSeparator}${Store.fileName}');
}

Map<String, Object?> _demoMapleJson({String id = 'acc-demo-maple'}) => {
      'id': id,
      'email': 'maple@lizi.demo',
      'password': 'demo',
      'jwt': 'eyJdemoMaple',
      'userId': '10001',
      'nickname': '枫糖',
      'group': '',
    };

Map<String, Object?> _demoChestJson() => {
      'id': 'acc-demo-chest',
      'email': 'chestnut@lizi.demo',
      'password': 'demo',
      'jwt': 'eyJdemoChest',
      'userId': '10002',
      'nickname': '板栗',
      'group': '',
    };

Map<String, Object?> _realAccountJson({
  String id = 'acc-real-1',
  String email = 'real@example.com',
  String nickname = '真实用户',
}) =>
    {
      'id': id,
      'email': email,
      'password': 'secret',
      'jwt': 'eyJrealToken',
      'userId': '20001',
      'nickname': nickname,
      'group': '主力',
    };

Map<String, Object?> _sessionJson({
  required String id,
  required String accountId,
  required bool ok,
  int toCount = 3,
  DateTime? startedAt,
}) {
  final t = startedAt ?? DateTime(2026, 12, 28, 9, 5);
  return {
    'id': id,
    'accountId': accountId,
    'startedAt': t.toIso8601String(),
    'endedAt': t.add(const Duration(minutes: 2)).toIso8601String(),
    'ok': ok,
    'fromCount': 0,
    'toCount': toCount,
    'dailyLimit': 3,
    'codes': [ok ? 200 : 401],
  };
}

void main() {
  test('1. 空目录首次 load 保持空库且落盘不含 preview 与演示数据', () async {
    final file = await _tempStoreFile('fresh_');
    final store = Store(file: file);

    await store.load();

    expect(store.accounts, isEmpty);
    expect(store.sessions, isEmpty);
    expect(store.currentAccountId, isNull);
    expect(store.current, isNull);
    expect(store.backupHubLabel, '暂无账号');

    expect(await file.exists(), isTrue);
    final persisted =
        (jsonDecode(await file.readAsString()) as Map).cast<String, Object?>();
    expect(persisted.containsKey('preview'), isFalse);
    expect(persisted['accounts'], isEmpty);
    expect(persisted['sessions'], isEmpty);
    expect(persisted['currentAccountId'], '');
  });

  test('2. 损坏 JSON 文件 load 后重建为空库且不灌入演示数据', () async {
    final file = await _tempStoreFile('corrupted_');
    await file.writeAsString('{broken json', encoding: utf8);

    final store = Store(file: file);
    await store.load();

    expect(store.accounts, isEmpty);
    expect(store.sessions, isEmpty);
    expect(store.currentAccountId, isNull);

    final persisted =
        (jsonDecode(await file.readAsString()) as Map).cast<String, Object?>();
    expect(persisted.containsKey('preview'), isFalse);
    expect(persisted['accounts'], isEmpty);
    expect(persisted['sessions'], isEmpty);

    // 解析中途异常（accounts 合法但后续字段类型非法）也应回滚为空库而非残留脏数据
    await file.writeAsString(
      jsonEncode({
        'accounts': [_demoMapleJson()],
        'sessions': [
          {'id': 12345, 'accountId': 'acc-demo-maple'},
        ],
        'preview': true,
      }),
      encoding: utf8,
    );
    final partialStore = Store(file: file);
    await partialStore.load();
    expect(partialStore.accounts, isEmpty);
    expect(partialStore.sessions, isEmpty);
    expect(partialStore.currentAccountId, isNull);
  });

  test('3. 纯预览老库 load 后清空演示数据并移除磁盘 preview 键', () async {
    final file = await _tempStoreFile('pure_preview_');
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'preview': true,
        'currentAccountId': 'acc-demo-maple',
        'accounts': [_demoMapleJson(), _demoChestJson()],
        'sessions': [
          _sessionJson(id: 'ses-demo-0', accountId: 'acc-demo-maple', ok: true),
          _sessionJson(id: 'ses-demo-1', accountId: 'acc-demo-chest', ok: true),
        ],
      }),
      encoding: utf8,
    );

    final store = Store(file: file);
    await store.load();

    expect(store.accounts, isEmpty);
    expect(store.sessions, isEmpty);
    expect(store.currentAccountId, isNull);
    expect(store.lifetimeClaimed, 0);

    final persisted =
        (jsonDecode(await file.readAsString()) as Map).cast<String, Object?>();
    expect(persisted.containsKey('preview'), isFalse);
    expect(persisted['accounts'], isEmpty);
    expect(persisted['sessions'], isEmpty);
    expect(persisted['currentAccountId'], '');
  });

  test('4. 真假混合老库 load 精准清假留真、修正当前账号并保留全部配置', () async {
    final file = await _tempStoreFile('mixed_');
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'preview': false,
        'currentAccountId': 'acc-demo-maple',
        'themeId': 'jade',
        'themeMode': 'dark',
        'schedule': {
          'enabled': true,
          'mode': 'interval',
          'hour': 8,
          'minute': 30,
          'intervalMinutes': 45,
        },
        'webdavUrl': 'https://dav.example.com/lizi/',
        'webdavUser': 'alice',
        'webdavPassword': 'pw',
        'webdavAllowHttp': false,
        'claimLanes': 6,
        'accounts': [
          _demoMapleJson(),
          _demoChestJson(),
          _realAccountJson(),
        ],
        'sessions': [
          _sessionJson(id: 'ses-demo-10', accountId: 'acc-demo-maple', ok: true),
          _sessionJson(
            id: 'ses-fail-maple-1',
            accountId: 'acc-demo-maple',
            ok: false,
            toCount: 0,
          ),
          _sessionJson(
            id: 'bg-fail-chest-1',
            accountId: 'acc-demo-chest',
            ok: false,
            toCount: 0,
          ),
          _sessionJson(
            id: 'ses-real-1',
            accountId: 'acc-real-1',
            ok: true,
            toCount: 3,
          ),
        ],
      }),
      encoding: utf8,
    );

    final store = Store(file: file);
    await store.load();

    expect(store.accounts.map((a) => a.id).toList(), ['acc-real-1']);
    expect(store.sessions.map((s) => s.id).toList(), ['ses-real-1']);
    expect(store.currentAccountId, 'acc-real-1');
    expect(store.current?.email, 'real@example.com');
    expect(store.lifetimeClaimed, 3);

    // 用户配置完全保留
    expect(store.themeId, 'jade');
    expect(store.themeMode, 'dark');
    expect(store.schedule.enabled, isTrue);
    expect(store.schedule.mode, 'interval');
    expect(store.schedule.intervalMinutes, 45);
    expect(store.webdavUrl, 'https://dav.example.com/lizi/');
    expect(store.webdavUser, 'alice');
    expect(store.claimLanes, 6);

    // 已回写干净 JSON 到磁盘
    final persisted =
        (jsonDecode(await file.readAsString()) as Map).cast<String, Object?>();
    expect(persisted.containsKey('preview'), isFalse);
    expect(persisted['currentAccountId'], 'acc-real-1');
    final savedAccounts = (persisted['accounts'] as List)
        .map((e) => (e as Map)['id'])
        .toList();
    final savedSessions = (persisted['sessions'] as List)
        .map((e) => (e as Map)['id'])
        .toList();
    expect(savedAccounts, ['acc-real-1']);
    expect(savedSessions, ['ses-real-1']);
  });

  test('5. 删空全部账号并清空会话后重新 load 仍为空库不回灌', () async {
    final file = await _tempStoreFile('clear_reload_');
    final store = Store(file: file);
    await store.load();

    final added = await store.addAccount(
      email: 'user@example.com',
      password: 'pwd',
      nickname: '小栗',
    );
    await store.addSession(
      Session(
        id: 'ses-user-1',
        accountId: added.id,
        startedAt: DateTime(2026, 12, 28, 10),
        ok: true,
        fromCount: 0,
        toCount: 3,
        dailyLimit: 3,
      ),
    );

    await store.deleteAccount(added.id);
    await store.clearSessions();

    final reloaded = Store(file: file);
    await reloaded.load();

    expect(reloaded.accounts, isEmpty);
    expect(reloaded.sessions, isEmpty);
    expect(reloaded.currentAccountId, isNull);
  });

  test('6. importJson 导入含演示数据的旧备份时过滤全部假账号与关联会话', () async {
    final file = await _tempStoreFile('import_');
    final store = Store(file: file);
    await store.load();

    final legacyBackup = jsonEncode({
      'version': 1,
      'preview': true,
      'currentAccountId': 'acc-demo-maple',
      'accounts': [
        _demoMapleJson(),
        _demoChestJson(),
        // 自定义 ID 但命中演示邮箱（含大小写与空白）也必须过滤
        {
          'id': 'acc-custom-demo-alias',
          'email': '  Maple@Lizi.Demo ',
          'password': 'demo',
          'jwt': 'eyJdemoAlias',
          'userId': '10099',
          'nickname': '伪装枫糖',
          'group': '',
        },
        _realAccountJson(id: 'acc-real-imported', email: 'ok@example.com'),
      ],
      'sessions': [
        _sessionJson(id: 'ses-demo-99', accountId: 'acc-real-imported', ok: true),
        _sessionJson(
          id: 'ses-fail-maple-2',
          accountId: 'acc-demo-maple',
          ok: false,
          toCount: 0,
        ),
        _sessionJson(
          id: 'ses-fail-alias-1',
          accountId: 'acc-custom-demo-alias',
          ok: false,
          toCount: 0,
        ),
        _sessionJson(
          id: 'ses-real-imported',
          accountId: 'acc-real-imported',
          ok: true,
          toCount: 2,
        ),
      ],
    });

    await store.importJson(legacyBackup);

    expect(store.accounts.map((a) => a.id).toList(), ['acc-real-imported']);
    expect(store.sessions.map((s) => s.id).toList(), ['ses-real-imported']);
    expect(store.currentAccountId, 'acc-real-imported');

    final persisted =
        (jsonDecode(await file.readAsString()) as Map).cast<String, Object?>();
    expect(persisted.containsKey('preview'), isFalse);
    expect((persisted['accounts'] as List).length, 1);
    expect((persisted['sessions'] as List).length, 1);
  });

  test('7. reloadFromDisk 遇到含遗留演示数据的磁盘文件时在内存中净化并修正当前账号', () async {
    final file = await _tempStoreFile('reload_disk_');
    final store = Store(file: file);
    await store.load();

    // 模拟外部进程写入了包含遗留演示数据的文件
    await file.writeAsString(
      jsonEncode({
        'version': 1,
        'preview': false,
        'currentAccountId': 'acc-demo-maple',
        'accounts': [
          _demoMapleJson(),
          _realAccountJson(id: 'acc-real-bg', email: 'bg@example.com'),
        ],
        'sessions': [
          _sessionJson(id: 'ses-demo-7', accountId: 'acc-demo-maple', ok: true),
          _sessionJson(
            id: 'bg-fail-maple',
            accountId: 'acc-demo-maple',
            ok: false,
            toCount: 0,
          ),
          _sessionJson(
            id: 'bg-real-ok',
            accountId: 'acc-real-bg',
            ok: true,
            toCount: 3,
          ),
        ],
      }),
      encoding: utf8,
    );

    final ok = await store.reloadFromDisk();

    expect(ok, isTrue);
    expect(store.accounts.map((a) => a.id).toList(), ['acc-real-bg']);
    expect(store.sessions.map((s) => s.id).toList(), ['bg-real-ok']);
    expect(store.currentAccountId, 'acc-real-bg');
    expect(store.lifetimeClaimed, 3);
  });

  test('8. 旧版 cfg 迁移若命中遗留演示邮箱则跳过且不误置 migrated 标志', () async {
    final demoFile = await _tempStoreFile('legacy_demo_cfg_');
    final demoChannel = _FakeLegacyChannel({
      'account': 'maple@lizi.demo',
      'password': 'demo',
      'jwt': 'eyJdemoMaple',
    });
    final demoStore = Store(channel: demoChannel, file: demoFile);
    await demoStore.load();

    expect(demoStore.accounts, isEmpty);
    expect(demoStore.currentAccountId, isNull);
    expect(demoStore.migrated, isFalse);
    expect(demoStore.legacyAlarmCancelled, isFalse);
    expect(demoChannel.cancelCalled, isFalse);

    // 真实旧版 cfg 仍正常迁移
    final realFile = await _tempStoreFile('legacy_real_cfg_');
    final realChannel = _FakeLegacyChannel({
      'account': 'legacy@example.com',
      'password': 'secret',
      'jwt': 'eyJlegacyReal',
    });
    final realStore = Store(channel: realChannel, file: realFile);
    await realStore.load();

    expect(realStore.accounts.length, 1);
    expect(realStore.accounts.first.email, 'legacy@example.com');
    expect(realStore.currentAccountId, realStore.accounts.first.id);
    expect(realStore.migrated, isTrue);
    expect(realStore.legacyAlarmCancelled, isTrue);
    expect(realChannel.cancelCalled, isTrue);
  });
}
