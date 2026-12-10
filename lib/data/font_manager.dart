/// 应用字体注册表与按需加载器（零启动冗余内存占用 + 支持导入手机本地 .ttf/.otf 字体）。
///
/// 内置 4 套 SIL OFL 开源中文字体放在 assets/fonts/ 下，仅在用户选中时通过 [FontLoader]
/// 按需解码加载一次并缓存；选择「系统默认」或「系统衬线」时零额外字体内存开销。
library;

import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

class LiziFontPreset {
  const LiziFontPreset({
    required this.id,
    required this.label,
    required this.tagline,
    required this.description,
    this.family,
    this.assetPath,
    this.fallback = const ['Noto Sans CJK SC', 'MiSans', 'sans-serif'],
  });

  final String id;
  final String label;
  final String tagline;
  final String description;
  final String? family;
  final String? assetPath;
  final List<String> fallback;
}

class PickedFontResult {
  const PickedFontResult({
    required this.path,
    required this.name,
    required this.family,
  });

  final String path;
  final String name;
  final String family;
}

abstract final class LiziFontRegistry {
  static const int maxCustomFontBytes = 32 * 1024 * 1024;

  static const system = LiziFontPreset(
    id: 'system',
    label: '系统默认',
    tagline: '跟随本机',
    description: '跟随手机原厂字体，轻量零额外内存',
  );

  static const wenkai = LiziFontPreset(
    id: 'wenkai',
    label: '霞鹜文楷',
    tagline: '温润书卷',
    description: '现代人文楷体，笔画清秀耐读',
    family: 'LiziWenkai',
    assetPath: 'assets/fonts/LXGWWenKaiLite-Regular.ttf',
  );

  static const round = LiziFontPreset(
    id: 'round',
    label: '寒蝉圆体',
    tagline: '清甜圆润',
    description: '柔和圆角字形，搭配莫奈色更轻盈',
    family: 'LiziRound',
    assetPath: 'assets/fonts/ChillRoundM.otf',
  );

  static const fangsong = LiziFontPreset(
    id: 'fangsong',
    label: '朱雀仿宋',
    tagline: '典雅刊物',
    description: '书页仿宋韵味，诗意档案气质',
    family: 'LiziFangsong',
    assetPath: 'assets/fonts/ZhuqueFangsong-Regular.ttf',
    fallback: ['Noto Serif CJK SC', 'Songti SC', 'serif'],
  );

  static const marker = LiziFontPreset(
    id: 'marker',
    label: '霞鹜漫黑',
    tagline: '轻快漫黑',
    description: '灵动马克笔触，年轻二次元手账感',
    family: 'LiziMarker',
    assetPath: 'assets/fonts/LXGWMarkerGothic-Regular.ttf',
  );

  static const serif = LiziFontPreset(
    id: 'serif',
    label: '系统衬线',
    tagline: '经典宋体',
    description: '系统内置典雅衬线，零额外体积',
    family: 'serif',
    fallback: ['Noto Serif CJK SC', 'Source Han Serif SC', 'Songti SC', 'serif'],
  );

  static const List<LiziFontPreset> presets = [
    system,
    wenkai,
    round,
    fangsong,
    marker,
    serif,
  ];

  static final Set<String> _loadedFamilies = <String>{};
  static final Map<String, Future<void>> _inflight = <String, Future<void>>{};

  static String normalizeId(String? raw) {
    final id = (raw ?? '').trim();
    switch (id) {
      case 'wenkai':
      case 'round':
      case 'fangsong':
      case 'marker':
      case 'serif':
      case 'custom':
      case 'system':
        return id;
      default:
        return 'system';
    }
  }

  static LiziFontPreset presetOf(String id) {
    final norm = normalizeId(id);
    for (final p in presets) {
      if (p.id == norm) return p;
    }
    return system;
  }

  static String labelOf(String id, {String customName = ''}) {
    final norm = normalizeId(id);
    if (norm == 'custom') {
      final clean = customName.trim();
      return clean.isNotEmpty ? clean : '本地字体';
    }
    return presetOf(norm).label;
  }

  static String customFamilyForPath(String path) {
    final h = path.hashCode.toUnsigned(32).toRadixString(16);
    return 'LiziUserFont_$h';
  }

  /// 当前字体对应的有效 fontFamily（尚未加载完成时返回 null，避免触发未知字族抖动）。
  static String? resolvedFamily(String fontId, {String customFontPath = ''}) {
    final norm = normalizeId(fontId);
    if (norm == 'system') return null;
    if (norm == 'serif') return serif.family;
    if (norm == 'custom') {
      if (customFontPath.isEmpty) return null;
      final fam = customFamilyForPath(customFontPath);
      return _loadedFamilies.contains(fam) ? fam : null;
    }
    final preset = presetOf(norm);
    final fam = preset.family;
    if (fam == null) return null;
    return _loadedFamilies.contains(fam) ? fam : null;
  }

  static List<String> fallbackFor(String fontId) {
    final norm = normalizeId(fontId);
    if (norm == 'custom') {
      return const ['Noto Sans CJK SC', 'MiSans', 'sans-serif'];
    }
    return presetOf(norm).fallback;
  }

  static bool isLoaded(String fontId, {String customFontPath = ''}) {
    final norm = normalizeId(fontId);
    if (norm == 'system' || norm == 'serif') return true;
    if (norm == 'custom') {
      if (customFontPath.isEmpty) return false;
      return _loadedFamilies.contains(customFamilyForPath(customFontPath));
    }
    final fam = presetOf(norm).family;
    return fam != null && _loadedFamilies.contains(fam);
  }

