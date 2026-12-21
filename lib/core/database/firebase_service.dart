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
  static const Duration _autoFetchCooldown = Duration(seconds: 3);

  /// Batas waktu peminjaman sementara: 2 menit (120 detik).
  static const int borrowDueSeconds = 120;

  /// Besaran iuran perpustakaan per semester.
  static const int subscriptionFeeAmount = 2000;

  /// Besaran denda keterlambatan per menit (mulai dihitung saat melewati tenggat).
  static const int finePerMinuteAmount = 2000;

  static final ValueNotifier<bool> isServerConnected = ValueNotifier<bool>(false);
  static final ValueNotifier<String?> lastError = ValueNotifier<String?>(null);

  static bool get isFirebaseReady => isServerConnected.value;

  static bool _inMemoryOnly = false;
  static final http.Client _defaultClient = http.Client();

  @visibleForTesting
  static http.Client? httpClientOverride;

  static http.Client get _http => httpClientOverride ?? _defaultClient;

  static int _idCounter = 0;

  static String _generateId(String prefix) {
    _idCounter++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
  }

  static List<JsonMap> _membersList = [];
  static List<JsonMap> _booksList = [];
  static List<JsonMap> _visitorLogsList = [];
  static List<JsonMap> _adminsList = [];
  static List<JsonMap> _paymentHistoryList = [];
  static final Set<String> _activeInsideNPMs = {};

  static JsonMap _currentStats = {
    'total_pengunjung': '0',
    'buku_dipinjam': '0',
    'buku_lewat': '0',
    'buku_tenggat': '0',
    'tenggat': '0',
    'tunggakan_iuran': '0',
    'total_denda_aktif': '0',
  };

  static Timer? _pollingTimer;
  static Timer? _statsTimer;

  static DateTime? _lastMembersFetch;
  static DateTime? _lastBooksFetch;
  static DateTime? _lastLogsFetch;
  static DateTime? _lastStatsFetch;
  static DateTime? _lastAdminsFetch;
  static DateTime? _lastPaymentsFetch;

  static Future<void>? _membersInFlight;
  static Future<void>? _booksInFlight;
  static Future<void>? _logsInFlight;
  static Future<void>? _statsInFlight;
  static Future<void>? _adminsInFlight;
  static Future<void>? _paymentsInFlight;

  static final StreamController<JsonMap> _statsController =
      StreamController<JsonMap>.broadcast(
    onListen: () {
      _statsTimer ??= Timer.periodic(
        const Duration(seconds: 1),
        (_) => _updateStats(),
      );
      Future.microtask(() => _updateStats());
    },
    onCancel: () {
      _statsTimer?.cancel();
      _statsTimer = null;
    },
  );

  static final StreamController<List<JsonMap>> _visitorLogsController =
      StreamController<List<JsonMap>>.broadcast();
  static final StreamController<List<JsonMap>> _membersController =
      StreamController<List<JsonMap>>.broadcast();
  static final StreamController<List<JsonMap>> _booksController =
      StreamController<List<JsonMap>>.broadcast();
  static final StreamController<List<JsonMap>> _adminsController =
      StreamController<List<JsonMap>>.broadcast();
  static final StreamController<List<JsonMap>> _paymentHistoryController =
      StreamController<List<JsonMap>>.broadcast();

  static JsonMap _safeDecodeMap(http.Response res) {
    try {
      final decoded = jsonDecode(res.body);
      if (decoded is Map) {
        return JsonMap.from(decoded);
      }
      return {
        'detail': 'Format respons server tidak valid (HTTP ${res.statusCode})',
      };
    } catch (_) {
      return {
        'detail':
            'Server mengembalikan respons non-JSON (HTTP ${res.statusCode})',
      };
    }
  }

  static void _markConnected() {
    isServerConnected.value = true;
    lastError.value = null;
  }

  static void _markError(Object err) {
    isServerConnected.value = false;
    lastError.value = err.toString();
  }

  static void _ensurePolling() {
    if (_inMemoryOnly) return;
    _pollingTimer ??= Timer.periodic(const Duration(seconds: 5), (_) {
      refreshAll();
    });
  }

  static bool _shouldAutoFetch(DateTime? lastFetch) {
    if (_inMemoryOnly) return false;
    if (lastFetch == null) return true;
    return DateTime.now().difference(lastFetch) >= _autoFetchCooldown;
  }

  static void _emitMembers() {
    if (!_membersController.isClosed) {
      _membersController.add(List<JsonMap>.from(_membersList));
    }
  }

  static void _emitBooks() {
    if (!_booksController.isClosed) {
      _booksController.add(List<JsonMap>.from(_booksList));
    }
  }

  static void _emitVisitorLogs() {
    if (!_visitorLogsController.isClosed) {
      _visitorLogsController.add(List<JsonMap>.from(_visitorLogsList));
    }
  }

  static void _emitAdmins() {
    if (!_adminsController.isClosed) {
      _adminsController.add(List<JsonMap>.from(_adminsList));
    }
  }

  static void _emitPaymentHistory() {
    if (!_paymentHistoryController.isClosed) {
      _paymentHistoryController.add(List<JsonMap>.from(_paymentHistoryList));
    }
  }

  static Future<void> refreshAll() async {
    if (_inMemoryOnly) {
      _emitMembers();
      _emitBooks();
      _emitVisitorLogs();
      _emitAdmins();
      _emitPaymentHistory();
      _updateStats();
      return;
    }

    await Future.wait([
      fetchMembers(),
      fetchBooks(),
      fetchVisitorLogs(),
      fetchDashboardStats(),
      fetchAdmins(),
      fetchPaymentHistory(),
    ]);
  }

  /// Memformat nominal Rupiah dengan pemisah ribuan titik (contoh: 2000 -> "2.000").
  static String formatRupiah(int amount) {
    final isNegative = amount < 0;
    final digits = amount.abs().toString();
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(digits[i]);
    }
    return isNegative ? '-$buffer' : buffer.toString();
  }

  /// Mengonversi string nominal seperti "2,000" atau "2.000,00" menjadi integer Rupiah.
  static int parseRupiahAmount(dynamic raw, {int fallback = 0}) {
    if (raw == null) return fallback;
    if (raw is int) return raw;
    if (raw is num) return raw.round();
    var text = raw.toString().trim();
    if (text.isEmpty || text == '0') return 0;
    if (text.contains(',')) {
      final parts = text.split(',');
      // Bagian ",00" di belakang menandakan desimal sen pada format Indonesia.
      if (parts.length == 2 && parts[1].length == 2 && parts[0].contains('.')) {
        text = parts[0];
      }
    }
    final digitsOnly = text.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digitsOnly) ?? fallback;
  }

  /// Mengembalikan true apabila mahasiswa telah melunasi iuran perpustakaan.
  static bool isMemberSubscriptionPaid(Map<String, dynamic> member) {
    if (member['lunas'] != true) return false;
    final remaining = parseRupiahAmount(member['kekurangan_iuran'], fallback: 0);
    return remaining <= 0;
  }

  static bool isMemberInside(String npm) {
    final cleanNpm = npm.trim();
    if (cleanNpm.isEmpty) return false;

    for (final log in _visitorLogsList) {
      if (log['npm']?.toString().trim() == cleanNpm) {
        final aksi = log['aksi']?.toString().trim().toLowerCase() ?? '';
        return aksi == 'mengunjungi' || aksi == 'masuk';
      }
    }

    for (final m in _membersList) {
      if (m['npm']?.toString().trim() == cleanNpm) {
        return m['is_inside'] == true;
      }
    }

    return _activeInsideNPMs.contains(cleanNpm);
  }

  static int getActiveVisitorsCount() {
    final Set<String> insideNPMs = {};
    final Set<String> evaluatedNPMs = {};

    for (final log in _visitorLogsList) {
      final npm = log['npm']?.toString().trim() ?? '';
      if (npm.isEmpty || evaluatedNPMs.contains(npm)) continue;

      evaluatedNPMs.add(npm);
      final aksi = log['aksi']?.toString().trim().toLowerCase() ?? '';
      if (aksi == 'mengunjungi' || aksi == 'masuk') {
        insideNPMs.add(npm);
      }
    }

    for (final m in _membersList) {
      final npm = m['npm']?.toString().trim() ?? '';
      if (npm.isEmpty || evaluatedNPMs.contains(npm)) continue;
      if (m['is_inside'] == true) {
        insideNPMs.add(npm);
      }
    }

    if (insideNPMs.isNotEmpty || _visitorLogsList.isNotEmpty || _membersList.isNotEmpty) {
      return insideNPMs.length;
    }
    return int.tryParse(_currentStats['total_pengunjung']?.toString() ?? '0') ??
        0;
  }

  // ==========================================
  // 1. AUTENTIKASI & BIOMETRIK ADMIN
  // ==========================================
  static Future<void> fetchAdmins() {
    if (_inMemoryOnly) {
      _emitAdmins();
      return Future.value();
    }
    return _adminsInFlight ??= _doFetchAdmins().whenComplete(() {
      _adminsInFlight = null;
    });
  }

  static Future<void> _doFetchAdmins() async {
    try {
      final res =
          await _http.get(Uri.parse('$baseUrl/admins')).timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body) as List<dynamic>;
        _adminsList = decoded.map((e) => JsonMap.from(e as Map)).toList();
        _lastAdminsFetch = DateTime.now();
        _emitAdmins();
        _markConnected();
      } else {
        _markError('HTTP ${res.statusCode}');
      }
    } catch (e) {
      _markError(e);
      debugPrint('Error fetchAdmins: $e');
    }
  }

  static Stream<List<JsonMap>> getAdmins() {
    _ensurePolling();
    Future.microtask(() {
      _emitAdmins();
      if (_shouldAutoFetch(_lastAdminsFetch)) {
        fetchAdmins();
      }
    });
    return _adminsController.stream;
  }

  static Future<JsonMap> addAdmin({
    required String nama,
    required String password,
    required List<double> faceEmbedding,
    String foto = '',
    List<List<double>>? embeddings,
  }) async {
    final cleanName = nama.trim();
    final cleanPassword = password.trim();

    if (_inMemoryOnly) {
      final admin = <String, dynamic>{
        'id': _generateId('adm'),
        'username': cleanName,
        'nama': cleanName,
        'foto': foto,
        'password': cleanPassword,
        'face_embedding': faceEmbedding,
        'embedding': faceEmbedding,
        if (embeddings != null) 'embeddings': embeddings,
        'biometrik_terdaftar': faceEmbedding.isNotEmpty,
      };
      _adminsList.insert(0, admin);
      _emitAdmins();
      return admin;
    }

    final encodedFoto = await ImageHelper.prepareImageForUpload(
      foto,
      maxDimension: 320,
      quality: 70,
    );

    final cleanMulti = (embeddings ?? const <List<double>>[])
        .where((vec) => vec.isNotEmpty)
        .toList();

    final body = <String, dynamic>{
      'username': cleanName,
      'foto': encodedFoto,
      'password': cleanPassword,
      'password_switch': cleanPassword.isNotEmpty && cleanPassword != 'admin123',
      if (faceEmbedding.isNotEmpty) 'face_embedding': faceEmbedding,
      if (faceEmbedding.isNotEmpty) 'embedding': faceEmbedding,
      if (cleanMulti.isNotEmpty) 'embeddings': cleanMulti,
    };

    final res = await _http
        .post(
          Uri.parse('$baseUrl/admin/register'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(body),
        )
        .timeout(_requestTimeout);

    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) {
      _markConnected();
      await fetchAdmins();
      return data;
    }
    throw Exception(data['detail']?.toString() ?? 'Gagal mendaftarkan admin');
  }

  static Future<JsonMap?> verifyAdminPassword(String password) async {
    final cleanPassword = password.trim();
    if (cleanPassword.isEmpty) {
      throw Exception('Password admin wajib diisi!');
    }

    if (_inMemoryOnly) {
      if (_adminsList.isEmpty &&
          (cleanPassword == '123' || cleanPassword == 'admin123')) {
        return {
          'id': 'default',
          'username': 'Admin',
          'nama': 'Admin',
          'foto': '',
          'is_default_password': true,
        };
      }
      for (final admin in _adminsList) {
        if (admin['password']?.toString() == cleanPassword) {
          return JsonMap.from(admin);
        }
      }
      return null;
    }

    final http.Response res;
    try {
      res = await _http
          .post(
            Uri.parse('$baseUrl/admin/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'password': cleanPassword}),
          )
          .timeout(_requestTimeout);
    } on TimeoutException {
      _markError('Timeout');
      throw Exception(
        'Waktu habis saat menghubungi server. Pastikan server aktif lalu coba lagi.',
      );
    } catch (e) {
      _markError(e);
      throw Exception('Gagal menghubungi server: $e');
    }

    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) {
      _markConnected();
      final rawAdmin = data['admin'];
      if (rawAdmin is Map) {
        return JsonMap.from(rawAdmin);
      }
      return data;
    }
    if (res.statusCode == 401) {
      _markConnected();
      return null;
    }
    if (res.statusCode < 500) {
      _markConnected();
    } else {
      _markError('HTTP ${res.statusCode}');
    }
    throw Exception(
      data['detail']?.toString() ??
          'Login admin gagal (HTTP ${res.statusCode})',
    );
  }

  static Future<JsonMap> loginAdminByFace({
    String? adminId,
    List<double>? embedding,
  }) async {
    final res = await _http
        .post(
          Uri.parse('$baseUrl/admin/login-face'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            if (adminId != null && adminId.isNotEmpty) 'admin_id': adminId,
            if (embedding != null && embedding.isNotEmpty)
              'embedding': embedding,
          }),
        )
        .timeout(_requestTimeout);
    final data = _safeDecodeMap(res);
    if (res.statusCode == 200) {
      _markConnected();
      return data;
    }
    throw Exception(data['detail']?.toString() ?? 'Login wajah admin gagal');
  }

  // ==========================================
  // 2. STATISTIK DASHBOARD & VISITOR LOGS
  // ==========================================
  static Future<void> fetchDashboardStats() {
    if (_inMemoryOnly) {
      _updateStats();
      return Future.value();
    }
    return _statsInFlight ??= _doFetchDashboardStats().whenComplete(() {
      _statsInFlight = null;
    });
  }

  static Future<void> _doFetchDashboardStats() async {
    try {
      final res =
          await _http.get(Uri.parse('$baseUrl/stats')).timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final decoded = JsonMap.from(jsonDecode(res.body) as Map);
        _currentStats = {
          ..._currentStats,
          ...decoded,
        };
        _lastStatsFetch = DateTime.now();
        _markConnected();
        _updateStats();
      } else {
        _markError('HTTP ${res.statusCode}');
      }
    } catch (e) {
      _markError(e);
      debugPrint('Error fetchDashboardStats: $e');
    }
  }

  static void _updateStats({DateTime? now}) {
    if (_inMemoryOnly || _membersList.isNotEmpty) {
      int totalBorrowed = 0;
      int totalDenda = 0;
      int totalTunggakan = 0;

      for (final member in _membersList) {
        final list =
            (member['borrowed_books'] ?? member['borrowed books']) as List? ??
                [];
        totalBorrowed += list.length;

        final billing = getMemberBillingSummary(member, now: now);
        if (billing['hasAnyDue'] == true) {
          totalTunggakan++;
        }
        totalDenda += billing['totalFineAmount'] as int? ?? 0;
      }

      final overdueCountStr = getoverdueCount(now: now).toString();

      _currentStats['buku_dipinjam'] = totalBorrowed.toString();
      _currentStats['buku_lewat'] = overdueCountStr;
      _currentStats['buku_tenggat'] = overdueCountStr;
      _currentStats['tenggat'] = overdueCountStr;
      _currentStats['tunggakan_iuran'] = totalTunggakan.toString();
      _currentStats['total_denda_aktif'] = totalDenda.toString();
      _currentStats['total_pengunjung'] = getActiveVisitorsCount().toString();
    }

    if (!_statsController.isClosed) {
      _statsController.add(Map<String, dynamic>.from(_currentStats));
    }
  }

  static Stream<Map<String, dynamic>> getDashboardStats() {
    _ensurePolling();
    Future.microtask(() {
      _updateStats();
      if (_shouldAutoFetch(_lastStatsFetch)) {
        fetchDashboardStats();
      }
    });
    return _statsController.stream;
  }

  static Future<void> fetchVisitorLogs() {
    if (_inMemoryOnly) {
      _emitVisitorLogs();
      return Future.value();
    }
    return _logsInFlight ??= _doFetchVisitorLogs().whenComplete(() {
      _logsInFlight = null;
    });
  }

  static Future<void> _doFetchVisitorLogs() async {
    try {
      final res = await _http
          .get(Uri.parse('$baseUrl/visitor-logs'))
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body) as List<dynamic>;
        _visitorLogsList = decoded.map((e) => JsonMap.from(e as Map)).toList();
        _lastLogsFetch = DateTime.now();
        _emitVisitorLogs();
        _markConnected();
        _updateStats();
      } else {
        _markError('HTTP ${res.statusCode}');
      }
    } catch (e) {
      _markError(e);
      debugPrint('Error fetchVisitorLogs: $e');
    }
  }

  static Stream<List<Map<String, dynamic>>> getVisitorLogs() {
    _ensurePolling();
    Future.microtask(() {
      _emitVisitorLogs();
      if (_shouldAutoFetch(_lastLogsFetch)) {
        fetchVisitorLogs();
      }
    });
    return _visitorLogsController.stream;
  }

  static Future<String> recordVisitor(
    String nama,
    String npm, {
    String? foto,
  }) async {
    if (_inMemoryOnly) {
      final now = DateTime.now();
      final timeStr =
          '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
      final bool isInside = _activeInsideNPMs.contains(npm);
      final String aksi = isInside ? 'Keluar' : 'Mengunjungi';

      if (isInside) {
        _activeInsideNPMs.remove(npm);
      } else {
        _activeInsideNPMs.add(npm);
      }

      String memberPhoto = foto ?? '';
      if (memberPhoto.isEmpty) {
        final found = _membersList.firstWhere(
          (m) => m['npm'].toString().trim() == npm.trim(),
          orElse: () => {},
        );
        memberPhoto = found['foto']?.toString() ?? '';
      }

      final newLog = {
        'aksi': aksi,
        'user': '${nama}_$npm',
        'nama': nama,
        'npm': npm,
        'foto': memberPhoto,
        'waktu': timeStr,
      };

      _visitorLogsList.insert(0, newLog);
      _emitVisitorLogs();
      _updateStats();
      return aksi;
    }

    final encodedFoto = await ImageHelper.prepareImageForUpload(
      foto,
      maxDimension: 320,
      quality: 70,
    );
    final res = await _http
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
      _markConnected();
      await Future.wait([
        fetchVisitorLogs(),
        fetchMembers(),
        fetchDashboardStats(),
      ]);
      return data['aksi']?.toString() ?? 'Mengunjungi';
    }
    throw Exception(data['detail']?.toString() ?? 'Gagal mencatat presensi');
  }

  // ==========================================
  // 3. MANAJEMEN ANGGOTA & LANGGANAN
  // ==========================================
  static Future<void> fetchMembers() {
    if (_inMemoryOnly) {
      _emitMembers();
      return Future.value();
    }
    return _membersInFlight ??= _doFetchMembers().whenComplete(() {
      _membersInFlight = null;
    });
  }

  static Future<void> _doFetchMembers() async {
    try {
      final res = await _http
          .get(Uri.parse('$baseUrl/members'))
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body) as List<dynamic>;
        _membersList = decoded.map((e) => JsonMap.from(e as Map)).toList();
        _lastMembersFetch = DateTime.now();
        _emitMembers();
        _markConnected();
        _updateStats();
      } else {
        _markError('HTTP ${res.statusCode}');
      }
    } catch (e) {
      _markError(e);
      debugPrint('Error fetchMembers: $e');
    }
  }

  static Stream<List<Map<String, dynamic>>> getMembers() {
    _ensurePolling();
    Future.microtask(() {
      _emitMembers();
      if (_shouldAutoFetch(_lastMembersFetch)) {
        fetchMembers();
      }
    });
    return _membersController.stream;
  }

  static Future<void> addMember(Map<String, dynamic> data) async {
    if (_inMemoryOnly) {
      final newMember = {
        ...data,
        'id': _generateId('mem'),
        'lunas': false,
        'kekurangan_iuran': '2,000',
        'tagihan': '2.000,00',
        'borrowed_books': <Map<String, dynamic>>[],
        'unpaid_fines': <Map<String, dynamic>>[],
      };
      _membersList.insert(0, newMember);
      _emitMembers();
      _updateStats();
      return;
    }

    final encodedFoto = await ImageHelper.prepareImageForUpload(
      data['foto']?.toString(),
      maxDimension: 320,
      quality: 70,
    );
    final bool isLunas = data['lunas'] == true;

    final payload = <String, dynamic>{
      'nama': data['nama'] ?? '',
      'npm': data['npm'] ?? '',
      'prodi': data['prodi'] ?? '-',
      'tanggal_lahir': data['tanggal_lahir'] ?? '-',
      'lunas': isLunas,
      'nominal_bayar': data['nominal_bayar'] ?? 0,
      'foto': encodedFoto,
      'biometrik_terdaftar': data['biometrik_terdaftar'] ?? false,
      if (data['face_embedding'] != null)
        'face_embedding': data['face_embedding'],
      if (data['embedding'] != null) 'embedding': data['embedding'],
      if (data['embeddings'] != null) 'embeddings': data['embeddings'],
      'kekurangan_iuran':
          isLunas ? '0' : (data['kekurangan_iuran'] ?? '2.000,00'),
      'tagihan': isLunas ? '0' : (data['tagihan'] ?? '2.000,00'),
      'borrowed_books': data['borrowed_books'] ?? <Map<String, dynamic>>[],
      'unpaid_fines': data['unpaid_fines'] ?? <Map<String, dynamic>>[],
    };

    final res = await _http
        .post(
          Uri.parse('$baseUrl/members'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);

    if (res.statusCode == 200) {
      _markConnected();
      await Future.wait([fetchMembers(), fetchDashboardStats()]);
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail']?.toString() ?? 'Gagal menambah anggota');
    }
  }

  static Future<void> updateMember(String id, Map<String, dynamic> data) async {
    if (_inMemoryOnly) {
      final index = _membersList.indexWhere((m) => m['id'] == id);
      if (index != -1) {
        _membersList[index] = {..._membersList[index], ...data};
        _emitMembers();
        _updateStats();
      }
      return;
    }

    final payload = JsonMap.from(data);
    if (payload.containsKey('foto')) {
      payload['foto'] = await ImageHelper.prepareImageForUpload(
        payload['foto']?.toString(),
        maxDimension: 320,
        quality: 70,
      );
    }
    if (payload['face_embedding'] == null) payload.remove('face_embedding');
    if (payload['embedding'] == null) payload.remove('embedding');
    if (payload['embeddings'] == null) payload.remove('embeddings');

    final res = await _http
        .put(
          Uri.parse('$baseUrl/members/$id'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);

    if (res.statusCode == 200) {
      _markConnected();
      await Future.wait([fetchMembers(), fetchDashboardStats()]);
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail']?.toString() ?? 'Gagal memperbarui anggota');
    }
  }

  static Future<void> deleteMember(String id) async {
    if (_inMemoryOnly) {
      _membersList.removeWhere((m) => m['id'] == id);
      _emitMembers();
      _updateStats();
      return;
    }

    final res = await _http
        .delete(Uri.parse('$baseUrl/members/$id'))
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      _markConnected();
      await Future.wait([fetchMembers(), fetchDashboardStats()]);
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail']?.toString() ?? 'Gagal menghapus anggota');
    }
  }

  static Future<void> resetSemesterSubscriptions() async {
    if (_inMemoryOnly) {
      for (var i = 0; i < _membersList.length; i++) {
        _membersList[i] = {
          ..._membersList[i],
          'lunas': false,
          'kekurangan_iuran': '2,000',
          'tagihan': '2.000,00',
        };
      }
      _emitMembers();
      _updateStats();
      return;
    }

    final res = await _http
        .post(Uri.parse('$baseUrl/members/reset-semester'))
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      _markConnected();
      await Future.wait([fetchMembers(), fetchDashboardStats()]);
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(
        err['detail']?.toString() ?? 'Gagal mereset tagihan semester',
      );
    }
  }

  static Stream<List<Map<String, dynamic>>> getUnpaidMembers() {
    return getMembers().map(
      (list) => list.where((m) => !isMemberSubscriptionPaid(m)).toList(),
    );
  }

  /// Mengalirkan daftar mahasiswa yang memiliki tagihan iuran atau denda keterlambatan.
  static Stream<List<Map<String, dynamic>>> getBillingMembers() {
    return getMembers().map(
      (list) => list.where((m) => hasUnpaidBilling(m)).toList(),
    );
  }

  static Future<void> paySubscription(String id, String method) async {
    await payMemberObligations(
      id,
      method,
      paySubscriptionFee: true,
      payBookFines: false,
    );
  }

  // ==========================================
  // 4. PEMBAYARAN & RIWAYAT
  // ==========================================
  static String _resolveMemberProdi(String? memberId, String? npm) {
    for (final m in _membersList) {
      if ((memberId != null && m['id']?.toString() == memberId) ||
          (npm != null && m['npm']?.toString() == npm)) {
        final p = m['prodi']?.toString().trim() ?? '';
        if (p.isNotEmpty) return p;
      }
    }
    return '-';
  }

  static JsonMap _normalizePaymentRecord(JsonMap raw) {
    final normalized = JsonMap.from(raw);
    final rawItems = raw['items'];
    final List<String> itemLabels = [];
    if (rawItems is List) {
      for (final entry in rawItems) {
        if (entry is String && entry.trim().isNotEmpty) {
          itemLabels.add(entry.trim());
        } else if (entry is Map) {
          final judul = entry['judul']?.toString().trim() ?? 'Buku';
          itemLabels.add('Denda "$judul"');
        } else if (entry != null) {
          itemLabels.add(entry.toString());
        }
      }
    }
    if (itemLabels.isEmpty) {
      final ket = raw['keterangan']?.toString().trim() ?? '';
      if (ket.isNotEmpty) {
        itemLabels.add(ket);
      } else if (raw['jenis']?.toString().toLowerCase() == 'iuran') {
        itemLabels.add('Iuran Perpustakaan');
      } else {
        itemLabels.add('Pembayaran');
      }
    }

    final amount = parseRupiahAmount(
      raw['amount'] ?? raw['nominal_bayar'] ?? raw['nominal_tagihan'],
      fallback: 0,
    );
    final method =
        (raw['method'] ?? raw['metode_pembayaran'] ?? 'Tunai').toString();
    final rawProdi = raw['prodi']?.toString().trim() ?? '';
    final prodi = rawProdi.isNotEmpty
        ? rawProdi
        : _resolveMemberProdi(
            raw['member_id']?.toString(),
            raw['npm']?.toString(),
          );

    normalized['amount'] = amount;
    normalized['method'] = method;
    normalized['prodi'] = prodi;
    normalized['items'] = itemLabels;
    normalized['paid_at'] = (raw['paid_at'] ?? '').toString();
    return normalized;
  }

  static Future<void> fetchPaymentHistory() {
    if (_inMemoryOnly) {
      _emitPaymentHistory();
      return Future.value();
    }
    return _paymentsInFlight ??= _doFetchPaymentHistory().whenComplete(() {
      _paymentsInFlight = null;
    });
  }

  static Future<void> _doFetchPaymentHistory() async {
    try {
      final res = await _http
          .get(Uri.parse('$baseUrl/payments'))
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body) as List<dynamic>;
        _paymentHistoryList = decoded
            .map((e) => _normalizePaymentRecord(JsonMap.from(e as Map)))
            .toList();
        _lastPaymentsFetch = DateTime.now();
        _emitPaymentHistory();
        _markConnected();
      } else {
        _markError('HTTP ${res.statusCode}');
      }
    } catch (e) {
      _markError(e);
      debugPrint('Error fetchPaymentHistory: $e');
    }
  }

  static Stream<List<Map<String, dynamic>>> getPaymentHistory() {
    _ensurePolling();
    Future.microtask(() {
      _emitPaymentHistory();
      if (_shouldAutoFetch(_lastPaymentsFetch)) {
        fetchPaymentHistory();
      }
    });
    return _paymentHistoryController.stream;
  }

  /// Memproses pembayaran iuran dan/atau denda buku untuk [memberId].
  static Future<Map<String, dynamic>> payMemberObligations(
    String memberId,
    String method, {
    bool paySubscriptionFee = true,
    bool payBookFines = true,
    bool returnOverdueBooks = false,
    DateTime? now,
  }) async {
    if (_inMemoryOnly) {
      return _payMemberObligationsInMemory(
        memberId,
        method,
        paySubscriptionFee: paySubscriptionFee,
        payBookFines: payBookFines,
        returnOverdueBooks: returnOverdueBooks,
        now: now,
      );
    }

    try {
      final res = await _http
          .post(
            Uri.parse('$baseUrl/payments/obligations'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'member_id': memberId,
              'method': method,
              'pay_subscription_fee': paySubscriptionFee,
              'pay_book_fines': payBookFines,
              'return_overdue_books': returnOverdueBooks,
            }),
          )
          .timeout(_requestTimeout);

      if (res.statusCode == 200) {
        final data = _safeDecodeMap(res);
        _markConnected();
        await Future.wait([
          fetchMembers(),
          fetchPaymentHistory(),
          fetchDashboardStats(),
        ]);
        return {
          'error': data['error'],
          'paidAmount': parseRupiahAmount(data['paidAmount'], fallback: 0),
          'subscriptionPaid':
              parseRupiahAmount(data['subscriptionPaid'], fallback: 0),
          'finePaid': parseRupiahAmount(data['finePaid'], fallback: 0),
          'items': List<String>.from((data['items'] as List?) ?? const []),
        };
      }

      if (res.statusCode == 404) {
        return await _payMemberObligationsLegacyFallback(
          memberId,
          method,
          paySubscriptionFee: paySubscriptionFee,
          payBookFines: payBookFines,
          returnOverdueBooks: returnOverdueBooks,
        );
      }

      final err = _safeDecodeMap(res);
      return {
        'error': err['detail']?.toString() ?? 'Gagal memproses pembayaran',
        'paidAmount': 0,
      };
    } catch (e) {
      _markError(e);
      return {'error': 'Koneksi server gagal: $e', 'paidAmount': 0};
    }
  }

  static Future<Map<String, dynamic>> _payMemberObligationsLegacyFallback(
    String memberId,
    String method, {
    required bool paySubscriptionFee,
    required bool payBookFines,
    required bool returnOverdueBooks,
  }) async {
    int paidSubscription = 0;
    int paidFines = 0;
    final List<String> paidItems = [];

    if (paySubscriptionFee) {
      final res = await _http
          .post(
            Uri.parse('$baseUrl/members/$memberId/renew'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'nominal_bayar': subscriptionFeeAmount,
              'metode_pembayaran': method,
            }),
          )
          .timeout(_requestTimeout);
      if (res.statusCode != 200) {
        final err = _safeDecodeMap(res);
        return {
          'error': err['detail']?.toString() ?? 'Gagal membayar iuran',
          'paidAmount': 0,
        };
      }
      paidSubscription = subscriptionFeeAmount;
      paidItems.add('Iuran Perpustakaan');
    }

    if (payBookFines) {
      final res = await _http
          .post(
            Uri.parse('$baseUrl/payments/denda'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'member_id': memberId,
              'metode_pembayaran': method,
              'return_overdue_books': returnOverdueBooks,
            }),
          )
          .timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final data = _safeDecodeMap(res);
        paidFines = parseRupiahAmount(data['nominal_tagihan'], fallback: 0);
        for (final item in (data['items'] as List?) ?? const []) {
          if (item is Map) {
            paidItems.add('Denda "${item['judul'] ?? 'Buku'}"');
          }
        }
      } else if (res.statusCode != 400) {
        final err = _safeDecodeMap(res);
        return {
          'error': err['detail']?.toString() ?? 'Gagal membayar denda',
          'paidAmount': 0,
        };
      }
    }

    _markConnected();
    await Future.wait([
      fetchMembers(),
      fetchPaymentHistory(),
      fetchDashboardStats(),
    ]);

    return {
      'error': null,
      'paidAmount': paidSubscription + paidFines,
      'subscriptionPaid': paidSubscription,
      'finePaid': paidFines,
      'items': paidItems,
    };
  }

  static Future<Map<String, dynamic>> _payMemberObligationsInMemory(
    String memberId,
    String method, {
    required bool paySubscriptionFee,
    required bool payBookFines,
    required bool returnOverdueBooks,
    DateTime? now,
  }) async {
    final memberIndex = _membersList.indexWhere((m) => m['id'] == memberId);
    if (memberIndex == -1) {
      return {'error': 'Mahasiswa tidak ditemukan!', 'paidAmount': 0};
    }

    final currentTime = now ?? DateTime.now();
    final member = Map<String, dynamic>.from(_membersList[memberIndex]);
    final summary = getMemberBillingSummary(member, now: currentTime);

    int paidSubscription = 0;
    int paidFines = 0;
    final List<String> paidItems = [];

    if (paySubscriptionFee && summary['hasUnpaidSubscription'] == true) {
      paidSubscription = summary['subscriptionAmount'] as int;
      member['lunas'] = true;
      member['kekurangan_iuran'] = '0';
      member['tagihan'] = '0';
      paidItems.add('Iuran Perpustakaan');
    }

    if (payBookFines && (summary['totalFineAmount'] as int) > 0) {
      paidFines = summary['totalFineAmount'] as int;

      final returnedFines =
          summary['returnedFines'] as List<Map<String, dynamic>>;
      for (final fine in returnedFines) {
        paidItems.add('Denda "${fine['judul']}"');
      }
      member['unpaid_fines'] = <Map<String, dynamic>>[];

      final rawBorrowed = member['borrowed_books'] as List? ?? [];
      final updatedBorrowed = <Map<String, dynamic>>[];
      for (final item in rawBorrowed) {
        if (item is Map) {
          final borrowMap = Map<String, dynamic>.from(item);
          final due = checkBorrowDueStatus(borrowMap, now: currentTime);
          if (due['isOverdue'] == true && (due['fineAmount'] as int) > 0) {
            paidItems.add('Denda "${borrowMap['judul']}"');
            if (!returnOverdueBooks) {
              // Perpanjang tenggat 2 menit dari waktu pelunasan jika buku belum dikembalikan.
              borrowMap['due_at'] = currentTime
                  .add(const Duration(seconds: borrowDueSeconds))
                  .toIso8601String();
              updatedBorrowed.add(borrowMap);
            }
          } else {
            updatedBorrowed.add(borrowMap);
          }
        }
      }
      member['borrowed_books'] = updatedBorrowed;
    }

    final totalPaid = paidSubscription + paidFines;
    if (totalPaid > 0) {
      _membersList[memberIndex] = member;
      _paymentHistoryList.insert(0, {
        'id': _generateId('pay'),
        'member_id': member['id'],
        'nama': member['nama'] ?? '-',
        'npm': member['npm'] ?? '-',
        'prodi': member['prodi'] ?? '-',
        'method': method,
        'amount': totalPaid,
        'subscription_paid': paidSubscription,
        'fine_paid': paidFines,
        'items': paidItems,
        'paid_at': currentTime.toIso8601String(),
      });
      _emitPaymentHistory();
      _emitMembers();
      _updateStats(now: currentTime);
    }

    return {
      'error': null,
      'paidAmount': totalPaid,
      'subscriptionPaid': paidSubscription,
      'finePaid': paidFines,
      'items': paidItems,
    };
  }

  // ==========================================
  // 5. KATALOG BUKU & PEMINJAMAN
  // ==========================================
  static Future<void> fetchBooks() {
    if (_inMemoryOnly) {
      _emitBooks();
      return Future.value();
    }
    return _booksInFlight ??= _doFetchBooks().whenComplete(() {
      _booksInFlight = null;
    });
  }

  static Future<void> _doFetchBooks() async {
    try {
      final res =
          await _http.get(Uri.parse('$baseUrl/books')).timeout(_requestTimeout);
      if (res.statusCode == 200) {
        final List<dynamic> decoded = jsonDecode(res.body) as List<dynamic>;
        _booksList = decoded.map((e) => JsonMap.from(e as Map)).toList();
        _lastBooksFetch = DateTime.now();
        _emitBooks();
        _markConnected();
      } else {
        _markError('HTTP ${res.statusCode}');
      }
    } catch (e) {
      _markError(e);
      debugPrint('Error fetchBooks: $e');
    }
  }

  static Stream<List<Map<String, dynamic>>> getBooks() {
    _ensurePolling();
    Future.microtask(() {
      _emitBooks();
      if (_shouldAutoFetch(_lastBooksFetch)) {
        fetchBooks();
      }
    });
    return _booksController.stream;
  }

  static Future<void> addBook(Map<String, dynamic> data) async {
    if (_inMemoryOnly) {
      final newBook = {
        ...data,
        'id': _generateId('book'),
      };
      _booksList.insert(0, newBook);
      _emitBooks();
      return;
    }

    final payload = JsonMap.from(data);
    if (payload.containsKey('cover')) {
      payload['cover'] = await ImageHelper.prepareImageForUpload(
        payload['cover']?.toString(),
        maxDimension: 420,
        quality: 72,
      );
    }

    final res = await _http
        .post(
          Uri.parse('$baseUrl/books'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);

    if (res.statusCode == 200) {
      _markConnected();
      await fetchBooks();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail']?.toString() ?? 'Gagal menambah buku');
    }
  }

  static Future<void> updateBook(String id, Map<String, dynamic> data) async {
    if (_inMemoryOnly) {
      final index = _booksList.indexWhere((b) => b['id'] == id);
      if (index != -1) {
        _booksList[index] = {..._booksList[index], ...data};
        _emitBooks();
      }
      return;
    }

    final payload = JsonMap.from(data);
    if (payload.containsKey('cover')) {
      payload['cover'] = await ImageHelper.prepareImageForUpload(
        payload['cover']?.toString(),
        maxDimension: 420,
        quality: 72,
      );
    }

    final res = await _http
        .put(
          Uri.parse('$baseUrl/books/$id'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode(payload),
        )
        .timeout(_requestTimeout);

    if (res.statusCode == 200) {
      _markConnected();
      await fetchBooks();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail']?.toString() ?? 'Gagal memperbarui buku');
    }
  }

  static Future<void> deleteBook(String id) async {
    if (_inMemoryOnly) {
      _booksList.removeWhere((b) => b['id'] == id);
      _emitBooks();
      return;
    }

    final res = await _http
        .delete(Uri.parse('$baseUrl/books/$id'))
        .timeout(_requestTimeout);
    if (res.statusCode == 200) {
      _markConnected();
      await fetchBooks();
    } else {
      final err = _safeDecodeMap(res);
      throw Exception(err['detail']?.toString() ?? 'Gagal menghapus buku');
    }
  }

  /// Meminjamkan buku ke mahasiswa terdaftar yang telah melunasi iuran perpustakaan.
  static Future<String?> borrowBookToMember(
    String memberId,
    Map<String, dynamic> bookData, {
    DateTime? now,
  }) async {
    if (_inMemoryOnly) {
      final memberIndex = _membersList.indexWhere((m) => m['id'] == memberId);
      if (memberIndex == -1) {
        return 'Mahasiswa belum terdaftar sebagai anggota perpustakaan!';
      }

      final member = _membersList[memberIndex];
      if (!isMemberSubscriptionPaid(member)) {
        return 'Mahasiswa ${member['nama']} belum membayar iuran perpustakaan! Lunasi iuran di menu Pembayaran terlebih dahulu.';
      }

      final List<dynamic> rawList = member['borrowed_books'] ?? [];
      final List<Map<String, dynamic>> borrowed =
          rawList.map((e) => Map<String, dynamic>.from(e)).toList();

      final bookKode = bookData['kode']?.toString() ?? '';
      if (borrowed.any((b) => b['kode']?.toString() == bookKode)) {
        return 'Mahasiswa ini sedang meminjam buku ini!';
      }

      final borrowTime = now ?? DateTime.now();
      final dueTime = borrowTime.add(const Duration(seconds: borrowDueSeconds));

      borrowed.add({
        'kode': bookKode,
        'judul': bookData['judul']?.toString() ?? 'Buku',
        'borrowed_at': borrowTime.toIso8601String(),
        'due_at': dueTime.toIso8601String(),
      });

      _membersList[memberIndex] = {
        ...member,
        'borrowed_books': borrowed,
      };
      _emitMembers();
      _updateStats(now: borrowTime);
      return null;
    }

    try {
      final String? customDueAt = now
          ?.add(const Duration(seconds: borrowDueSeconds))
          .toIso8601String();
      final res = await _http
          .post(
            Uri.parse('$baseUrl/members/$memberId/borrow'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'kode': bookData['kode']?.toString() ?? '',
              'judul': bookData['judul']?.toString() ?? 'Buku',
              if (customDueAt != null) 'due_at': customDueAt,
            }),
          )
          .timeout(_requestTimeout);

      if (res.statusCode == 200) {
        _markConnected();
        await Future.wait([fetchMembers(), fetchDashboardStats()]);
        return null;
      }
      final err = _safeDecodeMap(res);
      return err['detail']?.toString() ?? 'Gagal meminjam buku';
    } catch (e) {
      _markError(e);
      return 'Koneksi server gagal: $e';
    }
  }

  /// Mengembalikan buku dan mencatat denda ke akun mahasiswa jika melewati masa tenggat.
  static Future<Map<String, dynamic>> returnBook(
    String memberId,
    String bookKode, {
    DateTime? now,
  }) async {
    if (_inMemoryOnly) {
      final memberIndex = _membersList.indexWhere((m) => m['id'] == memberId);
      if (memberIndex == -1) {
        return {'error': 'Mahasiswa tidak ditemukan!', 'fineAmount': 0};
      }

      final member = _membersList[memberIndex];
      final List<dynamic> rawList = member['borrowed_books'] ?? [];
      final List<Map<String, dynamic>> borrowed =
          rawList.map((e) => Map<String, dynamic>.from(e)).toList();

      final bookIndex =
          borrowed.indexWhere((b) => b['kode']?.toString() == bookKode);
      if (bookIndex == -1) {
        return {
          'error': 'Mahasiswa ini tidak sedang meminjam buku ini!',
          'fineAmount': 0,
        };
      }

      final returnedRecord = borrowed.removeAt(bookIndex);
      final currentTime = now ?? DateTime.now();
      final due = checkBorrowDueStatus(returnedRecord, now: currentTime);
      final int fineAmount = due['fineAmount'] as int? ?? 0;

      final rawFines = member['unpaid_fines'] as List? ?? [];
      final unpaidFines =
          rawFines.map((e) => Map<String, dynamic>.from(e)).toList();

      if (due['isOverdue'] == true && fineAmount > 0) {
        unpaidFines.add({
          'id': _generateId('fine'),
          'kode': returnedRecord['kode']?.toString() ?? bookKode,
          'judul': returnedRecord['judul']?.toString() ?? 'Buku',
          'amount': fineAmount,
          'late_text': due['text']?.toString() ?? 'Terlambat',
          'borrowed_at': returnedRecord['borrowed_at'],
          'due_at': returnedRecord['due_at'],
          'returned_at': currentTime.toIso8601String(),
          'source': 'returned',
        });
      }

      _membersList[memberIndex] = {
        ...member,
        'borrowed_books': borrowed,
        'unpaid_fines': unpaidFines,
      };
      _emitMembers();
      _updateStats(now: currentTime);

      return {
        'error': null,
        'fineAmount': fineAmount,
        'bookTitle': returnedRecord['judul']?.toString() ?? 'Buku',
      };
    }

    try {
      final res = await _http
          .post(
            Uri.parse(
              '$baseUrl/members/$memberId/return/${Uri.encodeComponent(bookKode)}',
            ),
          )
          .timeout(_requestTimeout);

      final data = _safeDecodeMap(res);
      if (res.statusCode == 200) {
        _markConnected();
        await Future.wait([fetchMembers(), fetchDashboardStats()]);
        return {
          'error': null,
          'fineAmount': parseRupiahAmount(data['fineAmount'], fallback: 0),
          'bookTitle': data['bookTitle']?.toString() ?? 'Buku',
        };
      }
      return {
        'error': data['detail']?.toString() ?? 'Gagal mengembalikan buku',
        'fineAmount': 0,
      };
    } catch (e) {
      _markError(e);
      return {'error': 'Koneksi server gagal: $e', 'fineAmount': 0};
    }
  }

  static Future<String?> returnBookFromMember(
    String memberId,
    String bookKode, {
    DateTime? now,
  }) async {
    final res = await returnBook(memberId, bookKode, now: now);
    return res['error'] as String?;
  }

  static int getoverdueCount({DateTime? now}) {
    if (_membersList.isEmpty && !_inMemoryOnly) {
      return int.tryParse(_currentStats['buku_lewat']?.toString() ?? '0') ?? 0;
    }
    int overdue = 0;
    for (final member in _membersList) {
      final list =
          (member['borrowed_books'] ?? member['borrowed books']) as List? ?? [];
      for (final b in list) {
        if (b is Map) {
          final status = checkBorrowDueStatus(
            Map<String, dynamic>.from(b),
            now: now,
          );
          if (status['isOverdue'] == true) {
            overdue++;
          }
        }
      }
    }
    return overdue;
  }

  /// Menghitung status tenggat dan nominal denda dari satu catatan peminjaman.
  static Map<String, dynamic> checkBorrowDueStatus(
    Map<String, dynamic> borrowRecord, {
    DateTime? now,
  }) {
    final borrowedAtStr = (borrowRecord['borrowed_at'] ??
            borrowRecord['borrowed at'] ??
            borrowRecord['tanggal_pinjam'])
        ?.toString();
    final dueAtStr = borrowRecord['due_at']?.toString();
    final status = checkDueStatus(borrowedAtStr, dueAtStr: dueAtStr, now: now);
    if (borrowRecord['denda_lunas'] == true) {
      return {
        ...status,
        'fineAmount': 0,
      };
    }
    return status;
  }

  static Map<String, dynamic> checkDueStatus(
    String? borrowedAtStr, {
    String? dueAtStr,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    DateTime? dueAt =
        dueAtStr != null ? DateTime.tryParse(dueAtStr)?.toLocal() : null;

    if (dueAt == null) {
      if (borrowedAtStr == null) {
        return {
          'isOverdue': false,
          'text': '-',
          'overdueSeconds': 0,
          'lateMinutes': 0,
          'fineAmount': 0,
        };
      }
      final borrowedAt = DateTime.tryParse(borrowedAtStr)?.toLocal();
      if (borrowedAt == null) {
        return {
          'isOverdue': false,
          'text': '-',
          'overdueSeconds': 0,
          'lateMinutes': 0,
          'fineAmount': 0,
        };
      }
      dueAt = borrowedAt.add(const Duration(seconds: borrowDueSeconds));
    }

    final overdueSeconds = currentTime.difference(dueAt).inSeconds;
    if (overdueSeconds >= 0) {
      final lateMinutes = (overdueSeconds ~/ 60) + 1;
      final fineAmount = lateMinutes * finePerMinuteAmount;
      final fullMinutes = overdueSeconds ~/ 60;
      final remSeconds = overdueSeconds % 60;
      final text = fullMinutes > 0
          ? 'Terlambat ($fullMinutes mnt)'
          : (remSeconds > 0
              ? 'Terlambat (${remSeconds}s)'
              : 'Terlambat (>2 mnt)');
      return {
        'isOverdue': true,
        'text': text,
        'overdueSeconds': overdueSeconds,
        'lateMinutes': lateMinutes,
        'fineAmount': fineAmount,
      };
    } else {
      final remainingSeconds = -overdueSeconds;
      final remMin = remainingSeconds ~/ 60;
      final remSec = remainingSeconds % 60;
      final text =
          remMin > 0 ? 'Sisa ${remMin}m ${remSec}s' : 'Sisa ${remSec}s';
      return {
        'isOverdue': false,
        'text': text,
        'overdueSeconds': 0,
        'lateMinutes': 0,
        'fineAmount': 0,
      };
    }
  }

  /// Menghitung rincian tagihan iuran dan denda keterlambatan milik [member].
  static Map<String, dynamic> getMemberBillingSummary(
    Map<String, dynamic> member, {
    DateTime? now,
  }) {
    final bool hasUnpaidSubscription = !isMemberSubscriptionPaid(member);
    final int subscriptionAmount = hasUnpaidSubscription
        ? parseRupiahAmount(
            member['kekurangan_iuran'],
            fallback: subscriptionFeeAmount,
          )
        : 0;

    final rawReturnedFines = member['unpaid_fines'] as List? ?? [];
    final List<Map<String, dynamic>> returnedFines = rawReturnedFines
        .whereType<Map>()
        .map((f) => Map<String, dynamic>.from(f))
        .where((f) => parseRupiahAmount(f['amount']) > 0)
        .toList();

    final rawBorrowed =
        (member['borrowed_books'] ?? member['borrowed books']) as List? ?? [];
    final List<Map<String, dynamic>> activeFines = [];
    for (final item in rawBorrowed) {
      if (item is Map) {
        final borrowMap = Map<String, dynamic>.from(item);
        final due = checkBorrowDueStatus(borrowMap, now: now);
        final fineAmount = due['fineAmount'] as int? ?? 0;
        if (due['isOverdue'] == true && fineAmount > 0) {
          activeFines.add({
            'id': 'active_${borrowMap['kode']}',
            'kode': borrowMap['kode']?.toString() ?? '-',
            'judul': borrowMap['judul']?.toString() ?? 'Buku',
            'amount': fineAmount,
            'late_text': due['text']?.toString() ?? 'Terlambat',
            'borrowed_at': borrowMap['borrowed_at'],
            'due_at': borrowMap['due_at'],
            'source': 'active_borrow',
          });
        }
      }
    }

    final allFines = [...returnedFines, ...activeFines];
    final int totalFineAmount = allFines.fold<int>(
      0,
      (sum, f) => sum + parseRupiahAmount(f['amount']),
    );
    final int totalDueAmount = subscriptionAmount + totalFineAmount;

    return {
      'hasUnpaidSubscription': hasUnpaidSubscription,
      'subscriptionAmount': subscriptionAmount,
      'returnedFines': returnedFines,
      'activeFines': activeFines,
      'allFines': allFines,
      'fineCount': allFines.length,
      'totalFineAmount': totalFineAmount,
      'totalDueAmount': totalDueAmount,
      'hasAnyDue': totalDueAmount > 0,
    };
  }

  static bool hasUnpaidBilling(Map<String, dynamic> member, {DateTime? now}) {
    return getMemberBillingSummary(member, now: now)['hasAnyDue'] == true;
  }

  static List<Map<String, dynamic>> getBorrowersOfBook(
    String bookKode, {
    DateTime? now,
  }) {
    final List<Map<String, dynamic>> list = [];
    for (final m in _membersList) {
      final bList = m['borrowed_books'] as List? ?? [];
      for (final b in bList) {
        if (b is Map && b['kode']?.toString() == bookKode) {
          final borrowMap = Map<String, dynamic>.from(b);
          final due = checkBorrowDueStatus(borrowMap, now: now);
          list.add({
            'member_id': m['id'],
            'nama': m['nama'],
            'npm': m['npm'],
            'prodi': m['prodi'],
            'foto': m['foto'],
            'status_tenggat': due['text'],
            'isOverdue': due['isOverdue'],
            'fineAmount': due['fineAmount'],
          });
        }
      }
    }
    return list;
  }

  /// Membersihkan seluruh state in-memory untuk kebutuhan unit dan widget test.
  @visibleForTesting
  static void resetForTest({bool inMemory = true}) {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _statsTimer?.cancel();
    _statsTimer = null;
    _inMemoryOnly = inMemory;
    httpClientOverride = null;
    isServerConnected.value = false;
    lastError.value = null;
    _lastMembersFetch = null;
    _lastBooksFetch = null;
    _lastLogsFetch = null;
    _lastStatsFetch = null;
    _lastAdminsFetch = null;
    _lastPaymentsFetch = null;
    _membersInFlight = null;
    _booksInFlight = null;
    _logsInFlight = null;
    _statsInFlight = null;
    _adminsInFlight = null;
    _paymentsInFlight = null;
    _idCounter = 0;
    _membersList.clear();
    _booksList.clear();
    _visitorLogsList.clear();
    _adminsList.clear();
    _activeInsideNPMs.clear();
    _paymentHistoryList.clear();
    _currentStats = {
      'total_pengunjung': '0',
      'buku_dipinjam': '0',
      'buku_lewat': '0',
      'buku_tenggat': '0',
      'tenggat': '0',
      'tunggakan_iuran': '0',
      'total_denda_aktif': '0',
    };
    _emitMembers();
    _emitBooks();
    _emitVisitorLogs();
    _emitAdmins();
    _emitPaymentHistory();
    _updateStats();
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
