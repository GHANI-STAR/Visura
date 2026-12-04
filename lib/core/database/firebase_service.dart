import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_servicec.dart';
import '../utils/image_helper.dart';

typedef JsonMap = Map<String, dynamic>;

class DatabaseService {
  static String get baseUrl => ApiService.baseUrl;

  static const Duration _requestTimeout = Duration(seconds: 20);

  static final ValueNotifier<bool> isServerConnected = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  static bool get isFirebaseReady => isServerConnected.value;

  static List<JsonMap> _membersList = [];
  static List<JsonMap> _booksList = [];
  static List<JsonMap> _visitorLogsList = [];
  static JsonMap _currentStats = {
    'total_pengunjung': '0',
    'buku_dipinjam': '0',
    'buku_lewat': '0',
    'buku_tenggat': '0',
    'tenggat': '0',
    'tunggakan_iuran': '0',
  };

  static final StreamController<JsonMap> _statsController =
      StreamController<JsonMap>.broadcast();
  static final StreamController<List<JsonMap>> _visitorLogsController =
      StreamController<List<JsonMap>>.broadcast();
  static final StreamController<List<JsonMap>> _membersController =
      StreamController<List<JsonMap>>.broadcast();
  static final StreamController<List<JsonMap>> _booksController =
      StreamController<List<JsonMap>>.broadcast();

  static Timer? _pollingTimer;

