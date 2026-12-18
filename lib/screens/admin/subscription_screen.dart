import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/database/firebase_service.dart';
import '../../core/utils/image_helper.dart';

class SubscriptionScreen extends StatefulWidget {
  const SubscriptionScreen({super.key});

  @override
  State<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends State<SubscriptionScreen> {
  final TextEditingController _searchController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  String _searchQuery = '';
  String _selectedFakultas = 'Semua';
  String _selectedProdi = 'Semua';
  String _billingFilter = 'Semua';
  String? _customQrisImagePath;
  int _refreshSeed = 0;
  Timer? _dueTicker;

  static const Map<String, List<String>> _fakultasProdiMap = {
    'Fakultas Sains & Teknologi': [
      'Arsitektur',
      'Informatika',
      'Perencanaan Wilayah & Kota',
      'Sains Data',
      'Sistem Informasi',
      'Teknik Elektro',
      'Teknik Industri',
      'Teknik Komputer',
      'Teknik Sipil',
    ],
    'Fakultas Bisnis & Humaniora': [
      'Akuntansi',
      'Bisnis Digital',
      'Hubungan Internasional',
      'Hukum',
      'Ilmu Komunikasi',
      'Manajemen',
      'Psikologi',
      'Sastra Inggris',
    ],
    'Program Vokasi (Diploma)': [
      'D3 Akuntansi',
      'D3 Sistem Informasi',
      'D4 Manajemen Informatika',
    ],
  };

  @override
  void initState() {
    super.initState();
    _dueTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dueTicker?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    await DatabaseService.refreshAll();
    if (mounted) {
      setState(() => _refreshSeed++);
    }
  }

  bool _matchesMemberFilter(Map<String, dynamic> member) {
    final nama = member['nama']?.toString().toLowerCase() ?? '';
    final npm = member['npm']?.toString().toLowerCase() ?? '';
    final prodiRaw = member['prodi']?.toString() ?? '';
    final prodiLower = prodiRaw.toLowerCase();
    final q = _searchQuery.toLowerCase();

    final matchesQuery = nama.contains(q) || npm.contains(q);

    bool matchesFakultas = true;
    if (_selectedFakultas != 'Semua') {
      final prodiList = _fakultasProdiMap[_selectedFakultas] ?? [];
      matchesFakultas = prodiList.any((p) => p.toLowerCase() == prodiLower);
    }

    final matchesProdi = _selectedProdi == 'Semua' ||
        prodiLower == _selectedProdi.toLowerCase();

    return matchesQuery && matchesFakultas && matchesProdi;
  }

  Future<void> _pickOrEditQrisImage({StateSetter? dialogSetState}) async {
    final picked = await _picker.pickImage(source: ImageSource.gallery);
    if (picked != null && mounted) {
      setState(() => _customQrisImagePath = picked.path);
      if (dialogSetState != null) {
        dialogSetState(() {});
      }
      AppNotification.show(
        context,
        'Gambar QRIS berhasil diperbarui!',
      );
    }
  }

  void _showQrisEditorSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 42,
                      height: 4,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD6DBE2),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Pengaturan Gambar QRIS',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Upload atau ganti barcode QRIS resmi perpustakaan untuk pembayaran iuran & denda.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Colors.grey),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      width: 210,
                      height: 210,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F8FA),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: const Color(0xFF145E53),
                          width: 1.4,
                        ),
                      ),
                      child: _customQrisImagePath != null &&
                              _customQrisImagePath!.isNotEmpty
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: ImageHelper.buildImage(
                                _customQrisImagePath,
                                fit: BoxFit.contain,
                                fallback: const Icon(
                                  Icons.qr_code_2_rounded,
                                  size: 130,
                                  color: Color(0xFF0F364E),
                                ),
                              ),
                            )
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.qr_code_2_rounded,
                                  size: 130,
                                  color: Color(0xFF0F364E),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'QRIS Default Sistem',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey,
                                  ),
                                ),
                              ],
                            ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        if (_customQrisImagePath != null) ...[
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFFC02227),
                                side:
                                    const BorderSide(color: Color(0xFFC02227)),
                                padding:
                                    const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('Hapus'),
                              onPressed: () {
                                setState(() => _customQrisImagePath = null);
                                setModalState(() {});
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                        ],
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF145E53),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(
                              Icons.upload_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                            label: Text(
                              _customQrisImagePath == null
                                  ? 'Upload Gambar QRIS'
                                  : 'Ganti Gambar QRIS',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            onPressed: () => _pickOrEditQrisImage(
                              dialogSetState: setModalState,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showFilterBottomSheet() {
    String tempFakultas = _selectedFakultas;
    String tempProdi = _selectedProdi;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final List<String> prodiDalamFakultas = tempFakultas == 'Semua'
                ? _fakultasProdiMap.values.expand((e) => e).toList()
                : (_fakultasProdiMap[tempFakultas] ?? []);

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.78,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: SafeArea(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFFD6DBE2),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Filter Tagihan Mahasiswa',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: Colors.black87,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() {
                              tempFakultas = 'Semua';
                              tempProdi = 'Semua';
                            });
                          },
                          child: const Text(
                            'Reset',
                            style: TextStyle(
                              color: Color(0xFFC02227),
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Berdasarkan Fakultas',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: ['Semua', ..._fakultasProdiMap.keys]
                                  .map((fak) {
                                final selected = tempFakultas == fak;
                                return ChoiceChip(
                                  label: Text(fak),
                                  selected: selected,
                                  selectedColor: const Color(0xFFEAF5F2),
                                  backgroundColor: const Color(0xFFF4F6F8),
                                  side: BorderSide(
                                    color: selected
                                        ? const Color(0xFF145E53)
                                        : Colors.transparent,
                                  ),
                                  labelStyle: TextStyle(
                                    color: selected
                                        ? const Color(0xFF145E53)
                                        : Colors.black87,
                                    fontWeight: selected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                  onSelected: (_) {
                                    setModalState(() {
                                      tempFakultas = fak;
                                      tempProdi = 'Semua';
                                    });
                                  },
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 18),
                            const Text(
                              'Berdasarkan Jurusan (Program Studi)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: ['Semua', ...prodiDalamFakultas]
                                  .map((prodi) {
                                final selected = tempProdi == prodi;
                                return ChoiceChip(
                                  label: Text(prodi),
                                  selected: selected,
                                  selectedColor: const Color(0xFFEAF5F2),
                                  backgroundColor: const Color(0xFFF4F6F8),
                                  side: BorderSide(
                                    color: selected
                                        ? const Color(0xFF145E53)
                                        : Colors.transparent,
                                  ),
                                  labelStyle: TextStyle(
                                    color: selected
                                        ? const Color(0xFF145E53)
                                        : Colors.black87,
                                    fontWeight: selected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                    fontSize: 12,
                                  ),
                                  onSelected: (_) {
                                    setModalState(() => tempProdi = prodi);
                                  },
                                );
                              }).toList(),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF145E53),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: () {
                          setState(() {
                            _selectedFakultas = tempFakultas;
                            _selectedProdi = tempProdi;
                          });
                          Navigator.pop(ctx);
                        },
                        child: const Text(
                          'Terapkan Filter',
                          style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showResetConfirmDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Reset Tagihan Semester?',
            style: TextStyle(fontWeight: FontWeight.bold)),
        content: const Text(
          'Semua anggota akan diubah statusnya menjadi Belum Lunas untuk memulai tagihan semester baru.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC02227),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await DatabaseService.resetSemesterSubscriptions();
                if (mounted) {
                  AppNotification.show(
                    context,
                    'Tagihan semester berhasil di-reset untuk seluruh anggota!',
                  );
                }
              } catch (e) {
                if (mounted) {
                  AppNotification.show(
                    context,
                    e.toString().replaceAll('Exception: ', ''),
                    backgroundColor: const Color(0xFFC02227),
                  );
                }
              }
            },
            child: const Text('Ya, Reset Semua',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showPaymentDetailModal(Map<String, dynamic> member) {
    final initialSummary = DatabaseService.getMemberBillingSummary(member);
    final bool hasSub = initialSummary['hasUnpaidSubscription'] == true;
    final int subAmount = initialSummary['subscriptionAmount'] as int? ?? 0;
    final int fineAmount = initialSummary['totalFineAmount'] as int? ?? 0;
    final List<Map<String, dynamic>> allFines =
        List<Map<String, dynamic>>.from(initialSummary['allFines'] as List);
    final List<Map<String, dynamic>> activeFines =
        List<Map<String, dynamic>>.from(initialSummary['activeFines'] as List);

    bool paySubscription = hasSub;
    bool payBookFines = fineAmount > 0;
    bool returnOverdueBooks = false;
    final foto = member['foto']?.toString() ?? '';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (modalContext, setModalState) {
            final int totalToPay =
                (paySubscription ? subAmount : 0) +
                (payBookFines ? fineAmount : 0);
            final bool canPay = totalToPay > 0;

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.88,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: SafeArea(
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Center(
                        child: Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD6DBE2),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      const Text(
                        'Rincian Pembayaran',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF7F8FA),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E4E8)),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: const Color(0xFFDCE8F5),
                              backgroundImage: foto.isNotEmpty
                                  ? (foto.startsWith('http')
                                      ? NetworkImage(foto)
                                      : (kIsWeb
                                          ? NetworkImage(foto)
                                          : FileImage(File(foto))
                                              as ImageProvider))
                                  : null,
                              child: foto.isEmpty
                                  ? const Icon(Icons.person,
                                      color: Color(0xFF1B4965))
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    member['nama'] ?? '-',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14),
                                  ),
                                  Text(
                                    'NPM: ${member['npm'] ?? '-'} • ${member['prodi'] ?? '-'}',
                                    style: const TextStyle(
                                        fontSize: 12, color: Color(0xFF757575)),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Rincian Item Tagihan
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDFEFE),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE2E4E8)),
                        ),
                        child: Material(
                          type: MaterialType.transparency,
                          child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Item Tagihan',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (hasSub)
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: const Color(0xFF145E53),
                                value: paySubscription,
                                onChanged: fineAmount > 0
                                    ? (v) => setModalState(
                                        () => paySubscription = v ?? true)
                                    : null,
                                title: const Text(
                                  'Iuran Perpustakaan Semester',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                secondary: Text(
                                  'Rp ${DatabaseService.formatRupiah(subAmount)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF145E53),
                                  ),
                                ),
                              ),
                            if (allFines.isNotEmpty) ...[
                              if (hasSub) const Divider(height: 12),
                              CheckboxListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                activeColor: const Color(0xFFC02227),
                                value: payBookFines,
                                onChanged: hasSub
                                    ? (v) => setModalState(
                                        () => payBookFines = v ?? true)
                                    : null,
                                title: Text(
                                  'Denda Keterlambatan (${allFines.length} buku)',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                secondary: Text(
                                  'Rp ${DatabaseService.formatRupiah(fineAmount)}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFC02227),
                                  ),
                                ),
                              ),
                              ...allFines.map((fine) {
                                final isActive =
                                    fine['source'] == 'active_borrow';
                                final amount = DatabaseService.parseRupiahAmount(
                                    fine['amount']);
                                return Padding(
                                  padding: const EdgeInsets.only(
                                      left: 12, right: 4, bottom: 6),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(
                                        Icons.menu_book_rounded,
                                        size: 14,
                                        color: Color(0xFFC02227),
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${fine['judul']} (${fine['late_text']} • ${isActive ? 'Belum dikembalikan' : 'Sudah dikembalikan'})',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFF555555),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        'Rp ${DatabaseService.formatRupiah(amount)}',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFFC02227),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                        ),
                      ),

                      if (activeFines.isNotEmpty && payBookFines) ...[
                        const SizedBox(height: 10),
                        Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFF8E1),
                            borderRadius: BorderRadius.circular(14),
                            border:
                                Border.all(color: const Color(0xFFFFE082)),
                          ),
                          child: Material(
                            type: MaterialType.transparency,
                            child: SwitchListTile(
                            dense: true,
                            activeThumbColor: const Color(0xFF145E53),
                            title: const Text(
                              'Sekaligus kembalikan buku terlambat',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: Colors.black87,
                              ),
                            ),
                            subtitle: const Text(
                              'Jika nonaktif, denda dilunasi dan tenggat buku diperpanjang 2 menit.',
                              style: TextStyle(
                                fontSize: 11,
                                color: Color(0xFF616161),
                              ),
                            ),
                            value: returnOverdueBooks,
                            onChanged: (val) =>
                                setModalState(() => returnOverdueBooks = val),
                          ),
                          ),
                        ),
                      ],

                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF5F2),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Total Pembayaran',
                              style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF145E53)),
                            ),
                            Text(
                              'Rp ${DatabaseService.formatRupiah(totalToPay)}',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF145E53),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Pilih Metode Pembayaran',
                        style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87),
                      ),
                      const SizedBox(height: 12),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: canPay
                            ? () {
                                Navigator.pop(bCtx);
                                _showQrisPaymentDialog(
                                  member,
                                  totalAmount: totalToPay,
                                  paySubscriptionFee: paySubscription,
                                  payBookFines: payBookFines,
                                  returnOverdueBooks: returnOverdueBooks,
                                );
                              }
                            : null,
                        child: Opacity(
                          opacity: canPay ? 1.0 : 0.45,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: const Color(0xFF145E53), width: 1.2),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF5F2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                      Icons.qr_code_scanner_rounded,
                                      color: Color(0xFF145E53),
                                      size: 24),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'QRIS (E-Wallet / M-Banking)',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Scan barcode instan GoPay, OVO, ShopeePay, BCA',
                                        style: TextStyle(
                                            fontSize: 11, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.arrow_forward_ios_rounded,
                                    size: 16, color: Colors.grey),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: canPay
                            ? () async {
                                Navigator.pop(bCtx);
                                await _processPayment(
                                  member,
                                  'Tunai',
                                  paySubscriptionFee: paySubscription,
                                  payBookFines: payBookFines,
                                  returnOverdueBooks: returnOverdueBooks,
                                );
                              }
                            : null,
                        child: Opacity(
                          opacity: canPay ? 1.0 : 0.45,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: const Color(0xFF145E53), width: 1.2),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF5F2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(Icons.payments_rounded,
                                      color: Color(0xFF145E53), size: 24),
                                ),
                                const SizedBox(width: 14),
                                const Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        'Tunai / Cash',
                                        style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 13.5),
                                      ),
                                      SizedBox(height: 2),
                                      Text(
                                        'Bayar langsung melalui kasir perpus',
                                        style: TextStyle(
                                            fontSize: 11, color: Colors.grey),
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(Icons.arrow_forward_ios_rounded,
                                    size: 16, color: Colors.grey),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showQrisPaymentDialog(
    Map<String, dynamic> member, {
    required int totalAmount,
    required bool paySubscriptionFee,
    required bool payBookFines,
    required bool returnOverdueBooks,
  }) {
    showDialog(
      context: context,
      builder: (qCtx) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            contentPadding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Pembayaran QRIS',
                      style:
                          TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                    ),
                    Row(
                      children: [
                        IconButton(
                          tooltip: 'Edit Gambar QRIS',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(
                            Icons.edit_rounded,
                            size: 20,
                            color: Color(0xFF145E53),
                          ),
                          onPressed: () => _pickOrEditQrisImage(
                            dialogSetState: setDialogState,
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton(
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          icon: const Icon(Icons.close, size: 20),
                          onPressed: () => Navigator.pop(qCtx),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${member['nama']} (${member['npm']})',
                  style: const TextStyle(fontSize: 12, color: Colors.grey),
                ),
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFE2E4E8)),
                  ),
                  child: Column(
                    children: [
                      if (_customQrisImagePath != null &&
                          _customQrisImagePath!.isNotEmpty)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: SizedBox(
                            width: 180,
                            height: 180,
                            child: ImageHelper.buildImage(
                              _customQrisImagePath,
                              fit: BoxFit.contain,
                              fallback: const Icon(
                                Icons.qr_code_2_rounded,
                                size: 160,
                                color: Color(0xFF0F364E),
                              ),
                            ),
                          ),
                        )
                      else
                        const Icon(
                          Icons.qr_code_2_rounded,
                          size: 160,
                          color: Color(0xFF0F364E),
                        ),
                      const SizedBox(height: 6),
                      Text(
                        'Rp ${DatabaseService.formatRupiah(totalAmount)}',
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF145E53)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF145E53),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      Navigator.pop(qCtx);
                      await _processPayment(
                        member,
                        'QRIS',
                        paySubscriptionFee: paySubscriptionFee,
                        payBookFines: payBookFines,
                        returnOverdueBooks: returnOverdueBooks,
                      );
                    },
                    child: const Text(
                      'Konfirmasi Pembayaran',
                      style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _processPayment(
    Map<String, dynamic> member,
    String method, {
    required bool paySubscriptionFee,
    required bool payBookFines,
    required bool returnOverdueBooks,
  }) async {
    final result = await DatabaseService.payMemberObligations(
      member['id']?.toString() ?? '',
      method,
      paySubscriptionFee: paySubscriptionFee,
      payBookFines: payBookFines,
      returnOverdueBooks: returnOverdueBooks,
    );
    if (!mounted) return;

    final err = result['error'] as String?;
    if (err != null) {
      AppNotification.show(
        context,
        err,
        backgroundColor: const Color(0xFFC02227),
      );
      return;
    }

    final paidAmount = result['paidAmount'] as int? ?? 0;
    final subPaid = result['subscriptionPaid'] as int? ?? 0;
    final finePaid = result['finePaid'] as int? ?? 0;

    final String label;
    if (subPaid > 0 && finePaid > 0) {
      label = 'Iuran & denda buku';
    } else if (finePaid > 0) {
      label = 'Denda buku';
    } else {
      label = 'Iuran';
    }

    AppNotification.show(
      context,
      '$label ${member['nama']} (Rp ${DatabaseService.formatRupiah(paidAmount)}) berhasil dilunasi via $method!',
    );
  }

  Widget _buildBillingCard(Map<String, dynamic> member) {
    final summary = DatabaseService.getMemberBillingSummary(member);
    final bool hasSub = summary['hasUnpaidSubscription'] == true;
    final int subAmount = summary['subscriptionAmount'] as int? ?? 0;
    final List<Map<String, dynamic>> allFines =
        List<Map<String, dynamic>>.from(summary['allFines'] as List);
    final int fineAmount = summary['totalFineAmount'] as int? ?? 0;
    final int totalDue = summary['totalDueAmount'] as int? ?? 0;
    final foto = member['foto']?.toString() ?? '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: const Color(0xFFDCE8F5),
                backgroundImage: foto.isNotEmpty
                    ? (foto.startsWith('http')
                        ? NetworkImage(foto)
                        : (kIsWeb
                            ? NetworkImage(foto)
                            : FileImage(File(foto)) as ImageProvider))
                    : null,
                child: foto.isEmpty
                    ? const Icon(Icons.person, color: Color(0xFF1B4965))
                    : null,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member['nama'] ?? '-',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'NPM: ${member['npm'] ?? '-'} • ${member['prodi'] ?? '-'}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Colors.grey,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (hasSub)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFDE8E8),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Iuran: Rp ${DatabaseService.formatRupiah(subAmount)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFC02227),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        if (fineAmount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFF3E0),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Denda (${allFines.length} buku): Rp ${DatabaseService.formatRupiah(fineAmount)}',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFE65100),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF145E53),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                onPressed: () => _showPaymentDetailModal(member),
                child: const Text(
                  'Bayar',
                  style: TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ],
          ),
          if (allFines.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8F5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: const Color(0xFFE65100).withValues(alpha: 0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...allFines.map((fine) {
                    final amount =
                        DatabaseService.parseRupiahAmount(fine['amount']);
                    final bool isActive = fine['source'] == 'active_borrow';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 3),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              '• ${fine['judul']} (${fine['late_text']}${isActive ? ' • Dipinjam' : ''})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF424242),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Rp ${DatabaseService.formatRupiah(amount)}',
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFC02227),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (hasSub) ...[
                    const Divider(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total Tagihan',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        Text(
                          'Rp ${DatabaseService.formatRupiah(totalDue)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFFC02227),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHistoryCard(Map<String, dynamic> record) {
    final items = (record['items'] as List?)?.join(', ') ?? 'Pembayaran';
    final amount = DatabaseService.parseRupiahAmount(record['amount']);
    final method = record['method']?.toString() ?? '-';
    final paidAt = DateTime.tryParse(record['paid_at']?.toString() ?? '');
    final timeStr = paidAt != null
        ? '${paidAt.hour.toString().padLeft(2, '0')}:${paidAt.minute.toString().padLeft(2, '0')}'
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF5F2),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: Color(0xFF145E53),
              size: 24,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record['nama']?.toString() ?? '-',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  'NPM: ${record['npm'] ?? '-'} • $method${timeStr.isNotEmpty ? ' • $timeStr' : ''}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                const SizedBox(height: 3),
                Text(
                  items,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF333333),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Rp ${DatabaseService.formatRupiah(amount)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF145E53),
                ),
              ),
              const SizedBox(height: 2),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFFE6F4EA),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Lunas',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF145E53),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasActiveFilter =
        _selectedFakultas != 'Semua' || _selectedProdi != 'Semua';

    return Scaffold(
      backgroundColor: const Color(0xFF0F364E),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF0F364E), Color(0xFF145E53)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Image.asset(
                      'assets/logo.png',
                      height: 32,
                      errorBuilder: (context, error, stackTrace) => const Text(
                        'Visura',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const Text(
                      'Pembayaran',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF7F8FA),
                    borderRadius: BorderRadius.only(
                      topLeft: Radius.circular(32),
                      topRight: Radius.circular(32),
                    ),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: const Color(0xFFE2E4E8),
                                    width: 1.2,
                                  ),
                                ),
                                child: TextField(
                                  controller: _searchController,
                                  textAlignVertical: TextAlignVertical.center,
                                  onChanged: (val) =>
                                      setState(() => _searchQuery = val.trim()),
                                  decoration: const InputDecoration(
                                    isDense: true,
                                    hintText: 'Cari Nama / NPM Mahasiswa',
                                    hintStyle: TextStyle(
                                      color: Color(0xFF9E9E9E),
                                      fontSize: 13.5,
                                    ),
                                    border: InputBorder.none,
                                    contentPadding: EdgeInsets.only(left: 20),
                                    suffixIcon: Padding(
                                      padding: EdgeInsets.only(right: 14),
                                      child: Icon(
                                        Icons.search,
                                        color: Color(0xFF757575),
                                        size: 24,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: _showFilterBottomSheet,
                              child: Container(
                                height: 48,
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: hasActiveFilter
                                      ? const Color(0xFF145E53)
                                      : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: hasActiveFilter
                                        ? const Color(0xFF145E53)
                                        : const Color(0xFFE2E4E8),
                                    width: 1.2,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.filter_alt_outlined,
                                      color: hasActiveFilter
                                          ? Colors.white
                                          : const Color(0xFF145E53),
                                      size: 21,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Filter',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: hasActiveFilter
                                            ? Colors.white
                                            : const Color(0xFF145E53),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      if (hasActiveFilter)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'Filter: ${_selectedProdi != 'Semua' ? _selectedProdi : _selectedFakultas}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF145E53),
                                  ),
                                ),
                              ),
                              GestureDetector(
                                onTap: () => setState(() {
                                  _selectedFakultas = 'Semua';
                                  _selectedProdi = 'Semua';
                                }),
                                child: const Text(
                                  'Hapus',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFFC02227),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      const SizedBox(height: 12),

                      // Tombol Reset Semester + Tombol Input/Edit Gambar QRIS
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: Row(
                          children: [
                            Expanded(
                              flex: 12,
                              child: InkWell(
                                onTap: _showResetConfirmDialog,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF1F0),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                        color: const Color(0xFFFFA39E)),
                                  ),
                                  child: const Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.restart_alt_rounded,
                                        color: Color(0xFFC02227),
                                        size: 18,
                                      ),
                                      SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          'Reset Semester',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: Color(0xFFC02227),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              flex: 11,
                              child: InkWell(
                                onTap: _showQrisEditorSheet,
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEAF5F2),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                        color: const Color(0xFF145E53)),
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Icon(
                                        Icons.qr_code_2_rounded,
                                        color: Color(0xFF145E53),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          _customQrisImagePath == null
                                              ? 'Input QRIS'
                                              : 'Edit QRIS',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xFF145E53),
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Filter Jenis Tagihan: Semua, Iuran, Denda, Riwayat
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: ['Semua', 'Iuran', 'Denda', 'Riwayat']
                                .map((tab) {
                              final selected = _billingFilter == tab;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(tab),
                                  selected: selected,
                                  selectedColor: const Color(0xFF145E53),
                                  backgroundColor: Colors.white,
                                  side: BorderSide(
                                    color: selected
                                        ? const Color(0xFF145E53)
                                        : const Color(0xFFE2E4E8),
                                  ),
                                  labelStyle: TextStyle(
                                    color: selected
                                        ? Colors.white
                                        : const Color(0xFF424242),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  onSelected: (_) =>
                                      setState(() => _billingFilter = tab),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),

                      Expanded(
                        child: _billingFilter == 'Riwayat'
                            ? StreamBuilder<List<Map<String, dynamic>>>(
                                key: ValueKey('history_stream_$_refreshSeed'),
                                stream: DatabaseService.getPaymentHistory(),
                                builder: (context, snapshot) {
                                  final history = snapshot.data ?? [];
                                  final filtered = history
                                      .where(_matchesMemberFilter)
                                      .toList();

                                  return RefreshIndicator(
                                    color: const Color(0xFF145E53),
                                    onRefresh: _handleRefresh,
                                    child: filtered.isEmpty
                                        ? ListView(
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            children: const [
                                              SizedBox(height: 100),
                                              Center(
                                                child: Text(
                                                  'Belum ada riwayat pembayaran.',
                                                  style: TextStyle(
                                                      color: Colors.grey),
                                                ),
                                              ),
                                            ],
                                          )
                                        : ListView.builder(
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            padding: const EdgeInsets.fromLTRB(
                                                20, 0, 20, 30),
                                            itemCount: filtered.length,
                                            itemBuilder: (context, index) =>
                                                _buildHistoryCard(
                                                    filtered[index]),
                                          ),
                                  );
                                },
                              )
                            : StreamBuilder<List<Map<String, dynamic>>>(
                                key: ValueKey('unpaid_stream_$_refreshSeed'),
                                stream: DatabaseService.getMembers(),
                                builder: (context, snapshot) {
                                  final members = snapshot.data ?? [];
                                  final filtered = members.where((m) {
                                    if (!_matchesMemberFilter(m)) return false;
                                    final summary =
                                        DatabaseService.getMemberBillingSummary(
                                            m);
                                    if (summary['hasAnyDue'] != true) {
                                      return false;
                                    }
                                    if (_billingFilter == 'Iuran') {
                                      return summary['hasUnpaidSubscription'] ==
                                          true;
                                    }
                                    if (_billingFilter == 'Denda') {
                                      return (summary['totalFineAmount']
                                              as int) >
                                          0;
                                    }
                                    return true;
                                  }).toList();

                                  final String emptyMessage;
                                  if (_billingFilter == 'Denda') {
                                    emptyMessage =
                                        'Tidak ada denda keterlambatan buku.';
                                  } else if (_billingFilter == 'Iuran') {
                                    emptyMessage =
                                        'Tidak ada tunggakan iuran.';
                                  } else {
                                    emptyMessage =
                                        'Tidak ada tunggakan iuran atau denda.';
                                  }

                                  return RefreshIndicator(
                                    color: const Color(0xFF145E53),
                                    onRefresh: _handleRefresh,
                                    child: filtered.isEmpty
                                        ? ListView(
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            children: [
                                              const SizedBox(height: 100),
                                              Center(
                                                child: Text(
                                                  emptyMessage,
                                                  style: const TextStyle(
                                                      color: Colors.grey),
                                                ),
                                              ),
                                            ],
                                          )
                                        : ListView.builder(
                                            physics:
                                                const AlwaysScrollableScrollPhysics(),
                                            padding: const EdgeInsets.fromLTRB(
                                                20, 0, 20, 30),
                                            itemCount: filtered.length,
                                            itemBuilder: (context, index) =>
                                                _buildBillingCard(
                                                    filtered[index]),
                                          ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
