import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../services/api_servicec.dart';
import '../utils/image_helper.dart';

typedef JsonMap = Map<String, dynamic>;

class DatabaseService {
  /// Batas waktu peminjaman sementara: 2 menit (120 detik).
  static const int borrowDueSeconds = 120;

  /// Besaran iuran perpustakaan per semester.
  static const int subscriptionFeeAmount = 2000;

  /// Besaran denda keterlambatan per menit (mulai dihitung saat melewati tenggat).
  static const int finePerMinuteAmount = 2000;

  static int _idCounter = 0;

  static String _generateId(String prefix) {
    _idCounter++;
    return '${prefix}_${DateTime.now().microsecondsSinceEpoch}_$_idCounter';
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
    return insideNPMs.length;
  }

  static bool get isFirebaseReady => Firebase.apps.isNotEmpty;

  static Timer? _statsTimer;
  static final _statsController =
      StreamController<Map<String, dynamic>>.broadcast(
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

  static final Map<String, dynamic> _currentStats = {
    'total_pengunjung': '0',
    'buku_dipinjam': '0',
    'buku_lewat': '0',
    'tunggakan_iuran': '0',
    'total_denda_aktif': '0',
  };

  static void _updateStats({DateTime? now}) {
    int totalBorrowed = 0;
    int totalDenda = 0;
    int totalTunggakan = 0;

    for (var member in _membersList) {
      final list =
          (member['borrowed_books'] ?? member['borrowed books']) as List? ?? [];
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

    if (!_statsController.isClosed) {
      _statsController.add(Map.from(_currentStats));
    }
  }

  static Stream<Map<String, dynamic>> getDashboardStats() {
    Future.microtask(() => _updateStats());
    return _statsController.stream;
  }

  static final _visitorLogsController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  static final List<Map<String, dynamic>> _visitorLogsList = [];
  static final Set<String> _activeInsideNPMs = {};

  static Stream<List<Map<String, dynamic>>> getVisitorLogs() {
    Future.microtask(
        () => _visitorLogsController.add(List.from(_visitorLogsList)));
    return _visitorLogsController.stream;
  }

  static Future<String> recordVisitor(String nama, String npm,
      {String? foto}) async {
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
    _visitorLogsController.add(List.from(_visitorLogsList));
    _updateStats();

    return aksi;
  }

  static final _membersController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  static final List<Map<String, dynamic>> _membersList = [];

  static void _emitMembers() {
    if (!_membersController.isClosed) {
      _membersController.add(List.from(_membersList));
    }
  }

  static Stream<List<Map<String, dynamic>>> getMembers() {
    Future.microtask(() => _emitMembers());
    return _membersController.stream;
  }

  static Future<void> addMember(Map<String, dynamic> data) async {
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
  }

  static Future<void> updateMember(String id, Map<String, dynamic> data) async {
    final index = _membersList.indexWhere((m) => m['id'] == id);
    if (index != -1) {
      _membersList[index] = {..._membersList[index], ...data};
      _emitMembers();
      _updateStats();
    }
  }

  static Future<void> deleteMember(String id) async {
    _membersList.removeWhere((m) => m['id'] == id);
    _emitMembers();
    _updateStats();
  }

  static Future<void> resetSemesterSubscriptions() async {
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

  static final _paymentHistoryController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  static final List<Map<String, dynamic>> _paymentHistoryList = [];

  static Stream<List<Map<String, dynamic>>> getPaymentHistory() {
    Future.microtask(
      () => _paymentHistoryController.add(List.from(_paymentHistoryList)),
    );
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
      if (!_paymentHistoryController.isClosed) {
        _paymentHistoryController.add(List.from(_paymentHistoryList));
      }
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

  static final _booksController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  static final List<Map<String, dynamic>> _booksList = [];

  static Stream<List<Map<String, dynamic>>> getPaymentHistory() {
    Future.microtask(
      () => _paymentHistoryController.add(List.from(_paymentHistoryList)),
    );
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
      if (!_paymentHistoryController.isClosed) {
        _paymentHistoryController.add(List.from(_paymentHistoryList));
      }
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

  static final _booksController =
      StreamController<List<Map<String, dynamic>>>.broadcast();
  static final List<Map<String, dynamic>> _booksList = [];

  static Stream<List<JsonMap>> getBooks() {
    _ensurePolling();
    Future.microtask(() {
      _booksController.add(List<JsonMap>.from(_booksList));
      fetchBooks();
    });
    return _booksController.stream;
  }

  static Future<void> addBook(Map<String, dynamic> data) async {
    final newBook = {
      ...data,
      'id': _generateId('book'),
    };
    _booksList.insert(0, newBook);
    _booksController.add(List.from(_booksList));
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

  /// Meminjamkan buku ke mahasiswa terdaftar yang telah melunasi iuran perpustakaan.
  static Future<String?> borrowBookToMember(
    String memberId,
    Map<String, dynamic> bookData, {
    DateTime? now,
  }) async {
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

  /// Mengembalikan buku dan mencatat denda ke akun mahasiswa jika melewati masa tenggat.
  static Future<Map<String, dynamic>> returnBook(
    String memberId,
    String bookKode, {
    DateTime? now,
  }) async {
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

  static Future<String?> returnBookFromMember(
    String memberId,
    String bookKode, {
    DateTime? now,
  }) async {
    final res = await returnBook(memberId, bookKode, now: now);
    return res['error'] as String?;
  }

  static int getoverdueCount({DateTime? now}) {
    int overdue = 0;
    for (var member in _membersList) {
      final list =
          (member['borrowed_books'] ?? member['borrowed books']) as List? ?? [];
      for (var b in list) {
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
    return checkDueStatus(borrowedAtStr, dueAtStr: dueAtStr, now: now);
  }

  static Map<String, dynamic> checkDueStatus(
    String? borrowedAtStr, {
    String? dueAtStr,
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    DateTime? dueAt = dueAtStr != null ? DateTime.tryParse(dueAtStr) : null;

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
      final borrowedAt = DateTime.tryParse(borrowedAtStr);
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
      final fineAmount = finePerMinuteAmount;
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
    for (var m in _membersList) {
      final bList = m['borrowed_books'] as List<dynamic>? ?? [];
      for (var b in bList) {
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
  static void resetForTest() {
    _statsTimer?.cancel();
    _statsTimer = null;
    _idCounter = 0;
    _membersList.clear();
    _booksList.clear();
    _visitorLogsList.clear();
    _activeInsideNPMs.clear();
    _paymentHistoryList.clear();
    _emitMembers();
    if (!_booksController.isClosed) {
      _booksController.add(const []);
    }
    if (!_visitorLogsController.isClosed) {
      _visitorLogsController.add(const []);
    }
    if (!_paymentHistoryController.isClosed) {
      _paymentHistoryController.add(const []);
    }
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
