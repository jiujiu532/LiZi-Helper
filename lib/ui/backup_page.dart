import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../data/webdav_client.dart';
import '../theme.dart';
import 'widgets/lizi_motion.dart';
import 'widgets/milk_glass.dart';
import 'widgets/paper_chrome.dart';
import 'widgets/paper_icons.dart';

/// 本地 JSON 导入导出 + WebDAV 云端同步。文件不写入仓库。
class BackupPage extends StatefulWidget {
  const BackupPage({super.key, this.store});

  final Store? store;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  late Store _store;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _dav = WebDavClient();

  int get _accountCount => _store.accounts.length;
  int get _historyCount => _store.sessions.length;
  bool get _hasWebDav => _urlCtrl.text.trim().isNotEmpty;

  String get _shortWebDavHost {
    final raw = _urlCtrl.text.trim();
    if (raw.isEmpty) return '';
    final uri = Uri.tryParse(raw);
    if (uri != null && uri.host.isNotEmpty) {
      final path = uri.path.isEmpty || uri.path == '/' ? '' : uri.path;
      return '${uri.host}$path';
    }
    return raw.replaceFirst(RegExp(r'^https?://'), '');
  }

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? Store();
    _init();
  }

  @override
  void dispose() {
    _dav.close();
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _syncDavFields() {
    _urlCtrl.text = _store.webdavUrl;
    _userCtrl.text = _store.webdavUser;
    _passCtrl.text = _store.webdavPassword;
  }

  @override
  void didUpdateWidget(BackupPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store && widget.store != null) {
      _store = widget.store!;
      _syncDavFields();
      setState(() {
        _loading = false;
        _error = null;
      });
    }
  }

  Future<void> _init() async {
    try {
      if (widget.store == null) {
        await _store.load();
      }
    } catch (e) {
      _error = '读取本地数据失败：$e';
    }
    if (!mounted) return;
    _syncDavFields();
    setState(() => _loading = false);
  }

  Future<void> _snack(String text) async {
    if (!mounted) return;
    showPaperToast(context, text);
  }

  Future<bool> _confirmExport() async {
    final scheme = Theme.of(context).colorScheme;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          icon: Icon(Icons.warning_amber_rounded, color: scheme.error),
          title: const Text('文件含明文密码'),
          content: const Text(
            '导出的 JSON 含账号密码和令牌。请只保存在本机私有位置，不要分享，也不要提交到 git。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('仍要导出'),
            ),
          ],
        );
      },
    );
    return ok == true;
  }

  Future<void> _export() async {
    if (_busy) return;
    final confirmed = await _confirmExport();
    if (!confirmed) {
      await _snack('已取消导出');
      return;
    }
    setState(() => _busy = true);
    try {
      final json = _store.exportJson();
      final bytes = Uint8List.fromList(utf8.encode(json));
      var saved = false;
      try {
        final path = await FilePicker.platform.saveFile(
          dialogTitle: '导出备份',
          fileName: Store.fileName,
          type: FileType.custom,
          allowedExtensions: const ['json'],
          bytes: bytes,
        );
        if (path == null) {
          await _snack('已取消导出');
          return;
        }
        saved = true;
      } on UnimplementedError {
        saved = await _exportToDirectory(json);
        if (!saved) {
          await _snack('已取消导出');
          return;
        }
      }
      if (saved) await _snack('已导出');
    } catch (e) {
      await _snack('导出失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _exportToDirectory(String json) async {
    final dir = await FilePicker.platform.getDirectoryPath(
      dialogTitle: '选择导出目录',
    );
    if (dir == null || dir.isEmpty) return false;
    final file = File('$dir${Platform.pathSeparator}${Store.fileName}');
    await file.writeAsString(json, encoding: utf8);
    return true;
  }

  Future<void> _import() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        dialogTitle: '导入备份',
        type: FileType.custom,
        allowedExtensions: const ['json'],
        allowMultiple: false,
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        await _snack('已取消导入');
        return;
      }
      final picked = result.files.single;
      final raw = await _readPicked(picked);
      await _store.importJson(raw);
      if (!mounted) return;
      setState(() {});
      await _snack('已导入：账号 $_accountCount / 历史 $_historyCount');
    } on FormatException catch (e) {
      await _snack('导入失败：${e.message}');
    } catch (e) {
      await _snack('导入失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String> _readPicked(PlatformFile picked) async {
    if (picked.bytes != null && picked.bytes!.isNotEmpty) {
      return utf8.decode(picked.bytes!);
    }
    final path = picked.path;
    if (path == null || path.isEmpty) {
      throw const FormatException('无法读取所选文件');
    }
    return File(path).readAsString(encoding: utf8);
  }

  Future<void> _persistDav({bool? allowHttp}) async {
    await _store.setWebDav(
      url: _urlCtrl.text,
      user: _userCtrl.text,
      password: _passCtrl.text,
      allowHttp: allowHttp,
    );
  }

  Future<void> _openWebDavConfigSheet() async {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final sheetBg =
        dark ? scheme.surfaceContainerLow : scheme.surfaceContainerLowest;
    var hidePass = true;
    var allowHttp = _store.webdavAllowHttp;

    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottom = MediaQuery.paddingOf(ctx).bottom;
            final inset = MediaQuery.viewInsetsOf(ctx).bottom;
            return Padding(
              padding: EdgeInsets.only(bottom: inset),
              child: Container(
                decoration: BoxDecoration(
                  color: sheetBg,
                  borderRadius:
                      const BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.45),
                    width: 0.7,
                  ),
                ),
                padding: EdgeInsets.fromLTRB(20, 12, 20, bottom + 20),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(
                        child: Container(
                          width: 36,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 14),
                          decoration: BoxDecoration(
                            color: scheme.outlineVariant.withValues(alpha: 0.6),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          Text(
                            'WebDAV 服务器',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: scheme.onSurface,
                            ),
                          ),
                          const Spacer(),
                          if (_urlCtrl.text.trim().isNotEmpty ||
                              _userCtrl.text.trim().isNotEmpty)
                            TextButton(
                              onPressed: () {
                                _urlCtrl.clear();
                                _userCtrl.clear();
                                _passCtrl.clear();
                                setSheetState(() => allowHttp = false);
                              },
                              style: TextButton.styleFrom(
                                minimumSize: const Size(0, 32),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                foregroundColor: scheme.error,
                              ),
                              child: const Text(
                                '清空',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      _SheetField(
                        label: '服务器地址',
                        hint: 'https://nas.example/dav/',
                        icon: Icons.link_rounded,
                        controller: _urlCtrl,
                        keyboardType: TextInputType.url,
                      ),
                      const SizedBox(height: 12),
                      _SheetField(
                        label: '用户名',
                        hint: '选填或按服务端要求',
                        icon: Icons.person_outline_rounded,
                        controller: _userCtrl,
                      ),
                      const SizedBox(height: 12),
                      _SheetField(
                        label: '密码',
                        hint: '应用专用密码或登录密码',
                        icon: Icons.key_outlined,
                        controller: _passCtrl,
                        obscure: hidePass,
                        trailing: PaperEyeButton(
                          open: !hidePass,
                          onPressed: () =>
                              setSheetState(() => hidePass = !hidePass),
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.fromLTRB(14, 11, 12, 11),
                        decoration: BoxDecoration(
                          color: scheme.surfaceContainerHigh,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '允许局域网 HTTP',
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '仅给家庭 NAS 等内网地址使用',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            PaperSwitch(
                              value: allowHttp,
                              onChanged: (v) =>
                                  setSheetState(() => allowHttp = v),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      PressScale(
                        scaleTo: 0.98,
                        child: SizedBox(
                          height: 48,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              shape: const StadiumBorder(),
                            ),
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text(
                              '保存配置',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    if (saved == true) {
      await _persistDav(allowHttp: allowHttp);
      if (mounted) setState(() {});
      await _snack(_hasWebDav ? '已保存 WebDAV 配置' : '已清除 WebDAV 配置');
    } else {
      _syncDavFields();
    }
  }

  Future<void> _uploadDav() async {
    if (_busy) return;
    if (!_hasWebDav) {
      await _snack('请先配置 WebDAV 服务器地址');
      await _openWebDavConfigSheet();
      return;
    }
    final confirmed = await _confirmExport();
    if (!confirmed) {
      await _snack('已取消上传');
      return;
    }
    setState(() => _busy = true);
    try {
      await _persistDav();
      await _dav.put(
        endpoint: _urlCtrl.text,
        user: _userCtrl.text,
        password: _passCtrl.text,
        body: _store.exportJson(),
        allowHttp: _store.webdavAllowHttp,
      );
      await _snack('已上传到 WebDAV');
    } catch (e) {
      await _snack('上传失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _downloadDav() async {
    if (_busy) return;
    if (!_hasWebDav) {
      await _snack('请先配置 WebDAV 服务器地址');
      await _openWebDavConfigSheet();
      return;
    }
    setState(() => _busy = true);
    try {
      await _persistDav();
      final raw = await _dav.get(
        endpoint: _urlCtrl.text,
        user: _userCtrl.text,
        password: _passCtrl.text,
        allowHttp: _store.webdavAllowHttp,
      );
      await _store.importJson(raw);
      if (!mounted) return;
      setState(() {});
      await _snack('已从 WebDAV 导入：账号 $_accountCount / 历史 $_historyCount');
    } catch (e) {
      await _snack('下载失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final nested = Navigator.of(context).canPop();
    final configured = _hasWebDav;

    return Scaffold(
      body: ArchiveGridBackdrop(
        child: SafeArea(
          bottom: false,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  children: [
                    LiziMasthead(
                      title: '备份与恢复',
                      code: 'BACKUP / DATA',
                      onBack: nested ? () => Navigator.of(context).pop() : null,
                    ),
                    if (_busy) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: ScrollEdgeMist(
                        bottomHeight: nested ? 24 : 36,
                        child: ListView(
                          key: const PageStorageKey('backup-scroll'),
                          primary: false,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            6,
                            16,
                            nested
                                ? LiziTheme.nestedClearance(context)
                                : LiziTheme.dockClearance(context),
                          ),
                          children: [
                            if (_error != null) ...[
                              Card(
                                color: scheme.errorContainer,
                                child: Padding(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 14, 16, 14),
                                  child: Text(
                                    _error!,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(
                                          color: scheme.onErrorContainer,
                                        ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                            ],

                            // 01 / 本地快照：紧凑存档总览 + 双列 Bento 导出/导入
                            const PaperSection(
                              code: '01 / LOCAL SNAPSHOT',
                              title: '本地档案',
                            ),
                            ArchiveStagger(
                              index: 0,
                              child: PaperGroupCard(
                                dividerIndent: 16,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      14,
                                      16,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: BoxDecoration(
                                            color: scheme.primary
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                          child: Icon(
                                            Icons.inventory_2_outlined,
                                            size: 18,
                                            color: scheme.primary,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Text(
                                                    '当前本机存档',
                                                    style: TextStyle(
                                                      fontSize: 14.5,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      color: scheme.onSurface,
                                                    ),
                                                  ),
                                                  if (_store.preview) ...[
                                                    const SizedBox(width: 6),
                                                    _StatusPill(
                                                      label: '预览',
                                                      active: false,
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                '文件名 ${Store.fileName}',
                                                style: TextStyle(
                                                  fontFamily: 'monospace',
                                                  fontSize: 11,
                                                  color:
                                                      scheme.onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: scheme.surfaceContainerHigh,
                                            borderRadius:
                                                BorderRadius.circular(999),
                                          ),
                                          child: Text(
                                            '$_accountCount 账号 · $_historyCount 记录',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              color: scheme.onSurface,
                                              fontFeatures: const [
                                                FontFeature.tabularFigures(),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      14,
                                      14,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: _VaultActionTile(
                                            icon: Icons.file_upload_outlined,
                                            title: '导出备份',
                                            caption: '保存 JSON 到本机',
                                            accent: true,
                                            onTap: _busy ? null : _export,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: _VaultActionTile(
                                            icon: Icons.file_download_outlined,
                                            title: '导入合并',
                                            caption: '读取文件并合入',
                                            accent: false,
                                            onTap: _busy ? null : _import,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 9, 6, 4),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    size: 13,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '导出文件包含明文密码与令牌，请妥善保存在私有位置。',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // 02 / WebDAV 云端同步：收口配置至独立底板 + 一体化双胶囊操作栏
                            const PaperSection(
                              code: '02 / WEBDAV CLOUD',
                              title: 'WebDAV 同步',
                            ),
                            ArchiveStagger(
                              index: 1,
                              child: PaperGroupCard(
                                dividerIndent: 16,
                                children: [
                                  PaperGroupRow(
                                    leading: Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: configured
                                            ? scheme.primary
                                                .withValues(alpha: 0.14)
                                            : scheme.surfaceContainerHigh,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        configured
                                            ? Icons.cloud_done_outlined
                                            : Icons.cloud_outlined,
                                        size: 18,
                                        color: configured
                                            ? scheme.primary
                                            : scheme.onSurfaceVariant,
                                      ),
                                    ),
                                    title: '服务器配置',
                                    subtitle: configured
                                        ? _shortWebDavHost
                                        : '填写 WebDAV 地址与访问凭据',
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        _StatusPill(
                                          label: configured
                                              ? (_store.webdavAllowHttp
                                                  ? 'HTTP'
                                                  : 'HTTPS')
                                              : '未配置',
                                          active: configured,
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.chevron_right_rounded,
                                          size: 19,
                                          color: scheme.onSurfaceVariant,
                                        ),
                                      ],
                                    ),
                                    onTap: _busy ? null : _openWebDavConfigSheet,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      14,
                                      14,
                                      14,
                                      14,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: PressScale(
                                            scaleTo: 0.97,
                                            enabled: !_busy,
                                            child: SizedBox(
                                              height: 44,
                                              child: configured
                                                  ? FilledButton.icon(
                                                      style: FilledButton
                                                          .styleFrom(
                                                        shape:
                                                            const StadiumBorder(),
                                                        elevation: 0,
                                                      ),
                                                      onPressed: _busy
                                                          ? null
                                                          : _uploadDav,
                                                      icon: const Icon(
                                                        Icons
                                                            .cloud_upload_outlined,
                                                        size: 17,
                                                      ),
                                                      label: const Text(
                                                        '上传云端',
                                                        style: TextStyle(
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    )
                                                  : FilledButton.tonalIcon(
                                                      style: FilledButton
                                                          .styleFrom(
                                                        shape:
                                                            const StadiumBorder(),
                                                        elevation: 0,
                                                      ),
                                                      onPressed: _busy
                                                          ? null
                                                          : _uploadDav,
                                                      icon: const Icon(
                                                        Icons
                                                            .cloud_upload_outlined,
                                                        size: 17,
                                                      ),
                                                      label: const Text(
                                                        '上传云端',
                                                        style: TextStyle(
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: PressScale(
                                            scaleTo: 0.97,
                                            enabled: !_busy,
                                            child: SizedBox(
                                              height: 44,
                                              child: OutlinedButton.icon(
                                                style: OutlinedButton.styleFrom(
                                                  shape: const StadiumBorder(),
                                                  side: BorderSide(
                                                    color: scheme.outlineVariant
                                                        .withValues(
                                                      alpha: 0.7,
                                                    ),
                                                  ),
                                                ),
                                                onPressed:
                                                    _busy ? null : _downloadDav,
                                                icon: const Icon(
                                                  Icons.cloud_download_outlined,
                                                  size: 17,
                                                ),
                                                label: const Text(
                                                  '下载合并',
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(6, 9, 6, 4),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.shield_outlined,
                                    size: 13,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      '仅同步 ${Store.fileName}，默认要求 HTTPS 加密连接。',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _VaultActionTile extends StatelessWidget {
  const _VaultActionTile({
    required this.icon,
    required this.title,
    required this.caption,
    required this.accent,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String caption;
  final bool accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bg = accent
        ? scheme.primary.withValues(alpha: 0.10)
        : scheme.surfaceContainerHigh;
    final iconColor = accent ? scheme.primary : scheme.onSurface;
    return PressScale(
      scaleTo: 0.96,
      enabled: onTap != null,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 13),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 20, color: iconColor),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  caption,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: active
            ? scheme.primary.withValues(alpha: 0.14)
            : scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: active ? scheme.primary : scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SheetField extends StatelessWidget {
  const _SheetField({
    required this.label,
    required this.hint,
    required this.icon,
    required this.controller,
    this.keyboardType,
    this.obscure = false,
    this.trailing,
  });

  final String label;
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 6),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
        TextField(
          controller: controller,
          obscureText: obscure,
          keyboardType: keyboardType,
          style: const TextStyle(fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            prefixIcon: Icon(icon, size: 18, color: scheme.onSurfaceVariant),
            suffixIcon: trailing,
            filled: true,
            fillColor: scheme.surfaceContainerHigh,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: scheme.primary, width: 1.3),
            ),
          ),
        ),
      ],
    );
  }
}