  /// 按需将指定字体加载进 Flutter 引擎；重复调用直接复用缓存，零重复 IO。
  static Future<String?> ensureLoaded({
    required String fontId,
    String customFontPath = '',
  }) async {
    final norm = normalizeId(fontId);
    if (norm == 'system') return null;
    if (norm == 'serif') return serif.family;

    if (norm == 'custom') {
      if (customFontPath.isEmpty) return null;
      final file = File(customFontPath);
      if (!await file.exists()) return null;
      final fam = customFamilyForPath(customFontPath);
      if (_loadedFamilies.contains(fam)) return fam;
      await _loadOnce(fam, () async {
        final bytes = await file.readAsBytes();
        if (!hasValidFontHeader(bytes)) {
          throw const FormatException('所选文件不是有效的 TTF / OTF 字体');
        }
        final loader = FontLoader(fam)
          ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
        await loader.load();
      });
      return fam;
    }

    final preset = presetOf(norm);
    final fam = preset.family;
    final asset = preset.assetPath;
    if (fam == null || asset == null) return null;
    if (_loadedFamilies.contains(fam)) return fam;
    await _loadOnce(fam, () async {
      final data = await rootBundle.load(asset);
      final loader = FontLoader(fam)..addFont(Future<ByteData>.value(data));
      await loader.load();
    });
    return fam;
  }

  static Future<void> _loadOnce(
    String family,
    Future<void> Function() task,
  ) async {
    if (_loadedFamilies.contains(family)) return;
    final existing = _inflight[family];
    if (existing != null) {
      await existing;
      return;
    }
    final future = task();
    _inflight[family] = future;
    try {
      await future;
      _loadedFamilies.add(family);
    } finally {
      _inflight.remove(family);
    }
  }

  /// 校验 TrueType / OpenType 字体文件魔数（跳过损坏或非字体文件）。
  static bool hasValidFontHeader(Uint8List bytes) {
    if (bytes.length < 12) return false;
    final b0 = bytes[0];
    final b1 = bytes[1];
    final b2 = bytes[2];
    final b3 = bytes[3];
    // 0x00010000 (TrueType), 'OTTO' (CFF OpenType), 'true' (Apple TTF), 'typ1'
    final isTtf = b0 == 0x00 && b1 == 0x01 && b2 == 0x00 && b3 == 0x00;
    final isOtf = b0 == 0x4F && b1 == 0x54 && b2 == 0x54 && b3 == 0x4F;
    final isAppleTrue = b0 == 0x74 && b1 == 0x72 && b2 == 0x75 && b3 == 0x65;
    final isTyp1 = b0 == 0x74 && b1 == 0x79 && b2 == 0x70 && b3 == 0x31;
    return isTtf || isOtf || isAppleTrue || isTyp1;
  }

  /// 从手机本地选择 .ttf / .otf 字体文件，流式拷贝到私有目录并立即加载。
  /// 使用 FileType.any 规避部分 Android 厂商文件管理器对 .ttf/.otf MIME 置灰的问题。
  static Future<PickedFontResult?> pickCustomFont() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.any,
      withData: false,
      withReadStream: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.first;
    final rawName = file.name.trim();
    final lower = rawName.toLowerCase();
    final ext = lower.endsWith('.otf')
        ? '.otf'
        : (lower.endsWith('.ttf') ? '.ttf' : '');
    if (ext.isEmpty) {
      throw const FormatException('请选择 .ttf 或 .otf 格式的字体文件');
    }
    if (file.size > maxCustomFontBytes) {
      throw const FormatException('字体文件超过 32 MB，请选择更轻量的字体');
    }

    final dir = await getApplicationSupportDirectory();
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = File(
      '${dir.path}${Platform.pathSeparator}lizi_font_$stamp$ext',
    );

    if (file.path != null && file.path!.isNotEmpty) {
      await File(file.path!).copy(target.path);
    } else if (file.readStream != null) {
      final sink = target.openWrite();
      var total = 0;
      try {
        await for (final chunk in file.readStream!) {
          total += chunk.length;
          if (total > maxCustomFontBytes) {
            throw const FormatException('字体文件超过 32 MB，请选择更轻量的字体');
          }
          sink.add(chunk);
        }
        await sink.flush();
      } catch (_) {
        await sink.close();
        if (await target.exists()) await target.delete();
        rethrow;
      }
      await sink.close();
    } else if (file.bytes != null && file.bytes!.isNotEmpty) {
      await target.writeAsBytes(file.bytes!, flush: true);
    } else {
      return null;
    }

    final bytes = await target.readAsBytes();
    if (!hasValidFontHeader(bytes)) {
      if (await target.exists()) await target.delete();
      throw const FormatException('文件头校验失败，请选择标准的 TTF / OTF 字体');
    }

    await _cleanupOldFonts(dir, keepPath: target.path);
    final family = customFamilyForPath(target.path);
    await _loadOnce(family, () async {
      final loader = FontLoader(family)
        ..addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
      await loader.load();
    });

    final displayName = _prettyFontName(rawName);
    return PickedFontResult(
      path: target.path,
      name: displayName,
      family: family,
    );
  }

  static String _prettyFontName(String filename) {
    var s = filename.replaceAll(RegExp(r'\.(ttf|otf)$', caseSensitive: false), '');
    s = s.replaceAll(RegExp(r'[_-]+'), ' ').trim();
    if (s.isEmpty) return '本地字体';
    return s.length > 22 ? '${s.substring(0, 22)}…' : s;
  }

  static Future<void> _cleanupOldFonts(
    Directory dir, {
    required String keepPath,
  }) async {
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name.startsWith('lizi_font_') && entity.path != keepPath) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
