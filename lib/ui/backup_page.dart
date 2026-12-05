import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../data/store.dart';
import '../data/webdav_client.dart';
import '../theme.dart';
import 'widgets/paper_chrome.dart';
import 'widgets/paper_icons.dart';

/// 本地 JSON 导入导出 + WebDAV。文件不写入仓库。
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
  bool _hideDavPass = true;
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _dav = WebDavClient();

  int get _accountCount => _store.accounts.length;
  int get _historyCount => _store.sessions.length;

  @override
  void initState() {
    super.initState();
    _store = widget.store ?? Store();
    _init();
  }

  @override
  void dispose() {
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

  Future<void> _persistDav() async {
    await _store.setWebDav(
      url: _urlCtrl.text,
      user: _userCtrl.text,
      password: _passCtrl.text,
    );
  }

  Future<void> _uploadDav() async {
    if (_busy) return;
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
    return Scaffold(
      body: SafeArea(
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
                    child: ListView(
                      key: const PageStorageKey('backup-scroll'),
                      primary: false,
                      padding: EdgeInsets.fromLTRB(
                        16,
                        8,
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
                              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                              child: Text(
                                _error!,
                                style: Theme.of(context).textTheme.bodyMedium
                                    ?.copyWith(color: scheme.onErrorContainer),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        PaperSection(
                          title: '带走你的领取记录',
                          subtitle: _store.preview
                              ? '当前是预览数据 · 账号 $_accountCount · 历史 $_historyCount。导出含明文密码和令牌，只放本机，不要提交 git。'
                              : '账号 $_accountCount · 历史 $_historyCount。导出含明文密码和令牌，只放本机，不要提交 git。',
                        ),
                        PaperMenuTile(
                          title: '导出备份文件',
                          subtitle: '保存 lizi_store.json 到本机',
                          onTap: _busy ? null : _export,
                          trailing: Icon(
                            Icons.file_upload_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        PaperMenuTile(
                          title: '导入备份文件',
                          subtitle: '选择 JSON，与现有账号合并',
                          onTap: _busy ? null : _import,
                          trailing: Icon(
                            Icons.file_download_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const PaperSection(
                          title: 'WebDAV',
                          subtitle: '只传 lizi_store.json。默认 HTTPS。',
                        ),
                        Card(
                          child: Column(
                            children: [
                              _DavLine(
                                label: '地址',
                                controller: _urlCtrl,
                                enabled: !_busy,
                                keyboardType: TextInputType.url,
                                hint: 'https://nas.example/dav/',
                              ),
                              Divider(height: 1, color: scheme.outlineVariant),
                              _DavLine(
                                label: '用户名',
                                controller: _userCtrl,
                                enabled: !_busy,
                              ),
                              Divider(height: 1, color: scheme.outlineVariant),
                              _DavLine(
                                label: '密码',
                                controller: _passCtrl,
                                enabled: !_busy,
                                obscure: _hideDavPass,
                                trailing: PaperEyeButton(
                                  open: !_hideDavPass,
                                  onPressed: () => setState(
                                    () => _hideDavPass = !_hideDavPass,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                            child: Row(
                              children: [
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '允许局域网 HTTP',
                                        style: TextStyle(fontWeight: FontWeight.w600),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        '仅给 NAS 等内网地址用',
                                        style: TextStyle(fontSize: 12),
                                      ),
                                    ],
                                  ),
                                ),
                                PaperSwitch(
                                  value: _store.webdavAllowHttp,
                                  onChanged: _busy
                                      ? null
                                      : (v) async {
                                          await _store.setWebDav(
                                            allowHttp: v,
                                          );
                                          if (mounted) setState(() {});
                                        },
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        PaperMenuTile(
                          title: '上传到 WebDAV',
                          subtitle: '覆盖远端的 lizi_store.json',
                          onTap: _busy ? null : _uploadDav,
                          trailing: Icon(
                            Icons.cloud_upload_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        PaperMenuTile(
                          title: '从 WebDAV 下载并合并',
                          subtitle: '拉回后与本机账号合并',
                          onTap: _busy ? null : _downloadDav,
                          trailing: Icon(
                            Icons.cloud_download_outlined,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _DavLine extends StatelessWidget {
  const _DavLine({
    required this.label,
    required this.controller,
    required this.enabled,
    this.keyboardType,
    this.hint,
    this.obscure = false,
    this.trailing,
  });

  final String label;
  final TextEditingController controller;
  final bool enabled;
  final TextInputType? keyboardType;
  final String? hint;
  final bool obscure;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 8, 2),
      child: Row(
        children: [
          SizedBox(
            width: 56,
            child: Text(
              label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          Expanded(
            child: TextField(
              controller: controller,
              enabled: enabled,
              obscureText: obscure,
              keyboardType: keyboardType,
              style: const TextStyle(fontSize: 14, height: 1.3),
              decoration: InputDecoration(
                hintText: hint,
                isDense: true,
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                disabledBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
