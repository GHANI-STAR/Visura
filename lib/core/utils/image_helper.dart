import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;

class ImageHelper {
  static final Map<String, Uint8List> _memoryCache = {};

  static Future<String> prepareImageForUpload(
    String? source, {
    int maxDimension = 320,
    int quality = 70,
  }) async {
    if (source == null) return '';
    final trimmed = source.trim();
    if (trimmed.isEmpty) return '';

    if (trimmed.startsWith('http://') ||
        trimmed.startsWith('https://') ||
        trimmed.startsWith('data:image/')) {
      return trimmed;
    }

    if (kIsWeb) return trimmed;

    try {
      final file = File(trimmed);
      if (!await file.exists()) return '';

      final bytes = await file.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) return '';

      final upright = img.bakeOrientation(decoded);
      final maxSide = max(upright.width, upright.height);

      final img.Image resized;
      if (maxSide > maxDimension) {
        final scale = maxDimension / maxSide;
        resized = img.copyResize(
          upright,
          width: max(1, (upright.width * scale).round()),
          height: max(1, (upright.height * scale).round()),
          interpolation: img.Interpolation.average,
        );
      } else {
        resized = upright;
      }

      final jpg = img.encodeJpg(resized, quality: quality);
      return 'data:image/jpeg;base64,${base64Encode(jpg)}';
    } catch (e) {
      debugPrint('Gagal memproses gambar untuk upload: $e');
      return '';
    }
  }

  static ImageProvider? imageProvider(String? source) {
    if (source == null) return null;
    final trimmed = source.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('data:image')) {
      final cached = _memoryCache[trimmed];
      if (cached != null) return MemoryImage(cached);

      final commaIdx = trimmed.indexOf(',');
      if (commaIdx == -1 || commaIdx >= trimmed.length - 1) return null;

      try {
        final bytes = base64Decode(trimmed.substring(commaIdx + 1));
        if (bytes.isEmpty) return null;
        if (_memoryCache.length >= 150) {
          _memoryCache.remove(_memoryCache.keys.first);
        }
        _memoryCache[trimmed] = bytes;
        return MemoryImage(bytes);
      } catch (e) {
        debugPrint('Gagal decode gambar base64: $e');
        return null;
      }
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return NetworkImage(trimmed);
    }

    if (kIsWeb) {
      return NetworkImage(trimmed);
    }

    final file = File(trimmed);
    if (file.existsSync()) {
      return FileImage(file);
    }
    return null;
  }

  static Widget buildImage(
    String? source, {
    BoxFit fit = BoxFit.cover,
    required Widget fallback,
    double? width,
    double? height,
  }) {
    final provider = imageProvider(source);
    if (provider == null) return fallback;

    return Image(
      image: provider,
      fit: fit,
      width: width,
      height: height,
      errorBuilder: (_, __, ___) => fallback,
    );
  }
}
