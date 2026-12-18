import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:visura/core/database/firebase_service.dart';
import 'package:visura/screens/admin/book_detail_screen.dart';
import 'package:visura/screens/admin/subscription_screen.dart';

void main() {
  setUp(() {
    DatabaseService.resetForTest();
  });

  tearDown(() {
    DatabaseService.resetForTest();
  });

  group('Aturan peminjaman buku, tenggat 2 menit, dan denda', () {
    test('Mahasiswa belum terdaftar dan belum bayar iuran ditolak meminjam',
        () async {
      final book = {
        'id': 'book_1',
        'judul': 'Pemrograman Flutter',
        'kode': '1001',
      };

      final unregisteredErr = await DatabaseService.borrowBookToMember(
        'tidak_ada',
        book,
      );
      expect(unregisteredErr, contains('belum terdaftar'));

      await DatabaseService.addMember({
        'nama': 'Budi Santoso',
        'npm': '5240411001',
        'prodi': 'Informatika',
      });
      final members = await DatabaseService.getMembers().first;
      final budi = members.first;

      expect(DatabaseService.isMemberSubscriptionPaid(budi), isFalse);

      final unpaidErr = await DatabaseService.borrowBookToMember(
        budi['id'],
        book,
      );
      expect(unpaidErr, contains('belum membayar iuran'));

      final updatedMembers = await DatabaseService.getMembers().first;
      expect(updatedMembers.first['borrowed_books'], isEmpty);
    });

    test(
        'Mahasiswa terdaftar dan lunas iuran bisa meminjam, lalu kena denda setelah melewati 2 menit',
        () async {
      final book = {
        'id': 'book_2',
        'judul': 'Algoritma & Struktur Data',
        'kode': '2002',
      };

      await DatabaseService.addMember({
        'nama': 'Siti Aminah',
        'npm': '5240411002',
        'prodi': 'Sistem Informasi',
      });
      var members = await DatabaseService.getMembers().first;
      final sitiId = members.first['id'] as String;

      await DatabaseService.paySubscription(sitiId, 'Tunai');

      final borrowTime = DateTime(2026, 12, 18, 10, 0, 0);
      final borrowErr = await DatabaseService.borrowBookToMember(
        sitiId,
        book,
        now: borrowTime,
      );
      expect(borrowErr, isNull);

      members = await DatabaseService.getMembers().first;
      final sitiAfterBorrow = members.first;

      // Sebelum 2 menit (119 detik) -> belum tenggat, denda 0
      final beforeDue = borrowTime.add(const Duration(seconds: 119));
      final summaryBefore = DatabaseService.getMemberBillingSummary(
        sitiAfterBorrow,
        now: beforeDue,
      );
      expect(summaryBefore['hasAnyDue'], isFalse);
      expect(summaryBefore['totalFineAmount'], 0);
      expect(DatabaseService.getoverdueCount(now: beforeDue), 0);

      // Melewati 2 menit (120 detik) -> masuk tenggat dan muncul denda Rp 2.000
      final atDue = borrowTime.add(const Duration(seconds: 120));
      final summaryAtDue = DatabaseService.getMemberBillingSummary(
        sitiAfterBorrow,
        now: atDue,
      );
      expect(summaryAtDue['hasAnyDue'], isTrue);
      expect(summaryAtDue['totalFineAmount'], 2000);
      expect(DatabaseService.getoverdueCount(now: atDue), 1);

      // Terlambat 1 menit lewat tenggat (total 185 detik) -> denda Rp 4.000
      final laterDue = borrowTime.add(const Duration(seconds: 185));
      final summaryLater = DatabaseService.getMemberBillingSummary(
        sitiAfterBorrow,
        now: laterDue,
      );
      expect(summaryLater['totalFineAmount'], 4000);

      // Kembalikan terlambat -> denda tetap tersimpan di menu Pembayaran sampai dilunasi
      final returnRes = await DatabaseService.returnBook(
        sitiId,
        '2002',
        now: laterDue,
      );
      expect(returnRes['error'], isNull);
      expect(returnRes['fineAmount'], 4000);

      members = await DatabaseService.getMembers().first;
      final sitiAfterReturn = members.first;
      expect(sitiAfterReturn['borrowed_books'], isEmpty);

      final summaryPendingFine = DatabaseService.getMemberBillingSummary(
        sitiAfterReturn,
        now: laterDue,
      );
      expect(summaryPendingFine['hasAnyDue'], isTrue);
      expect(summaryPendingFine['totalFineAmount'], 4000);

      // Lunasi denda di menu Pembayaran
      final payRes = await DatabaseService.payMemberObligations(
        sitiId,
        'QRIS',
        paySubscriptionFee: false,
        payBookFines: true,
        now: laterDue,
      );
      expect(payRes['paidAmount'], 4000);

      members = await DatabaseService.getMembers().first;
      final summaryAfterPay = DatabaseService.getMemberBillingSummary(
        members.first,
        now: laterDue,
      );
      expect(summaryAfterPay['hasAnyDue'], isFalse);
      expect(summaryAfterPay['totalFineAmount'], 0);

      final history = await DatabaseService.getPaymentHistory().first;
      expect(history.length, 2); // 1 pembayaran iuran + 1 pembayaran denda
      expect(history.first['fine_paid'], 4000);
    });

    test('Membayar denda saat buku masih dipinjam memperpanjang tenggat 2 menit',
        () async {
      await DatabaseService.addMember({
        'nama': 'Andi Wijaya',
        'npm': '5240411003',
        'prodi': 'Teknik Komputer',
      });
      var members = await DatabaseService.getMembers().first;
      final andiId = members.first['id'] as String;
      await DatabaseService.paySubscription(andiId, 'Tunai');

      final t0 = DateTime(2026, 12, 18, 12, 0, 0);
      await DatabaseService.borrowBookToMember(
        andiId,
        {'id': 'b3', 'judul': 'Basis Data', 'kode': '3003'},
        now: t0,
      );

      final tOverdue = t0.add(const Duration(minutes: 2, seconds: 10));
      final payRes = await DatabaseService.payMemberObligations(
        andiId,
        'Tunai',
        paySubscriptionFee: false,
        payBookFines: true,
        returnOverdueBooks: false,
        now: tOverdue,
      );
      expect(payRes['paidAmount'], 2000);

      members = await DatabaseService.getMembers().first;
      final summaryRightAfter = DatabaseService.getMemberBillingSummary(
        members.first,
        now: tOverdue.add(const Duration(seconds: 5)),
      );
      expect(summaryRightAfter['hasAnyDue'], isFalse);
      expect((members.first['borrowed_books'] as List).length, 1);
    });
  });

  group('Widget UI Menu Buku & Menu Pembayaran', () {
    testWidgets(
        'BookDetailScreen memblokir pinjaman jika belum bayar iuran dan mengizinkan setelah lunas',
        (WidgetTester tester) async {
      await DatabaseService.addMember({
        'nama': 'Rina Putri',
        'npm': '5240411010',
        'prodi': 'Informatika',
      });
      final members = await DatabaseService.getMembers().first;
      final rinaId = members.first['id'] as String;

      final book = {
        'id': 'book_ui_1',
        'judul': 'Clean Architecture',
        'kode': '9001',
        'penulis': 'Robert C. Martin',
        'kategori': 'Informatika & Komputer',
        'tahun_terbit': '2024',
        'deskripsi': 'Panduan arsitektur perangkat lunak.',
        'cover': '',
      };

      await tester.pumpWidget(
        MaterialApp(home: BookDetailScreen(book: book)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Rina Putri'), findsOneWidget);
      expect(find.text('Belum Iuran'), findsOneWidget);

      await tester.ensureVisible(find.text('Rina Putri'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Rina Putri'));
      await tester.pump(const Duration(milliseconds: 350));

      expect(
        find.textContaining('belum membayar iuran perpustakaan'),
        findsOneWidget,
      );

      // Coba klik Pinjamkan saat belum bayar iuran -> harus ditolak
      await tester.ensureVisible(find.text('Pinjamkan'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Pinjamkan'));
      await tester.pump(const Duration(milliseconds: 200));

      var latestMembers = await DatabaseService.getMembers().first;
      expect(latestMembers.first['borrowed_books'], isEmpty);

      // Lunasi iuran mahasiswa -> status di BookDetailScreen otomatis berubah menjadi Iuran Lunas
      await DatabaseService.paySubscription(rinaId, 'Tunai');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      expect(find.text('Iuran Lunas'), findsOneWidget);

      await tester.ensureVisible(find.text('Pinjamkan'));
      await tester.pump(const Duration(milliseconds: 200));
      await tester.tap(find.text('Pinjamkan'));
      await tester.pump(const Duration(milliseconds: 350));

      latestMembers = await DatabaseService.getMembers().first;
      expect((latestMembers.first['borrowed_books'] as List).length, 1);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
        'SubscriptionScreen menampilkan denda buku lewat 2 menit dan bisa dibayar',
        (WidgetTester tester) async {
      await DatabaseService.addMember({
        'nama': 'Dimas Pratama',
        'npm': '5240411020',
        'prodi': 'Sistem Informasi',
      });
      final members = await DatabaseService.getMembers().first;
      final dimasId = members.first['id'] as String;

      await DatabaseService.paySubscription(dimasId, 'Tunai');

      // Pinjam 3 menit yang lalu agar sudah melewati masa tenggat 2 menit
      final threeMinutesAgo =
          DateTime.now().subtract(const Duration(minutes: 3));
      await DatabaseService.borrowBookToMember(
        dimasId,
        {'id': 'b_ui_2', 'judul': 'Jaringan Komputer', 'kode': '8801'},
        now: threeMinutesAgo,
      );

      await tester.pumpWidget(
        const MaterialApp(home: SubscriptionScreen()),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('Dimas Pratama'), findsOneWidget);
      expect(find.textContaining('Denda (1 buku)'), findsOneWidget);
      expect(find.textContaining('Jaringan Komputer'), findsOneWidget);

      // Buka rincian pembayaran dan bayar via Tunai / Cash
      await tester.tap(find.text('Bayar'));
      await tester.pumpAndSettle();

      expect(find.text('Rincian Pembayaran'), findsOneWidget);
      expect(find.textContaining('Denda Keterlambatan'), findsOneWidget);

      await tester.ensureVisible(find.text('Tunai / Cash'));
      await tester.tap(find.text('Tunai / Cash'));
      await tester.pumpAndSettle();

      // Setelah lunas, tidak ada lagi tagihan di daftar aktif
      expect(
        find.text('Tidak ada tunggakan iuran atau denda.'),
        findsOneWidget,
      );

      // Cek tab Riwayat mencatat pembayaran iuran & denda tersebut
      await tester.tap(find.text('Riwayat'));
      await tester.pumpAndSettle();
      expect(find.text('Dimas Pratama'), findsNWidgets(2));
      expect(find.textContaining('Denda "Jaringan Komputer"'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Koneksi HTTP Frontend <-> Backend API', () {
    test('refreshAll, admin auth, CRUD, pinjam/kembali, pembayaran, dan scan-face terhubung ke endpoint backend', () async {
      final List<String> calls = [];
      final List<Map<String, dynamic>> serverMembers = [
        {
          'id': 'm1',
          'nama': 'Budi',
          'npm': '5240411001',
          'prodi': 'Informatika',
          'lunas': false,
          'kekurangan_iuran': '2.000,00',
          'borrowed_books': <Map<String, dynamic>>[],
          'unpaid_fines': <Map<String, dynamic>>[],
          'is_inside': false,
        },
      ];
      final List<Map<String, dynamic>> serverAdmins = [];
      final List<Map<String, dynamic>> serverPayments = [
        {
          'id': 'legacy_p1',
          'jenis': 'denda',
          'member_id': 'm1',
          'nama': 'Budi',
          'npm': '5240411001',
          'nominal_bayar': 2000,
          'metode_pembayaran': 'QRIS',
          'items': [
            {'kode': '101', 'judul': 'Algoritma'},
          ],
          'paid_at': '2026-12-18T12:00:00',
        },
      ];

      DatabaseService.resetForTest(inMemory: false);
      DatabaseService.httpClientOverride = MockClient((request) async {
        final method = request.method;
        final path = request.url.path;
        calls.add('$method $path');

        if (method == 'GET' && path == '/members') {
          return http.Response(jsonEncode(serverMembers), 200);
        }
        if (method == 'GET' && path == '/books') {
          return http.Response(
            jsonEncode([
              {
                'id': 'b1',
                'judul': 'Clean Code',
                'kode': '101',
                'penulis': 'Robert Martin',
                'kategori': 'Informatika & Komputer',
                'tahun_terbit': '2020',
                'deskripsi': 'Buku',
                'cover': '',
              },
            ]),
            200,
          );
        }
        if (method == 'GET' && path == '/visitor-logs') {
          return http.Response(jsonEncode([]), 200);
        }
        if (method == 'GET' && path == '/stats') {
          return http.Response(
            jsonEncode({
              'total_pengunjung': '0',
              'buku_dipinjam': '0',
              'buku_lewat': '0',
              'tunggakan_iuran': '1',
              'total_denda_aktif': '0',
            }),
            200,
          );
        }
        if (method == 'GET' && path == '/admins') {
          return http.Response(jsonEncode(serverAdmins), 200);
        }
        if (method == 'GET' && path == '/payments') {
          return http.Response(jsonEncode(serverPayments), 200);
        }
        if (method == 'POST' && path == '/admin/register') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final newAdmin = {
            'id': 'adm1',
            'username': body['username'],
            'nama': body['username'],
            'foto': body['foto'] ?? '',
          };
          serverAdmins.add(newAdmin);
          return http.Response(
            jsonEncode({'status': 'success', 'id': 'adm1', 'admin': newAdmin}),
            200,
          );
        }
        if (method == 'POST' && path == '/admin/login') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['password'] == 'rahasia') {
            return http.Response(
              jsonEncode({
                'status': 'success',
                'admin': {'id': 'adm1', 'nama': 'Admin1', 'username': 'Admin1'},
              }),
              200,
            );
          }
          return http.Response(jsonEncode({'detail': 'Password salah'}), 401);
        }
        if (method == 'POST' && path == '/members') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          serverMembers.add({
            'id': 'm2',
            ...body,
          });
          return http.Response(
            jsonEncode({'status': 'success', 'id': 'm2'}),
            200,
          );
        }
        if (method == 'POST' && path == '/members/m1/borrow') {
          return http.Response(jsonEncode({'status': 'success'}), 200);
        }
        if (method == 'POST' && path == '/members/m1/return/101') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'fineAmount': 2000,
              'bookTitle': 'Clean Code',
            }),
            200,
          );
        }
        if (method == 'POST' && path == '/payments/obligations') {
          return http.Response(
            jsonEncode({
              'status': 'success',
              'error': null,
              'paidAmount': 4000,
              'subscriptionPaid': 2000,
              'finePaid': 2000,
              'items': ['Iuran Perpustakaan', 'Denda "Clean Code"'],
            }),
            200,
          );
        }
        if (method == 'POST' && path == '/scan-face') {
          return http.Response(
            jsonEncode({'status': 'success', 'aksi': 'Mengunjungi'}),
            200,
          );
        }
        return http.Response(jsonEncode({'detail': 'Not found'}), 404);
      });

      await DatabaseService.refreshAll();
      expect(DatabaseService.isServerConnected.value, isTrue);
      expect(calls, containsAll([
        'GET /members',
        'GET /books',
        'GET /visitor-logs',
        'GET /stats',
        'GET /admins',
        'GET /payments',
      ]));

      // Verifikasi normalisasi riwayat pembayaran legacy dari backend
      final history = await DatabaseService.getPaymentHistory().first;
      expect(history.length, 1);
      expect(history.first['method'], 'QRIS');
      expect(history.first['amount'], 2000);
      expect(history.first['prodi'], 'Informatika');
      expect(history.first['items'], ['Denda "Algoritma"']);

      // Registrasi & login admin
      final regRes = await DatabaseService.addAdmin(
        nama: 'Admin1',
        password: 'rahasia',
        faceEmbedding: [0.1, 0.2, 0.3],
      );
      expect(regRes['id'], 'adm1');
      final okAdmin = await DatabaseService.verifyAdminPassword('rahasia');
      expect(okAdmin?['nama'], 'Admin1');
      final badAdmin = await DatabaseService.verifyAdminPassword('salah');
      expect(badAdmin, isNull);

      // Tambah member, pinjam, kembali, bayar kewajiban, dan scan wajah
      await DatabaseService.addMember({
        'nama': 'Sari',
        'npm': '5240411099',
        'prodi': 'Sistem Informasi',
        'tanggal_lahir': '1 Januari 2004',
      });
      final borrowErr = await DatabaseService.borrowBookToMember(
        'm1',
        {'kode': '101', 'judul': 'Clean Code'},
      );
      expect(borrowErr, isNull);

      final retRes = await DatabaseService.returnBook('m1', '101');
      expect(retRes['error'], isNull);
      expect(retRes['fineAmount'], 2000);

      final payRes = await DatabaseService.payMemberObligations('m1', 'Tunai');
      expect(payRes['error'], isNull);
      expect(payRes['paidAmount'], 4000);

      final aksi = await DatabaseService.recordVisitor('Budi', '5240411001');
      expect(aksi, 'Mengunjungi');

      expect(calls, containsAll([
        'POST /admin/register',
        'POST /admin/login',
        'POST /members',
        'POST /members/m1/borrow',
        'POST /members/m1/return/101',
        'POST /payments/obligations',
        'POST /scan-face',
      ]));
    });
  });
}
