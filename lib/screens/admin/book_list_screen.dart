import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../../core/database/firebase_service.dart';
import '../../core/utils/image_helper.dart';
import 'add_book_screen.dart';
import 'book_detail_screen.dart';

class BookListScreen extends StatefulWidget {
  const BookListScreen({super.key});

  @override
  State<BookListScreen> createState() => _BookListScreenState();
}

class _BookListScreenState extends State<BookListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'Semua';
  int _refreshSeed = 0;
  Timer? _dueTicker;

  @override
  void initState() {
    super.initState();
    _dueTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // Daftar kategori diurutkan sesuai abjad (A-Z)
  final List<String> _kategoriAbjadList = const [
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

  void _showCategoryFilterSheet() {
    String tempCategory = _selectedCategory;
    final sortedCategories = [..._kategoriAbjadList]..sort();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.72,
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
                          'Filter Kategori Buku (A–Z)',
                          style: TextStyle(
                            fontSize: 17.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.black87,
                          ),
                        ),
                        TextButton(
                          onPressed: () {
                            setModalState(() => tempCategory = 'Semua');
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
                    const SizedBox(height: 10),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: ['Semua', ...sortedCategories].map((kat) {
                            final selected = tempCategory == kat;
                            return ChoiceChip(
                              label: Text(kat),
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
                                setModalState(() => tempCategory = kat);
                              },
                            );
                          }).toList(),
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
                          setState(() => _selectedCategory = tempCategory);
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

  @override
  Widget build(BuildContext context) {
    final bool hasActiveFilter = _selectedCategory != 'Semua';

    return Scaffold(
      backgroundColor: const Color(0xFF0F364E),
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: AppNotification.isVisible,
        builder: (context, isNotifVisible, child) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: EdgeInsets.only(bottom: isNotifVisible ? 58.0 : 0.0),
            child: child,
          );
        },
        child: VisuraPressScale(
          pressedScale: 0.94,
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(30),
              gradient: const LinearGradient(
                colors: [Color(0xFF0F364E), Color(0xFF145E53)],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Colors.black26,
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                padding: const EdgeInsets.symmetric(horizontal: 18),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(30),
                ),
              ),
              icon: const Icon(Icons.add, color: Colors.white, size: 20),
              label: const Text(
                'Tambah Buku',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              onPressed: () async {
                final msg = await Navigator.push<String>(
                  context,
                  VisuraRoute(
                    page: const AddBookScreen(),
                    type: VisuraTransitionType.slideUp,
                  ),
                );
                if (msg != null && context.mounted) {
                  AppNotification.show(context, msg);
                }
              },
            ),
          ),
        ),
      ),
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
                      'Pengelola Buku',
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
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 18),
                      // SearchBar + Tombol Filter Shopee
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
                                    hintText: 'Input Judul / Kode Buku',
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
                              onTap: _showCategoryFilterSheet,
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
                                  'Kategori: $_selectedCategory',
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
                                onTap: () => setState(
                                    () => _selectedCategory = 'Semua'),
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
                      const SizedBox(height: 14),

                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 20.0),
                        child: Text(
                          'Buku Perpus',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: Colors.black87,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 28.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Details',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF8A9099),
                              ),
                            ),
                            Text(
                              'Buku',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: Color(0xFF8A9099),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20.0),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFF145E53)
                                    .withValues(alpha: 0.7),
                                width: 1.5,
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(15),
                              child: StreamBuilder<List<Map<String, dynamic>>>(
                                stream: DatabaseService.getMembers(),
                                builder: (context, memberSnap) {
                                  return StreamBuilder<List>(
                                    key: ValueKey('books_stream_$_refreshSeed'),
                                    stream: DatabaseService.getBooks(),
                                    builder: (context, snapshot) {
                                      final bookList = snapshot.data ?? [];
                                      final filteredBooks =
                                          bookList.where((item) {
                                        final judul = item['judul']
                                                ?.toString()
                                                .toLowerCase() ??
                                            '';
                                        final kode = item['kode']
                                                ?.toString()
                                                .toLowerCase() ??
                                            '';
                                        final kategori = item['kategori']
                                                ?.toString()
                                                .toLowerCase() ??
                                            '';
                                        final q = _searchQuery.toLowerCase();

                                        final matchesQuery =
                                            judul.contains(q) ||
                                                kode.contains(q);
                                        final matchesCategory =
                                            _selectedCategory == 'Semua' ||
                                                kategori ==
                                                    _selectedCategory
                                                        .toLowerCase();

                                        return matchesQuery && matchesCategory;
                                      }).toList();

                                      return RefreshIndicator(
                                        color: const Color(0xFF145E53),
                                        onRefresh: _handleRefresh,
                                        child: filteredBooks.isEmpty
                                            ? ListView(
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                children: const [
                                                  SizedBox(height: 110),
                                                  Center(
                                                    child: Text(
                                                      'Koleksi buku tidak ditemukan.',
                                                      style: TextStyle(
                                                          color: Colors.grey),
                                                    ),
                                                  ),
                                                ],
                                              )
                                            : ListView.builder(
                                                physics:
                                                    const AlwaysScrollableScrollPhysics(),
                                                padding:
                                                    const EdgeInsets.all(10),
                                                itemCount: filteredBooks.length,
                                                itemBuilder: (context, index) {
                                                  final book =
                                                      filteredBooks[index];
                                                  final cover = book['cover']
                                                          ?.toString() ??
                                                      '';
                                                  final bookKode = book['kode']
                                                          ?.toString() ??
                                                      '';
                                                  final heroTag =
                                                      'book_cover_${book['id'] ?? bookKode}';
                                                  final borrowers =
                                                      DatabaseService
                                                          .getBorrowersOfBook(
                                                              bookKode);
                                                  final overdueCount = borrowers
                                                      .where((b) =>
                                                          b['isOverdue'] ==
                                                          true)
                                                      .length;

                                                  final String statusLabel;
                                                  final Color statusBg;
                                                  final Color statusFg;
                                                  if (overdueCount > 0) {
                                                    statusLabel =
                                                        'Tenggat ($overdueCount)';
                                                    statusBg =
                                                        const Color(0xFFFDE8E8);
                                                    statusFg =
                                                        const Color(0xFFC02227);
                                                  } else if (borrowers
                                                      .isNotEmpty) {
                                                    statusLabel =
                                                        'Dipinjam (${borrowers.length})';
                                                    statusBg =
                                                        const Color(0xFFE8F0FE);
                                                    statusFg =
                                                        const Color(0xFF1A73E8);
                                                  } else {
                                                    statusLabel = 'Tersedia';
                                                    statusBg =
                                                        const Color(0xFFE6F4EA);
                                                    statusFg =
                                                        const Color(0xFF145E53);
                                                  }

                                                  return VisuraEntrance(
                                                    delay: Duration(
                                                      milliseconds:
                                                          (index.clamp(0, 6)) *
                                                              40,
                                                    ),
                                                    beginOffset:
                                                        const Offset(0, 0.06),
                                                    child: VisuraPressScale(
                                                      child: InkWell(
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(12),
                                                        onTap: () async {
                                                          final msg =
                                                              await Navigator
                                                                  .push<String>(
                                                            context,
                                                            VisuraRoute(
                                                              page:
                                                                  BookDetailScreen(
                                                                book: book,
                                                              ),
                                                              type:
                                                                  VisuraTransitionType
                                                                      .slideRight,
                                                            ),
                                                          );
                                                          if (msg != null &&
                                                              context.mounted) {
                                                            AppNotification
                                                                .show(
                                                              context,
                                                              msg,
                                                              backgroundColor:
                                                                  const Color(
                                                                      0xFFC02227),
                                                            );
                                                          }
                                                        },
                                                        child: Container(
                                                          margin:
                                                              const EdgeInsets
                                                                  .only(
                                                            bottom: 10,
                                                          ),
                                                          padding:
                                                              const EdgeInsets
                                                                  .all(10),
                                                          decoration:
                                                              BoxDecoration(
                                                            color: Colors.white,
                                                            borderRadius:
                                                                BorderRadius
                                                                    .circular(
                                                                        12),
                                                            boxShadow: const [
                                                              BoxShadow(
                                                                color: Color(
                                                                    0x08000000),
                                                                blurRadius: 6,
                                                                offset: Offset(
                                                                    0, 2),
                                                              ),
                                                            ],
                                                          ),
                                                          child: Row(
                                                            children: [
                                                              Hero(
                                                                tag: heroTag,
                                                                child:
                                                                    ClipRRect(
                                                                  borderRadius:
                                                                      BorderRadius
                                                                          .circular(
                                                                              8),
                                                                  child:
                                                                      Container(
                                                                    width: 58,
                                                                    height: 64,
                                                                    color: const Color(
                                                                        0xFFEFF2F5),
                                                                    child: cover
                                                                            .isNotEmpty
                                                                        ? (cover.startsWith('http')
                                                                            ? Image.network(
                                                                                cover,
                                                                                fit: BoxFit.cover,
                                                                              )
                                                                            : (kIsWeb
                                                                                ? Image.network(
                                                                                    cover,
                                                                                    fit: BoxFit.cover,
                                                                                  )
                                                                                : Image.file(
                                                                                    File(cover),
                                                                                    fit: BoxFit.cover,
                                                                                  )))
                                                                        : const Icon(
                                                                            Icons
                                                                                .menu_book_rounded,
                                                                            color:
                                                                                Color(0xFF145E53),
                                                                          ),
                                                                  ),
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  width: 14),
                                                              const Column(
                                                                crossAxisAlignment:
                                                                    CrossAxisAlignment
                                                                        .start,
                                                                children: [
                                                                  Text(
                                                                    'Judul Buku',
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                      color: Color(
                                                                          0xFF2B2B2B),
                                                                    ),
                                                                  ),
                                                                  SizedBox(
                                                                      height:
                                                                          12),
                                                                  Text(
                                                                    'Kode Buku',
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                      color: Color(
                                                                          0xFF2B2B2B),
                                                                    ),
                                                                  ),
                                                                  SizedBox(
                                                                      height:
                                                                          10),
                                                                  Text(
                                                                    'Status',
                                                                    style:
                                                                        TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w600,
                                                                      color: Color(
                                                                          0xFF2B2B2B),
                                                                    ),
                                                                  ),
                                                                ],
                                                              ),
                                                              const SizedBox(
                                                                  width: 10),
                                                              Expanded(
                                                                child: Column(
                                                                  crossAxisAlignment:
                                                                      CrossAxisAlignment
                                                                          .end,
                                                                  children: [
                                                                    Text(
                                                                      book['judul'] ??
                                                                          '-',
                                                                      textAlign:
                                                                          TextAlign
                                                                              .right,
                                                                      maxLines:
                                                                          2,
                                                                      overflow:
                                                                          TextOverflow
                                                                              .ellipsis,
                                                                      style:
                                                                          const TextStyle(
                                                                        fontSize:
                                                                            12,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                        color: Color(
                                                                            0xFF2B2B2B),
                                                                        height:
                                                                            1.2,
                                                                      ),
                                                                    ),
                                                                    const SizedBox(
                                                                        height:
                                                                            8),
                                                                    Text(
                                                                      book['kode'] ??
                                                                          '-',
                                                                      textAlign:
                                                                          TextAlign
                                                                              .right,
                                                                      style:
                                                                          const TextStyle(
                                                                        fontSize:
                                                                            12,
                                                                        fontWeight:
                                                                            FontWeight.w600,
                                                                        color: Color(
                                                                            0xFF2B2B2B),
                                                                      ),
                                                                    ),
                                                                    const SizedBox(
                                                                        height:
                                                                            6),
                                                                    Container(
                                                                      padding: const EdgeInsets
                                                                          .symmetric(
                                                                        horizontal:
                                                                            8,
                                                                        vertical:
                                                                            3,
                                                                      ),
                                                                      decoration:
                                                                          BoxDecoration(
                                                                        color:
                                                                            statusBg,
                                                                        borderRadius:
                                                                            BorderRadius.circular(8),
                                                                      ),
                                                                      child:
                                                                          Text(
                                                                        statusLabel,
                                                                        style:
                                                                            TextStyle(
                                                                          fontSize:
                                                                              10.5,
                                                                          fontWeight:
                                                                              FontWeight.bold,
                                                                          color:
                                                                              statusFg,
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
                                                  );
                                                },
                                              ),
                                      );
                                    },
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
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