  static JsonMap _safeDecodeMap(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        return JsonMap.from(decoded);
      }
      return {'detail': 'Format respons server tidak valid (HTTP ${res.statusCode})'};
    } catch (_) {
      return {
        'detail':
            'Server mengembalikan respons non-JSON (HTTP ${res.statusCode})',
      };
    }
  }

  static void _ensurePolling() {
    _pollingTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      refreshAll();
    });
  }

  static Future<void> refreshAll() async {
    await Future.wait([
      fetchMembers(),
      fetchBooks(),
      fetchVisitorLogs(),
      fetchDashboardStats(),
    ]);
  }

  // ==========================================
  // 1. AUTENTIKASI ADMIN
  // ==========================================
  static Future<JsonMap> loginAdmin(String username, String password) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/admin/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username, 'password': password}),
        )
        .timeout(_requestTimeout);
    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) {
      isServerConnected.value = true;
      lastError.value = null;
      return data;
    }
    throw Exception(data['detail'] ?? 'Login gagal');
  }

  static Future<JsonMap> registerAdmin({
    required String username,
    required String email,
    required String nama,
    required String password,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/admin/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'username': username,
            'email': email,
            'nama': nama,
            'password': password,
          }),
        )
        .timeout(_requestTimeout);
    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) return data;
    throw Exception(data['detail'] ?? 'Registrasi gagal');
  }

  static Future<String> forgotPassword(String email) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/admin/forgot-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'email': email}),
        )
        .timeout(_requestTimeout);
    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) return data['message'].toString();
    throw Exception(data['detail'] ?? 'Gagal mengirim kode OTP');
  }

  static Future<String> resetPassword({
    required String email,
    required String resetCode,
    required String newPassword,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/admin/reset-password'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'email': email,
            'reset_code': resetCode,
            'new_password': newPassword,
          }),
        )
        .timeout(_requestTimeout);
    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) return data['message'].toString();
    throw Exception(data['detail'] ?? 'Reset password gagal');
  }

  // ==========================================
  // 2. STATISTIK DASHBOARD & VISITOR LOGS
  // ==========================================
  static Future<void> fetchDashboardStats() async {
    try {
      final res =
          await http.get(Uri.parse('$baseUrl/stats')).timeout(_requestTimeout);
      if (res.statusCode == 200) {
        _currentStats = JsonMap.from(jsonDecode(res.body));
        _statsController.add(JsonMap.from(_currentStats));
        isServerConnected.value = true;
        lastError.value = null;
      } else {
        isServerConnected.value = false;
        lastError.value = 'HTTP ${res.statusCode}';
      }
    } catch (e) {
      isServerConnected.value = false;
      lastError.value = e.toString();
      debugPrint('Error fetchDashboardStats: $e');
    }
  }

  static Stream<JsonMap> getDashboardStats() {
    _ensurePolling();
    Future.microtask(() {
      _statsController.add(JsonMap.from(_currentStats));
      fetchDashboardStats();
    });
    return _statsController.stream;
  }

  static Future<void> fetchVisitorLogs() async {
    try {
      final res = await http
          .get(Uri.parse('$baseUrl/visitor-logs'))
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body);
        _visitorLogsList = decoded.map((e) => JsonMap.from(e)).toList();
        _visitorLogsController.add(List<JsonMap>.from(_visitorLogsList));
        isServerConnected.value = true;
        lastError.value = null;
      } else {
        isServerConnected.value = false;
        lastError.value = 'HTTP ${res.statusCode}';
      }
    } catch (e) {
      isServerConnected.value = false;
      lastError.value = e.toString();
      debugPrint('Error fetchVisitorLogs: $e');
    }
  }

  static Stream<List<JsonMap>> getVisitorLogs() {
    _ensurePolling();
    Future.microtask(() {
      _visitorLogsController.add(List<JsonMap>.from(_visitorLogsList));
      fetchVisitorLogs();
    });
    return _visitorLogsController.stream;
  }

  static Future<String> recordVisitor(
    String nama,
    String npm, {
    String? foto,
  }) async {
    final encodedFoto = await ImageHelper.prepareImageForUpload(
      foto,
      maxDimension: 320,
      quality: 70,
    );
    final res = await http
        .post(
          Uri.parse('$baseUrl/scan-face'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'nama': nama,
            'npm': npm,
            'foto': encodedFoto,
          }),
        )
        .timeout(_requestTimeout);
    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) {
      isServerConnected.value = true;
      lastError.value = null;
      await fetchVisitorLogs();
      await fetchDashboardStats();
      return data['aksi']?.toString() ?? 'Mengunjungi';
    } else {
      throw Exception(data['detail'] ?? 'Gagal mencatat presensi');
    }
  }

  static bool isMemberInside(String npm) {
    final cleanNpm = npm.trim();
    for (var log in _visitorLogsList) {
      if (log['npm']?.toString().trim() == cleanNpm) {
        final aksi = log['aksi']?.toString().trim().toLowerCase() ?? '';
        return aksi == 'mengunjungi' || aksi == 'masuk';
      }
    }
    return false;
  }

  static int getActiveVisitorsCount() {
    return int.tryParse(_currentStats['total_pengunjung']?.toString() ?? '0') ??
        0;
  }

  // ==========================================
  // 3. MANAJEMEN ANGGOTA & LANGGANAN
  // ==========================================
  static Future<void> fetchMembers() async {
    try {
      final res =
          await http.get(Uri.parse('$baseUrl/members')).timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body);
        _membersList = decoded.map((e) => JsonMap.from(e)).toList();
        _membersController.add(List<JsonMap>.from(_membersList));
        isServerConnected.value = true;
        lastError.value = null;
      } else {
        isServerConnected.value = false;
        lastError.value = 'HTTP ${res.statusCode}';
      }
    } catch (e) {
      isServerConnected.value = false;
      lastError.value = e.toString();
      debugPrint('Error fetchMembers: $e');
    }
  }

  static Stream<List<JsonMap>> getMembers() {
    _ensurePolling();
    Future.microtask(() {
      _membersController.add(List<JsonMap>.from(_membersList));
      fetchMembers();
    });
    return _membersController.stream;
  }

  static Future<void> addMember(JsonMap data) async {
    final encodedFoto = await ImageHelper.prepareImageForUpload(
      data['foto']?.toString(),
      maxDimension: 320,
      quality: 70,
    );

    final payload = <String, dynamic>{
      'nama': data['nama'] ?? '',
      'npm': data['npm'] ?? '',
      'prodi': data['prodi'] ?? '',
      'tanggal_lahir': data['tanggal_lahir'] ?? '',
      'lunas': data['lunas'] ?? true,
      'nominal_bayar': data['nominal_bayar'] ?? 0,
      'foto': encodedFoto,
      'biometrik_terdaftar': data['biometrik_terdaftar'] ?? false,
      if (data['face_embedding'] != null)
        'face_embedding': data['face_embedding'],
      if (data['embedding'] != null) 'embedding': data['embedding'],
      if (data['embeddings'] != null) 'embeddings': data['embeddings'],
      'kekurangan_iuran': data['kekurangan_iuran'] ?? '0',
    };

    final res = await http
        .post(
          Uri.parse('$baseUrl/members'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchMembers();
      await fetchDashboardStats();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal menambah anggota');
    }
  }

  static Future<void> updateMember(String id, JsonMap data) async {
    final payload = JsonMap.from(data);
    if (payload.containsKey('foto')) {
      payload['foto'] = await ImageHelper.prepareImageForUpload(
        payload['foto']?.toString(),
        maxDimension: 320,
        quality: 70,
      );
    }

    final res = await http
        .put(
          Uri.parse('$baseUrl/members/$id'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchMembers();
      await fetchDashboardStats();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal memperbarui anggota');
    }
  }

  static Future<void> deleteMember(String id) async {
    final res = await http
        .delete(Uri.parse('$baseUrl/members/$id'))
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchMembers();
      await fetchDashboardStats();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal menghapus anggota');
    }
  }

  static Future<void> resetSemesterSubscriptions() async {
    final res = await http
        .post(Uri.parse('$baseUrl/members/reset-semester'))
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchMembers();
      await fetchDashboardStats();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal mereset tagihan semester');
    }
  }

  static Stream<List<JsonMap>> getUnpaidMembers() {
    return getMembers()
        .map((list) => list.where((m) => m['lunas'] == false).toList());
  }

  static Future<void> paySubscription(
    String id,
    String method, {
    int nominalBayar = 0,
  }) async {
    final res = await http
        .post(
          Uri.parse('$baseUrl/members/$id/renew'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'nominal_bayar': nominalBayar,
            'metode_pembayaran': method,
          }),
        )
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchMembers();
      await fetchDashboardStats();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal memperpanjang langganan');
    }
  }

  // ==========================================
  // 4. KATALOG BUKU & PEMINJAMAN
  // ==========================================
  static Future<void> fetchBooks() async {
    try {
      final res =
          await http.get(Uri.parse('$baseUrl/books')).timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body);
        _booksList = decoded.map((e) => JsonMap.from(e)).toList();
        _booksController.add(List<JsonMap>.from(_booksList));
        isServerConnected.value = true;
        lastError.value = null;
      } else {
        isServerConnected.value = false;
        lastError.value = 'HTTP ${res.statusCode}';
      }
    } catch (e) {
      isServerConnected.value = false;
      lastError.value = e.toString();
      debugPrint('Error fetchBooks: $e');
    }
  }

  static Stream<List<JsonMap>> getBooks() {
    _ensurePolling();
    Future.microtask(() {
      _booksController.add(List<JsonMap>.from(_booksList));
      fetchBooks();
    });
    return _booksController.stream;
  }

  static Future<void> addBook(JsonMap data) async {
    final payload = JsonMap.from(data);
    if (payload.containsKey('cover')) {
      payload['cover'] = await ImageHelper.prepareImageForUpload(
        payload['cover']?.toString(),
        maxDimension: 420,
        quality: 72,
      );
    }

    final res = await http
        .post(
          Uri.parse('$baseUrl/books'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchBooks();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal menambah buku');
    }
  }

  static Future<void> updateBook(String id, JsonMap data) async {
    final payload = JsonMap.from(data);
    if (payload.containsKey('cover')) {
      payload['cover'] = await ImageHelper.prepareImageForUpload(
        payload['cover']?.toString(),
        maxDimension: 420,
        quality: 72,
      );
    }

    final res = await http
        .put(
          Uri.parse('$baseUrl/books/$id'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchBooks();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal memperbarui buku');
    }
  }

  static Future<void> deleteBook(String id) async {
    final res = await http
        .delete(Uri.parse('$baseUrl/books/$id'))
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      await fetchBooks();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail'] ?? 'Gagal menghapus buku');
    }
  }

  static Future<String?> borrowBookToMember(
    String memberId,
    JsonMap bookData, {
    String? dueAt,
  }) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/members/$memberId/borrow'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'kode': bookData['kode'],
              'judul': bookData['judul'],
              if (dueAt != null) 'due_at': dueAt,
            }),
          )
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        await fetchMembers();
        await fetchDashboardStats();
        return null;
      } else {
        final err = _safeDecodeMap(res);
        return err['detail']?.toString() ?? 'Gagal meminjam buku';
      }
    } catch (e) {
      return 'Koneksi server gagal: $e';
    }
  }

  static Future<String?> returnBookFromMember(
    String memberId,
    String bookKode,
  ) async {
    try {
      final res = await http
          .post(
            Uri.parse('$baseUrl/members/$memberId/return/$bookKode'),
          )
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        await fetchMembers();
        await fetchDashboardStats();
        return null;
      } else {
        final err = _safeDecodeMap(res);
        return err['detail']?.toString() ?? 'Gagal mengembalikan buku';
      }
    } catch (e) {
      return 'Koneksi server gagal: $e';
    }
  }

  static int getoverdueCount() {
    return int.tryParse(_currentStats['buku_lewat']?.toString() ?? '0') ?? 0;
  }

  static JsonMap checkDueStatus(String? dueAtOrBorrowedAtStr) {
    if (dueAtOrBorrowedAtStr == null) return {'isOverdue': false, 'text': '-'};
    final targetDate = DateTime.tryParse(dueAtOrBorrowedAtStr);
    if (targetDate == null) return {'isOverdue': false, 'text': '-'};

    final now = DateTime.now();
    if (now.isAfter(targetDate)) {
      final diff = now.difference(targetDate);
      if (diff.inDays > 0) {
        return {'isOverdue': true, 'text': 'Terlambat (${diff.inDays} hari)'};
      } else if (diff.inHours > 0) {
        return {'isOverdue': true, 'text': 'Terlambat (${diff.inHours} jam)'};
      }
      return {'isOverdue': true, 'text': 'Terlambat (${diff.inMinutes} mnt)'};
    } else {
      final sisa = targetDate.difference(now);
      if (sisa.inDays > 0) {
        return {'isOverdue': false, 'text': 'Sisa ${sisa.inDays} hari'};
      }
      return {'isOverdue': false, 'text': 'Jatuh tempo hari ini'};
    }
  }

  static List<JsonMap> getBorrowersOfBook(String bookKode) {
    final List<JsonMap> list = [];
    for (var m in _membersList) {
      final bList = m['borrowed_books'] as List<dynamic>? ?? [];
      for (var b in bList) {
        if (b is Map && b['kode'] == bookKode) {
          list.add({
            'nama': m['nama'],
            'npm': m['npm'],
            'prodi': m['prodi'],
            'foto': m['foto'],
            'status_tenggat': b['status_tenggat'] ?? '-',
            'isOverdue': b['isOverdue'] ?? false,
          });
        }
      }
    }
    return list;
  }
}

class AppNotification {
  static final ValueNotifier<bool> isVisible = ValueNotifier<bool>(false);
  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason>?
      _activeController;

  static void show(
    BuildContext context,
    String message, {
    Color backgroundColor = const Color(0xFF145E53),
    Duration duration = const Duration(seconds: 3),
  }) {
    _activeController = null;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();

    isVisible.value = true;

    final controller = messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: backgroundColor,
        duration: duration,
      ),
    );
    _activeController = controller;

    controller.closed.then((_) {
      if (_activeController == controller) {
        isVisible.value = false;
        _activeController = null;
      }
    });
  }
}
