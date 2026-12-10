/// 从用户相册挑选二次元图片、拷贝至应用私有目录并提取莫奈主色。
///
/// 复用已安装的 `file_picker` 与 Flutter 内置 `ColorScheme.fromImageProvider`，
/// 无需额外原生插件或系统壁纸权限。
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

class PickedCoverResult {
  const PickedCoverResult({
    required this.path,
    required this.seedArgb,
  });

  final String path;
  final int seedArgb;
}

class CoverPaletteHelper {
  static const String defaultCoverAsset = 'assets/cover/default_cover.png';

  /// 打开系统文件/相册选择器选一张图片，持久化到应用目录，并提取莫奈种子色。
  /// 使用路径流式拷贝（withData: false）避免把整张高清原图一次性读入 Dart 堆内存。
  static Future<PickedCoverResult?> pickAndExtract() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: false,
      withReadStream: true,
    );
    if (picked == null || picked.files.isEmpty) return null;
    final file = picked.files.first;
    final dir = await getApplicationSupportDirectory();
    final ext = _safeExt(file.extension ?? file.name);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final target = File(
      '${dir.path}${Platform.pathSeparator}lizi_cover_$stamp$ext',
    );

    if (file.path != null && file.path!.isNotEmpty) {
      await File(file.path!).copy(target.path);
    } else if (file.readStream != null) {
      final sink = target.openWrite();
      try {
        await sink.addStream(file.readStream!);
        await sink.flush();
      } finally {
        await sink.close();
      }
    } else if (file.bytes != null && file.bytes!.isNotEmpty) {
      await target.writeAsBytes(file.bytes!, flush: true);
    } else {
      return null;
    }

    // 按首页顶部展示区比例做一次性无损观感预裁与缩放（宽 <= 960，高 <= 1120），
    // 将高像素竖图在显存中的 RGBA 纹理体积从 ~14 MB 降到 ~4 MB，画质肉眼完全一致。
    final optimized = await _optimizeTopCover(target, dir, stamp);

    // 清理过旧的自定义封面，避免缓存堆积
    await _cleanupOldCovers(dir, keepPath: optimized.path);

    final seed = await extractSeedFromFile(optimized);
    return PickedCoverResult(path: optimized.path, seedArgb: seed.toARGB32());
  }

  /// 一次性裁剪保留顶部展示区域并限制宽度 <= 960px，避免在 GPU 常驻超大竖图整张纹理。
  static Future<File> _optimizeTopCover(
    File rawFile,
    Directory dir,
    int stamp,
  ) async {
    ui.Codec? codec;
    ui.Image? srcImg;
    ui.Image? outImg;
    try {
      final bytes = await rawFile.readAsBytes();
      codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      srcImg = frame.image;
      final sw = srcImg.width;
      final sh = srcImg.height;
      const maxW = 960;
      const maxAspect = 1.18;
      if (sw <= maxW && sh <= (sw * maxAspect).round()) {
        return rawFile;
      }
      final targetW = sw > maxW ? maxW : sw;
      final scale = targetW / sw;
      final scaledH = (sh * scale).round();
      final maxH = (targetW * maxAspect).round();
      final targetH = scaledH > maxH ? maxH : scaledH;
      final cropSrcH = (targetH / scale).clamp(1.0, sh.toDouble());

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImageRect(
        srcImg,
        Rect.fromLTWH(0, 0, sw.toDouble(), cropSrcH),
        Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
        Paint()..filterQuality = FilterQuality.high,
      );
      final pic = recorder.endRecording();
      outImg = await pic.toImage(targetW, targetH);
      pic.dispose();
      final pngData = await outImg.toByteData(format: ui.ImageByteFormat.png);
      if (pngData == null) return rawFile;

      final croppedFile = File(
        '${dir.path}${Platform.pathSeparator}lizi_cover_${stamp}_opt.png',
      );
      await croppedFile.writeAsBytes(
        pngData.buffer.asUint8List(),
        flush: true,
      );
      if (rawFile.path != croppedFile.path && await rawFile.exists()) {
        try {
          await rawFile.delete();
        } catch (_) {}
      }
      return croppedFile;
    } catch (_) {
      return rawFile;
    } finally {
      outImg?.dispose();
      srcImg?.dispose();
      codec?.dispose();
    }
  }

  /// 从本地图片文件提取柔和、适合作莫奈全屏主色的种子色。
  static Future<Color> extractSeedFromFile(File file) async {
    final provider = ResizeImage(
      FileImage(file),
      width: 96,
      allowUpscaling: false,
    );
    return _extractSeedFromProvider(provider);
  }

  /// 从内置默认插画提取莫奈种子色。
  static Future<Color> extractSeedFromAsset(String assetPath) async {
    final provider = ResizeImage(
      AssetImage(assetPath),
      width: 96,
      allowUpscaling: false,
    );
    return _extractSeedFromProvider(provider);
  }

  static Future<Color> _extractSeedFromProvider(ImageProvider provider) async {
    try {
      final scheme = await ColorScheme.fromImageProvider(
        provider: provider,
        brightness: Brightness.light,
        dynamicSchemeVariant: DynamicSchemeVariant.tonalSpot,
      );
      return _softenMonetSeed(scheme.primary);
    } catch (_) {
      return const Color(0xFF4E7A69);
    } finally {
      // 取色结束后立刻驱逐临时缩放解码图，避免常驻 ImageCache
      try {
        await provider.evict();
      } catch (_) {}
    }
  }

  /// 防止过霓虹/过暗的图片把整屏染脏：温和校准饱和度与明度。
  static Color _softenMonetSeed(Color raw) {
    final hsl = HSLColor.fromColor(raw);
    final s = hsl.saturation.clamp(0.18, 0.56);
    final l = hsl.lightness.clamp(0.32, 0.52);
    return hsl.withSaturation(s).withLightness(l).toColor();
  }

  static String _safeExt(String raw) {
    final lower = raw.toLowerCase();
    for (final ext in const ['.png', '.jpg', '.jpeg', '.webp']) {
      if (lower.endsWith(ext) || lower == ext.substring(1)) return ext;
    }
    return '.img';
  }

  static Future<void> _cleanupOldCovers(
    Directory dir, {
    required String keepPath,
  }) async {
    try {
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        if (name.startsWith('lizi_cover_') && entity.path != keepPath) {
          try {
            await entity.delete();
          } catch (_) {}
        }
      }
    } catch (_) {}
  }
}
