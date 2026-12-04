import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

class ApiService {
  static const String defaultBaseUrl = String.fromEnvironment(
    'VISURA_API_URL',
    defaultValue: 'https://visura-production.up.railway.app',
  );

  static const String _configFileName = 'visura_server_url.txt';

  static String _baseUrl = normalizeUrl(defaultBaseUrl);
  static String get baseUrl => _baseUrl;

  static final ValueNotifier<String> baseUrlNotifier =
      ValueNotifier<String>(_baseUrl);

  static bool get isLocalhost =>
      _baseUrl.contains('127.0.0.1') || _baseUrl.contains('localhost');

  static String normalizeUrl(String raw) {
    var url = raw.trim();
    if (url.isEmpty) return '';
    if (!url.startsWith('http://') && !url.startsWith('https://')) {
      url = 'https://$url';
    }
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    return url;
  }

  static bool isValidUrl(String raw) {
    final normalized = normalizeUrl(raw);
    if (normalized.isEmpty) return false;
    final uri = Uri.tryParse(normalized);
    if (uri == null) return false;
    return (uri.scheme == 'http' || uri.scheme == 'https') &&
        uri.host.isNotEmpty;
  }

  static Future<File?> _getConfigFile() async {
    if (kIsWeb) return null;
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_configFileName');
  }

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      final file = await _getConfigFile();
      if (file != null && await file.exists()) {
        final saved = (await file.readAsString()).trim();
        if (isValidUrl(saved)) {
          final savedNorm = normalizeUrl(saved);
          final savedIsLocal = savedNorm.contains('127.0.0.1') ||
              savedNorm.contains('localhost');
          final defaultIsLocal = defaultBaseUrl.contains('127.0.0.1') ||
              defaultBaseUrl.contains('localhost');
          if (!(savedIsLocal && !defaultIsLocal)) {
            _baseUrl = savedNorm;
            baseUrlNotifier.value = _baseUrl;
          }
        }
      }
    } catch (e) {
      debugPrint('Gagal membaca konfigurasi server: $e');
    }
  }

  static Future<void> setBaseUrl(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    if (!isValidUrl(normalized)) {
      throw const FormatException(
        'URL server tidak valid. Gunakan format https://nama-app.onrender.com',
      );
    }
    _baseUrl = normalized;
    baseUrlNotifier.value = normalized;

    if (!kIsWeb) {
      try {
        final file = await _getConfigFile();
        if (file != null) {
          await file.writeAsString(normalized);
        }
      } catch (e) {
        debugPrint('Gagal menyimpan konfigurasi server: $e');
      }
    }
  }

  static Future<void> resetBaseUrl() async {
    _baseUrl = normalizeUrl(defaultBaseUrl);
    baseUrlNotifier.value = _baseUrl;

    if (!kIsWeb) {
      try {
        final file = await _getConfigFile();
        if (file != null && await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint('Gagal mereset konfigurasi server: $e');
      }
    }
  }

  static Future<Map<String, dynamic>> testConnection(String rawUrl) async {
    final normalized = normalizeUrl(rawUrl);
    if (!isValidUrl(normalized)) {
      return {
        'ok': false,
        'url': normalized,
        'message':
            'Format URL tidak valid. Contoh: https://visura-api.onrender.com',
      };
    }

    try {
      var res = await http
          .get(Uri.parse('$normalized/health'))
          .timeout(const Duration(seconds: 25));

      if (res.statusCode == 404) {
        res = await http
            .get(Uri.parse('$normalized/stats'))
            .timeout(const Duration(seconds: 25));
      }

      if (res.statusCode == 200) {
        return {
          'ok': true,
          'url': normalized,
          'message': 'Terhubung ke server & database Firestore!',
        };
      }
      return {
        'ok': false,
        'url': normalized,
        'message': 'Server merespons status HTTP ${res.statusCode}.',
      };
    } on TimeoutException {
      return {
        'ok': false,
        'url': normalized,
        'message':
            'Waktu habis (timeout). Jika server baru bangun dari sleep, coba tes sekali lagi.',
      };
    } catch (e) {
      return {
        'ok': false,
        'url': normalized,
        'message': 'Gagal terhubung: $e',
      };
    }
  }
}
