import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../../core/database/firebase_service.dart';
import '../../core/utils/image_helper.dart';
import 'camera_capture_screen.dart';

class BookDetailScreen extends StatefulWidget {
  final Map<String, dynamic> book;

  const BookDetailScreen({super.key, required this.book});

  @override
  State<BookDetailScreen> createState() => _BookDetailScreenState();
}

class _BookDetailScreenState extends State<BookDetailScreen> {
  late Map<String, dynamic> _currentBook;
  final TextEditingController _searchMemberController = TextEditingController();
  String? _selectedMemberId;
  Timer? _dueTicker;

  static const List<String> _daftarKategori = [
    '-',
    'Arsitektur & Desain',
    'Ekonomi & Bisnis',
    'Ensiklopedia & Referensi',
    'Hukum',
    'Informatika & Komputer',
    'Komunikasi & Media',
    'Psikologi & Humaniora',
    'Sains & Teknologi',
    'Sastra & Fiksi',
    'Sosial & Politik',
    'Teknik & Rekayasa',
    'Tugas Akhir / Skripsi',
    'Umum',
  ];

  late final List<String> _daftarTahun = [
    '-',
    ...List.generate(
      DateTime.now().year - 1989,
      (index) => '${DateTime.now().year - index}',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _currentBook = Map<String, dynamic>.from(widget.book);
    _dueTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _dueTicker?.cancel();
    _searchMemberController.dispose();
    super.dispose();
  }

  void _showEnlargedCover(String cover) {
    if (cover.isEmpty) return;

    showVisuraDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: InteractiveViewer(
                  maxScale: 4.0,
                  child: ImageHelper.buildImage(
                    cover,
                    fit: BoxFit.contain,
                    fallback: const Padding(
                      padding: EdgeInsets.all(32),
                      child: Icon(
                        Icons.menu_book_rounded,
                        color: Colors.white54,
                        size: 56,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white, size: 22),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _handleBorrow(Map<String, dynamic> member) async {
    final err = await DatabaseService.borrowBookToMember(
      member['id']?.toString() ?? '',
      _currentBook,
    );
    if (!mounted) return;

    if (err != null) {
      AppNotification.show(
        context,
        err,
        backgroundColor: const Color(0xFFC02227),
      );
    } else {
      AppNotification.show(
        context,
        'Buku berhasil dipinjamkan ke ${member['nama']}! (Tenggat: 2 menit)',
      );
      setState(() {});
    }
  }

  Future<void> _handleReturn(Map<String, dynamic> member) async {
    final result = await DatabaseService.returnBook(
      member['id']?.toString() ?? '',
      _currentBook['kode']?.toString() ?? '',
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

    final fineAmount = result['fineAmount'] as int? ?? 0;
    if (fineAmount > 0) {
      AppNotification.show(
        context,
        'Buku dikembalikan terlambat! Denda Rp ${DatabaseService.formatRupiah(fineAmount)} tercatat di menu Pembayaran.',
        backgroundColor: const Color(0xFFC02227),
        duration: const Duration(seconds: 4),
      );
    } else {
      AppNotification.show(
        context,
        'Buku berhasil dikembalikan oleh ${member['nama']}!',
      );
    }
    setState(() {});
  }

  void _openEditDialog() {
    final judulCtrl = TextEditingController(text: _currentBook['judul']);
    final kodeCtrl = TextEditingController(text: _currentBook['kode']);
    final penulisCtrl = TextEditingController(text: _currentBook['penulis']);
    final deskripsiCtrl =
        TextEditingController(text: _currentBook['deskripsi']);

    final rawKategori = _currentBook['kategori']?.toString() ?? '-';
    String selectedKategori = rawKategori.isEmpty ? '-' : rawKategori;
    final List<String> kategoriOptions =
        _daftarKategori.contains(selectedKategori)
            ? _daftarKategori
            : [selectedKategori, ..._daftarKategori];

    final rawTahun = _currentBook['tahun_terbit']?.toString() ?? '-';
    String selectedTahun = rawTahun.isEmpty ? '-' : rawTahun;
    final List<String> tahunOptions = _daftarTahun.contains(selectedTahun)
        ? _daftarTahun
        : [selectedTahun, ..._daftarTahun];

    String editCover = _currentBook['cover']?.toString() ?? '';

    showVisuraDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (modalContext, setModalState) {
          void pickCoverOption() {
            showModalBottomSheet(
              context: modalContext,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              builder: (bCtx) => SafeArea(
                child: Wrap(
                  children: [
                    ListTile(
                      leading: const Icon(
                        Icons.camera_alt_rounded,
                        color: Color(0xFF145E53),
                      ),
                      title: const Text('Buka Kamera Langsung'),
                      onTap: () async {
                        Navigator.pop(bCtx);
                        final photoPath = await Navigator.push<String>(
                          modalContext,
                          VisuraRoute(
                            page: const CameraCaptureScreen(),
                            type: VisuraTransitionType.slideUp,
                          ),
                        );
                        if (photoPath != null && modalContext.mounted) {
                          setModalState(() => editCover = photoPath);
                        }
                      },
                    ),
                    ListTile(
                      leading: const Icon(
                        Icons.folder_open_rounded,
                        color: Color(0xFF145E53),
                      ),
                      title: const Text('Pilih dari File / Galeri'),
                      onTap: () async {
                        Navigator.pop(bCtx);
                        final picked = await ImagePicker()
                            .pickImage(source: ImageSource.gallery);
                        if (picked != null && modalContext.mounted) {
                          setModalState(() => editCover = picked.path);
                        }
                      },
                    ),
                  ],
                ),
              ),
            );
          }

          return AlertDialog(
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Text(
              'Edit Informasi Buku',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  VisuraPressScale(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: pickCoverOption,
                      child: Container(
                        height: 100,
                        width: 90,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF2F5),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF145E53),
                            width: 1.5,
                          ),
                        ),
                        child: editCover.isNotEmpty
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: ImageHelper.buildImage(
                                  editCover,
                                  fit: BoxFit.cover,
                                  fallback: const Icon(
                                    Icons.menu_book_rounded,
                                    color: Color(0xFF145E53),
                                    size: 32,
                                  ),
                                ),
                              )
                            : const Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.camera_alt,
                                    color: Color(0xFF145E53),
                                    size: 28,
                                  ),
                                  SizedBox(height: 4),
                                  Text(
                                    'Ubah Cover',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF145E53),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: judulCtrl,
                    decoration: const InputDecoration(labelText: 'Judul Buku'),
                  ),
                  TextField(
                    controller: kodeCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: const InputDecoration(labelText: 'Kode Buku'),
                  ),
                  TextField(
                    controller: penulisCtrl,
                    decoration: const InputDecoration(labelText: 'Penulis'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: selectedKategori,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Kategori'),
                    items: kategoriOptions.map((String kat) {
                      return DropdownMenuItem<String>(
                        value: kat,
                        child: Text(
                          kat,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedKategori = val);
                      }
                    },
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: selectedTahun,
                    isExpanded: true,
                    decoration:
                        const InputDecoration(labelText: 'Tahun Terbit'),
                    items: tahunOptions.map((String thn) {
                      return DropdownMenuItem<String>(
                        value: thn,
                        child: Text(
                          thn,
                          style: const TextStyle(fontSize: 14),
                        ),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedTahun = val);
                      }
                    },
                  ),
                  TextField(
                    controller: deskripsiCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(labelText: 'Deskripsi'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Batal', style: TextStyle(color: Colors.grey)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF145E53),
                ),
                onPressed: () async {
                  final updated = {
                    'judul': judulCtrl.text.trim(),
                    'kode': kodeCtrl.text.trim(),
                    'penulis': penulisCtrl.text.trim(),
                    'kategori': selectedKategori,
                    'tahun_terbit': selectedTahun,
                    'deskripsi': deskripsiCtrl.text.trim(),
                    'cover': editCover,
                  };
                  try {
                    await DatabaseService.updateBook(
                        _currentBook['id'], updated);
                    if (!mounted) return;
                    setState(() => _currentBook.addAll(updated));
                    if (ctx.mounted) {
                      Navigator.pop(ctx);
                    }
                    AppNotification.show(context, 'Buku berhasil diperbarui!');
                  } catch (e) {
                    if (!mounted) return;
                    AppNotification.show(
                      context,
                      e.toString().replaceFirst('Exception: ', ''),
                      backgroundColor: const Color(0xFFC02227),
                    );
                  }
                },
                child: const Text(
                  'Simpan',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _deleteBook() async {
    final confirm = await showVisuraDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: const Text(
          'Hapus Buku',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Yakin ingin menghapus "${_currentBook['judul']}" dari katalog perpustakaan?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Batal', style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFC02227),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await DatabaseService.deleteBook(_currentBook['id']);
        if (!mounted) return;
        AppNotification.show(
          context,
          'Buku telah dihapus dari perpustakaan.',
          backgroundColor: const Color(0xFFC02227),
        );
        Navigator.pop(context);
      } catch (e) {
        if (!mounted) return;
        AppNotification.show(
          context,
          e.toString().replaceAll('Exception: ', ''),
          backgroundColor: const Color(0xFFC02227),
        );
      }
    }
  }

  Widget _buildEligibilityBanner({
    required Map<String, dynamic> member,
    required bool isLunas,
    required bool isBorrowed,
    required Map<String, dynamic>? activeBorrowDue,
    required int unpaidFinesTotal,
  }) {
    if (isBorrowed && activeBorrowDue != null) {
      final bool isOverdue = activeBorrowDue['isOverdue'] == true;
      final int fineAmount = activeBorrowDue['fineAmount'] as int? ?? 0;
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isOverdue
              ? const Color(0xFFFDE8E8)
              : const Color(0xFFEAF5F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isOverdue
                ? const Color(0xFFC02227).withValues(alpha: 0.4)
                : const Color(0xFF145E53).withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isOverdue
                  ? Icons.warning_amber_rounded
                  : Icons.menu_book_rounded,
              color: isOverdue
                  ? const Color(0xFFC02227)
                  : const Color(0xFF145E53),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                isOverdue
                    ? 'Peminjaman oleh ${member['nama']} telah melewati masa tenggat 2 menit. Denda aktif: Rp ${DatabaseService.formatRupiah(fineAmount)} (muncul di menu Pembayaran).'
                    : '${member['nama']} sedang meminjam buku ini (${activeBorrowDue['text']}).',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isOverdue
                      ? const Color(0xFFC02227)
                      : const Color(0xFF145E53),
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (!isLunas) {
      return Container(
        width: double.infinity,
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFDE8E8),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: const Color(0xFFC02227).withValues(alpha: 0.45),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              color: Color(0xFFC02227),
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Tidak dapat meminjam buku: ${member['nama']} belum membayar iuran perpustakaan. Lunasi iuran di menu Pembayaran terlebih dahulu.',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFC02227),
                  height: 1.35,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEAF5F2),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFF145E53).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            color: Color(0xFF145E53),
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${member['nama']} terdaftar & iuran lunas. Siap meminjam (tenggat 2 menit).',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF145E53),
                    height: 1.35,
                  ),
                ),
                if (unpaidFinesTotal > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Catatan: Terdapat tunggakan denda Rp ${DatabaseService.formatRupiah(unpaidFinesTotal)} di menu Pembayaran.',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cover = _currentBook['cover']?.toString() ?? '';
    final bookKode = _currentBook['kode']?.toString() ?? '';
    final heroTag = 'book_cover_${_currentBook['id'] ?? bookKode}';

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
                padding: const EdgeInsets.fromLTRB(16, 10, 20, 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    VisuraPressScale(
                      pressedScale: 0.88,
                      child: IconButton(
                        icon: const Icon(
                          Icons.arrow_back,
                          color: Colors.white,
                          size: 26,
                        ),
                        onPressed: () => Navigator.pop(context),
                      ),
                    ),
                    const Text(
                      'Detail Buku',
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
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 36),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        VisuraEntrance(
                          delay: const Duration(milliseconds: 50),
                          child: Container(
                            padding: const EdgeInsets.all(18),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x0C000000),
                                  blurRadius: 10,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                VisuraPressScale(
                                  pressedScale: 0.94,
                                  child: GestureDetector(
                                    onTap: () => _showEnlargedCover(cover),
                                    child: Stack(
                                      alignment: Alignment.bottomRight,
                                      children: [
                                        Hero(
                                          tag: heroTag,
                                          child: Container(
                                            width: 95,
                                            height: 110,
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFE9EDF2),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              boxShadow: const [
                                                BoxShadow(
                                                  color: Colors.black12,
                                                  blurRadius: 6,
                                                  offset: Offset(0, 2),
                                                ),
                                              ],
                                            ),
                                            child: cover.isNotEmpty
                                                ? ClipRRect(
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            12),
                                                    child: ImageHelper.buildImage(
                                                      cover,
                                                      fit: BoxFit.cover,
                                                      fallback: const Icon(
                                                        Icons.menu_book_rounded,
                                                        size: 52,
                                                        color:
                                                            Color(0xFF145E53),
                                                      ),
                                                    ),
                                                  )
                                                : const Icon(
                                                    Icons.menu_book_rounded,
                                                    size: 52,
                                                    color: Color(0xFF145E53),
                                                  ),
                                          ),
                                        ),
                                        if (cover.isNotEmpty)
                                          Container(
                                            padding: const EdgeInsets.all(4),
                                            margin: const EdgeInsets.all(4),
                                            decoration: const BoxDecoration(
                                              color: Colors.black54,
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(
                                              Icons.zoom_in,
                                              color: Colors.white,
                                              size: 16,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 18),
                                _buildDetailRow(
                                    'Judul', _currentBook['judul'] ?? '-'),
                                _buildDetailRow(
                                    'Kode', _currentBook['kode'] ?? '-'),
                                _buildDetailRow(
                                    'Penulis', _currentBook['penulis'] ?? '-'),
                                _buildDetailRow('Kategori',
                                    _currentBook['kategori'] ?? '-'),
                                _buildDetailRow('Tahun',
                                    _currentBook['tahun_terbit'] ?? '-'),
                                _buildDetailRow(
                                  'Deskripsi',
                                  _currentBook['deskripsi'] ?? '-',
                                  isMultiLine: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 22),

                        StreamBuilder<List<Map<String, dynamic>>>(
                          stream: DatabaseService.getMembers(),
                          builder: (context, snapshot) {
                            final members = snapshot.data ?? [];
                            final borrowers =
                                DatabaseService.getBorrowersOfBook(bookKode);

                            Map<String, dynamic>? selectedMember;
                            if (_selectedMemberId != null) {
                              for (final m in members) {
                                if (m['id']?.toString() == _selectedMemberId) {
                                  selectedMember = m;
                                  break;
                                }
                              }
                            }

                            bool isCurrentBookBorrowedBySelected = false;
                            Map<String, dynamic>? activeBorrowDue;
                            bool isSelectedMemberLunas = false;
                            int selectedUnpaidFinesTotal = 0;

                            if (selectedMember != null) {
                              isSelectedMemberLunas =
                                  DatabaseService.isMemberSubscriptionPaid(
                                      selectedMember);
                              selectedUnpaidFinesTotal =
                                  DatabaseService.getMemberBillingSummary(
                                          selectedMember)['totalFineAmount']
                                      as int;

                              final raw =
                                  selectedMember['borrowed_books'] as List? ??
                                      [];
                              for (final item in raw) {
                                if (item is Map &&
                                    item['kode']?.toString() == bookKode) {
                                  isCurrentBookBorrowedBySelected = true;
                                  activeBorrowDue =
                                      DatabaseService.checkBorrowDueStatus(
                                    Map<String, dynamic>.from(item),
                                  );
                                  break;
                                }
                              }
                            }

                            final q = _searchMemberController.text
                                .trim()
                                .toLowerCase();
                            final filtered = members.where((m) {
                              final nama =
                                  m['nama']?.toString().toLowerCase() ?? '';
                              final npm =
                                  m['npm']?.toString().toLowerCase() ?? '';
                              return nama.contains(q) || npm.contains(q);
                            }).toList();

                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                VisuraEntrance(
                                  delay: const Duration(milliseconds: 120),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Sedang Dipinjam Oleh:',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Container(
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                              color: const Color(0xFFE2E4E8)),
                                        ),
                                        child: Material(
                                          type: MaterialType.transparency,
                                          child: AnimatedSwitcher(
                                          duration:
                                              const Duration(milliseconds: 240),
                                          child: borrowers.isEmpty
                                              ? const Padding(
                                                  key: ValueKey('no_borrowers'),
                                                  padding: EdgeInsets.all(16.0),
                                                  child: Center(
                                                    child: Text(
                                                      'Belum ada yang meminjam buku ini.',
                                                      style: TextStyle(
                                                        color: Colors.grey,
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ),
                                                )
                                              : ListView.separated(
                                                  key: ValueKey(
                                                      'borrowers_${borrowers.length}'),
                                                  shrinkWrap: true,
                                                  physics:
                                                      const NeverScrollableScrollPhysics(),
                                                  itemCount: borrowers.length,
                                                  separatorBuilder: (_, __) =>
                                                      const Divider(height: 1),
                                                  itemBuilder: (ctx, i) {
                                                    final b = borrowers[i];
                                                    final bool isOverdue =
                                                        b['isOverdue'] == true;
                                                    final int fineAmount =
                                                        b['fineAmount']
                                                                as int? ??
                                                            0;
                                                    return ListTile(
                                                      onTap: () {
                                                        final id = b['member_id']
                                                            ?.toString();
                                                        if (id != null) {
                                                          setState(() =>
                                                              _selectedMemberId =
                                                                  id);
                                                        }
                                                      },
                                                      leading:
                                                          const CircleAvatar(
                                                        backgroundColor:
                                                            Color(0xFFDCE8F5),
                                                        child: Icon(
                                                          Icons.person,
                                                          color:
                                                              Color(0xFF145E53),
                                                        ),
                                                      ),
                                                      title: Text(
                                                        b['nama']?.toString() ??
                                                            '-',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          fontSize: 13,
                                                        ),
                                                      ),
                                                      subtitle: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        children: [
                                                          Text(
                                                            'NPM: ${b['npm']} • ${b['prodi']}',
                                                            style:
                                                                const TextStyle(
                                                                    fontSize:
                                                                        11),
                                                          ),
                                                          if (isOverdue &&
                                                              fineAmount > 0)
                                                            Text(
                                                              'Denda: Rp ${DatabaseService.formatRupiah(fineAmount)}',
                                                              style:
                                                                  const TextStyle(
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                                color: Color(
                                                                    0xFFC02227),
                                                              ),
                                                            ),
                                                        ],
                                                      ),
                                                      trailing: Container(
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 10,
                                                          vertical: 4,
                                                        ),
                                                        decoration:
                                                            BoxDecoration(
                                                          color: isOverdue
                                                              ? const Color(
                                                                  0xFFFDE8E8)
                                                              : const Color(
                                                                  0xFFE6F4EA),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(12),
                                                        ),
                                                        child: Text(
                                                          b['status_tenggat']
                                                                  ?.toString() ??
                                                              '-',
                                                          style: TextStyle(
                                                            color: isOverdue
                                                                ? const Color(
                                                                    0xFFC02227)
                                                                : const Color(
                                                                    0xFF145E53),
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            fontSize: 11,
                                                          ),
                                                        ),
                                                      ),
                                                    );
                                                  },
                                                ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 24),

                                VisuraEntrance(
                                  delay: const Duration(milliseconds: 180),
                                  child: Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                        color: const Color(0xFF145E53),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Peminjaman & Pengembalian Buku',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                            color: Colors.black87,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        const Text(
                                          'Syarat pinjam: Mahasiswa terdaftar & iuran lunas • Tenggat: 2 menit',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: Color(0xFF616161),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        TextField(
                                          controller: _searchMemberController,
                                          onChanged: (val) => setState(() {}),
                                          decoration: const InputDecoration(
                                            hintText:
                                                'Cari Nama / NPM Mahasiswa...',
                                            prefixIcon: Icon(Icons.search),
                                            border: OutlineInputBorder(
                                              borderRadius: BorderRadius.all(
                                                  Radius.circular(12)),
                                            ),
                                            isDense: true,
                                          ),
                                        ),
                                        const SizedBox(height: 10),
                                        if (members.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                                vertical: 14),
                                            child: Center(
                                              child: Text(
                                                'Belum ada mahasiswa yang terdaftar.\nSilakan daftarkan mahasiswa di menu Anggota terlebih dahulu.',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.grey,
                                                  height: 1.4,
                                                ),
                                              ),
                                            ),
                                          )
                                        else if (filtered.isEmpty)
                                          const Padding(
                                            padding: EdgeInsets.symmetric(
                                                vertical: 14),
                                            child: Center(
                                              child: Text(
                                                'Mahasiswa belum terdaftar sebagai anggota perpustakaan.',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  color: Color(0xFFC02227),
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          )
                                        else
                                          Container(
                                            constraints: const BoxConstraints(
                                                maxHeight: 170),
                                            child: ListView.builder(
                                              shrinkWrap: true,
                                              itemCount: filtered.length,
                                              itemBuilder: (ctx, i) {
                                                final m = filtered[i];
                                                final memberId =
                                                    m['id']?.toString();
                                                final isSel =
                                                    _selectedMemberId ==
                                                        memberId;
                                                final bool mLunas =
                                                    DatabaseService
                                                        .isMemberSubscriptionPaid(
                                                            m);
                                                final mBorrowed = (m[
                                                            'borrowed_books']
                                                        as List? ??
                                                    [])
                                                    .any((b) =>
                                                        b is Map &&
                                                        b['kode']?.toString() ==
                                                            bookKode);

                                                return AnimatedContainer(
                                                  duration: const Duration(
                                                      milliseconds: 180),
                                                  margin: const EdgeInsets.only(
                                                      bottom: 4),
                                                  decoration: BoxDecoration(
                                                    color: isSel
                                                        ? const Color(
                                                            0xFFEAF5F2)
                                                        : Colors.transparent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            10),
                                                  ),
                                                  child: Material(
                                                    type: MaterialType
                                                        .transparency,
                                                    child: ListTile(
                                                      dense: true,
                                                      selected: isSel,
                                                      title: Text(
                                                        m['nama']?.toString() ??
                                                            '-',
                                                        style: const TextStyle(
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                      subtitle: Text(
                                                        'NPM: ${m['npm'] ?? '-'} • ${m['prodi'] ?? '-'}',
                                                        style: const TextStyle(
                                                            fontSize: 11),
                                                      ),
                                                      trailing: Container(
                                                        padding: const EdgeInsets
                                                            .symmetric(
                                                          horizontal: 8,
                                                          vertical: 4,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color: mBorrowed
                                                              ? const Color(
                                                                  0xFFE8F0FE)
                                                              : (mLunas
                                                                  ? const Color(
                                                                      0xFFE6F4EA)
                                                                  : const Color(
                                                                      0xFFFDE8E8)),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(8),
                                                        ),
                                                        child: Text(
                                                          mBorrowed
                                                              ? 'Meminjam'
                                                              : (mLunas
                                                                  ? 'Iuran Lunas'
                                                                  : 'Belum Iuran'),
                                                          style: TextStyle(
                                                            fontSize: 10.5,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                            color: mBorrowed
                                                                ? const Color(
                                                                    0xFF1A73E8)
                                                                : (mLunas
                                                                    ? const Color(
                                                                        0xFF145E53)
                                                                    : const Color(
                                                                        0xFFC02227)),
                                                          ),
                                                        ),
                                                      ),
                                                      onTap: () => setState(
                                                        () => _selectedMemberId =
                                                            memberId,
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        AnimatedSize(
                                          duration:
                                              const Duration(milliseconds: 240),
                                          curve: Curves.easeOutCubic,
                                          child: selectedMember != null
                                              ? Column(
                                                  children: [
                                                    _buildEligibilityBanner(
                                                      member: selectedMember,
                                                      isLunas:
                                                          isSelectedMemberLunas,
                                                      isBorrowed:
                                                          isCurrentBookBorrowedBySelected,
                                                      activeBorrowDue:
                                                          activeBorrowDue,
                                                      unpaidFinesTotal:
                                                          selectedUnpaidFinesTotal,
                                                    ),
                                                    Padding(
                                                      padding:
                                                          const EdgeInsets.only(
                                                              top: 12),
                                                      child: Row(
                                                        children: [
                                                          Expanded(
                                                            child:
                                                                VisuraPressScale(
                                                              child:
                                                                  ElevatedButton.icon(
                                                                style: ElevatedButton
                                                                    .styleFrom(
                                                                  backgroundColor: isCurrentBookBorrowedBySelected
                                                                      ? Colors
                                                                          .grey
                                                                          .shade300
                                                                      : (isSelectedMemberLunas
                                                                          ? const Color(0xFF145E53)
                                                                          : const Color(0xFF9E9E9E)),
                                                                ),
                                                                icon: Icon(
                                                                  isSelectedMemberLunas ||
                                                                          isCurrentBookBorrowedBySelected
                                                                      ? Icons
                                                                          .menu_book_rounded
                                                                      : Icons
                                                                          .lock_outline_rounded,
                                                                  color: Colors
                                                                      .white,
                                                                  size: 17,
                                                                ),
                                                                onPressed:
                                                                    !isCurrentBookBorrowedBySelected
                                                                        ? () =>
                                                                            _handleBorrow(selectedMember!)
                                                                        : null,
                                                                label:
                                                                    const Text(
                                                                  'Pinjamkan',
                                                                  style:
                                                                      TextStyle(
                                                                    color: Colors
                                                                        .white,
                                                                  ),
                                                                ),
                                                              ),
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                              width: 10),
                                                          Expanded(
                                                            child:
                                                                VisuraPressScale(
                                                              child:
                                                                  OutlinedButton(
                                                                onPressed:
                                                                    isCurrentBookBorrowedBySelected
                                                                        ? () =>
                                                                            _handleReturn(selectedMember!)
                                                                        : null,
                                                                child: const Text(
                                                                    'Kembalikan'),
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                )
                                              : const SizedBox.shrink(),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                        const SizedBox(height: 26),

                        VisuraEntrance(
                          delay: const Duration(milliseconds: 240),
                          child: Column(
                            children: [
                              VisuraPressScale(
                                child: Container(
                                  width: double.infinity,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(24),
                                    gradient: const LinearGradient(
                                      colors: [
                                        Color(0xFF0F364E),
                                        Color(0xFF145E53),
                                      ],
                                    ),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Colors.black26,
                                        blurRadius: 6,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.edit,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Edit Buku',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    onPressed: _openEditDialog,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              VisuraPressScale(
                                child: Container(
                                  width: double.infinity,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFC02227),
                                    borderRadius: BorderRadius.circular(24),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x33C02227),
                                        blurRadius: 6,
                                        offset: Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: Colors.transparent,
                                      shadowColor: Colors.transparent,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(24),
                                      ),
                                    ),
                                    icon: const Icon(
                                      Icons.delete,
                                      color: Colors.white,
                                      size: 18,
                                    ),
                                    label: const Text(
                                      'Hapus Buku',
                                      style: TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                      ),
                                    ),
                                    onPressed: _deleteBook,
                                  ),
                                ),
                              ),
                            ],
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
      ),
    );
  }

  Widget _buildDetailRow(String label, String value,
      {bool isMultiLine = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment:
            isMultiLine ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 13,
                color: Colors.black87,
              ),
            ),
          ),
          const Text(' :  '),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, color: Color(0xFF2B2B2B)),
            ),
          ),
        ],
      ),
    );
  }
}
