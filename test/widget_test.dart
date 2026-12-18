import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
