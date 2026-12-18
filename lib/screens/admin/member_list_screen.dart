import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../../core/database/firebase_service.dart';
import 'add_member_screen.dart';
import 'edit_member_screen.dart';

class MemberListScreen extends StatefulWidget {
  const MemberListScreen({super.key});

  @override
  State<MemberListScreen> createState() => _MemberListScreenState();
}

class _MemberListScreenState extends State<MemberListScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  String _selectedFakultas = 'Semua';
  String _selectedProdi = 'Semua';
  int _refreshSeed = 0;
  Timer? _dueTicker;

  @override
  void initState() {
    super.initState();
    _dueTicker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  // Pengelompokan Fakultas -> Jurusan (Prodi) UTY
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
  void dispose() {
    _dueTicker?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) {
      setState(() => _refreshSeed++);
    }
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
                          'Filter Anggota',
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

  void _showEnlargedPhoto(BuildContext context, String photo, String nama) {
    if (photo.isEmpty) {
      AppNotification.show(
        context,
        'Mahasiswa $nama belum memiliki foto profil terdaftar.',
        backgroundColor: const Color(0xFFC02227),
      );
      return;
    }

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
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  color: Colors.black87,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InteractiveViewer(
                        maxScale: 4.0,
                        child: kIsWeb || photo.startsWith('http')
                            ? Image.network(photo, fit: BoxFit.contain)
                            : Image.file(File(photo), fit: BoxFit.contain),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        child: Text(
                          nama,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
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

  @override
  Widget build(BuildContext context) {
    final bool hasActiveFilter =
        _selectedFakultas != 'Semua' || _selectedProdi != 'Semua';

    return Scaffold(
      backgroundColor: const Color(0xFF0F364E),
      floatingActionButton: ValueListenableBuilder<bool>(
        valueListenable: AppNotification.isVisible,
        builder: (context, isNotifVisible, child) {
          return AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            margin: EdgeInsets.only(bottom: isNotifVisible ? 68.0 : 0.0),
            child: child,
          );
        },
        child: VisuraPressScale(
          pressedScale: 0.94,
          child: Container(
            height: 48,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                colors: [Color(0xFF0F364E), Color(0xFF145E53)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
              ),
              icon: const Icon(Icons.add, color: Colors.white, size: 20),
              label: const Text(
                'Tambah Anggota',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 13.5,
                ),
              ),
              onPressed: () async {
                final msg = await Navigator.push<String>(
                  context,
                  VisuraRoute(
                    page: const AddMemberScreen(),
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
                      'Pengelola Anggota',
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
                                    hintText: 'Input NPM / Nama Mahasiswa',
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
                      const SizedBox(height: 14),

                      // Daftar Anggota + Pull to Refresh
                      Expanded(
                        child: StreamBuilder<List>(
                          key: ValueKey('members_stream_$_refreshSeed'),
                          stream: DatabaseService.getMembers(),
                          builder: (context, snapshot) {
                            final members = snapshot.data ?? [];
                            final filtered = members.where((m) {
                              final nama =
                                  m['nama']?.toString().toLowerCase() ?? '';
                              final npm =
                                  m['npm']?.toString().toLowerCase() ?? '';
                              final prodiRaw = m['prodi']?.toString() ?? '';
                              final prodiLower = prodiRaw.toLowerCase();
                              final q = _searchQuery.toLowerCase();

                              final matchesQuery =
                                  nama.contains(q) || npm.contains(q);

                              bool matchesFakultas = true;
                              if (_selectedFakultas != 'Semua') {
                                final prodiList =
                                    _fakultasProdiMap[_selectedFakultas] ?? [];
                                matchesFakultas = prodiList.any(
                                  (p) => p.toLowerCase() == prodiLower,
                                );
                              }

                              final matchesProdi = _selectedProdi == 'Semua' ||
                                  prodiLower == _selectedProdi.toLowerCase();

                              return matchesQuery &&
                                  matchesFakultas &&
                                  matchesProdi;
                            }).toList();

                            return RefreshIndicator(
                              color: const Color(0xFF145E53),
                              onRefresh: _handleRefresh,
                              child: filtered.isEmpty
                                  ? ListView(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      children: const [
                                        SizedBox(height: 120),
                                        Center(
                                          child: Text(
                                            'Belum ada data anggota yang cocok.',
                                            style:
                                                TextStyle(color: Colors.grey),
                                          ),
                                        ),
                                      ],
                                    )
                                  : ListView.builder(
                                      physics:
                                          const AlwaysScrollableScrollPhysics(),
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        0,
                                        20,
                                        36,
                                      ),
                                      itemCount: filtered.length,
                                      itemBuilder: (context, index) {
                                        final member = filtered[index];
                                        final foto =
                                            member['foto']?.toString() ?? '';
                                        final nama = member['nama'] ?? '';
                                        final hasPhoto = foto.isNotEmpty;
                                        final heroTag =
                                            'member_photo_${member['id'] ?? member['npm'] ?? index}';

                                        return VisuraEntrance(
                                          delay: Duration(
                                            milliseconds:
                                                (index.clamp(0, 6)) * 40,
                                          ),
                                          beginOffset: const Offset(0, 0.06),
                                          child: VisuraPressScale(
                                            child: Container(
                                              margin: const EdgeInsets.only(
                                                bottom: 12,
                                              ),
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                boxShadow: const [
                                                  BoxShadow(
                                                    color: Color(0x08000000),
                                                    blurRadius: 8,
                                                    offset: Offset(0, 3),
                                                  ),
                                                ],
                                              ),
                                              child: Material(
                                                color: Colors.transparent,
                                                child: InkWell(
                                                  borderRadius:
                                                      BorderRadius.circular(18),
                                                  onTap: () async {
                                                    final msg =
                                                        await Navigator.push<
                                                            String>(
                                                      context,
                                                      VisuraRoute(
                                                        page: EditMemberScreen(
                                                          member: member,
                                                        ),
                                                        type:
                                                            VisuraTransitionType
                                                                .slideRight,
                                                      ),
                                                    );
                                                    if (msg != null &&
                                                        context.mounted) {
                                                      AppNotification.show(
                                                        context,
                                                        msg,
                                                        backgroundColor:
                                                            const Color(
                                                                0xFFC02227),
                                                      );
                                                    }
                                                  },
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.all(
                                                            14),
                                                    child: Row(
                                                      children: [
                                                        GestureDetector(
                                                          onTap: () =>
                                                              _showEnlargedPhoto(
                                                            context,
                                                            foto,
                                                            nama,
                                                          ),
                                                          child: Stack(
                                                            alignment: Alignment
                                                                .bottomRight,
                                                            children: [
                                                              Hero(
                                                                tag: heroTag,
                                                                child:
                                                                    CircleAvatar(
                                                                  radius: 26,
                                                                  backgroundColor:
                                                                      const Color(
                                                                          0xFFDCE8F5),
                                                                  backgroundImage: hasPhoto
                                                                      ? (foto.startsWith('http')
                                                                          ? NetworkImage(foto)
                                                                          : (kIsWeb
                                                                              ? NetworkImage(foto)
                                                                              : FileImage(File(foto)) as ImageProvider))
                                                                      : null,
                                                                  child: !hasPhoto
                                                                      ? const Icon(
                                                                          Icons
                                                                              .person,
                                                                          color: Color(
                                                                              0xFF1B4965),
                                                                          size:
                                                                              28,
                                                                        )
                                                                      : null,
                                                                ),
                                                              ),
                                                              if (hasPhoto)
                                                                Container(
                                                                  padding:
                                                                      const EdgeInsets
                                                                          .all(
                                                                          3),
                                                                  decoration:
                                                                      const BoxDecoration(
                                                                    color: Color(
                                                                        0xFF145E53),
                                                                    shape: BoxShape
                                                                        .circle,
                                                                  ),
                                                                  child:
                                                                      const Icon(
                                                                    Icons
                                                                        .zoom_in,
                                                                    color: Colors
                                                                        .white,
                                                                    size: 12,
                                                                  ),
                                                                ),
                                                            ],
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                            width: 14),
                                                        Expanded(
                                                          child: Column(
                                                            crossAxisAlignment:
                                                                CrossAxisAlignment
                                                                    .start,
                                                            children: [
                                                              Text(
                                                                nama,
                                                                style:
                                                                    const TextStyle(
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .bold,
                                                                  fontSize:
                                                                      14.5,
                                                                  color: Colors
                                                                      .black87,
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  height: 2),
                                                              Text(
                                                                'NPM: ${member['npm'] ?? '-'}',
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize: 12,
                                                                  color: Color(
                                                                      0xFF616161),
                                                                ),
                                                              ),
                                                              Text(
                                                                member['prodi'] ??
                                                                    'Informatika',
                                                                style:
                                                                    const TextStyle(
                                                                  fontSize:
                                                                      11.5,
                                                                  color: Color(
                                                                      0xFF8A9099),
                                                                ),
                                                              ),
                                                              const SizedBox(
                                                                  height: 4),
                                                              Builder(
                                                                builder:
                                                                    (context) {
                                                                  final billing =
                                                                      DatabaseService.getMemberBillingSummary(
                                                                          Map<String,
                                                                                  dynamic>.from(
                                                                              member));
                                                                  final isLunas =
                                                                      billing['hasUnpaidSubscription'] !=
                                                                          true;
                                                                  final fineTotal =
                                                                      billing['totalFineAmount']
                                                                              as int? ??
                                                                          0;
                                                                  return Wrap(
                                                                    spacing: 6,
                                                                    runSpacing:
                                                                        4,
                                                                    children: [
                                                                      Container(
                                                                        padding: const EdgeInsets
                                                                            .symmetric(
                                                                          horizontal:
                                                                              7,
                                                                          vertical:
                                                                              2,
                                                                        ),
                                                                        decoration:
                                                                            BoxDecoration(
                                                                          color: isLunas
                                                                              ? const Color(0xFFE6F4EA)
                                                                              : const Color(0xFFFDE8E8),
                                                                          borderRadius:
                                                                              BorderRadius.circular(6),
                                                                        ),
                                                                        child:
                                                                            Text(
                                                                          isLunas
                                                                              ? 'Iuran Lunas'
                                                                              : 'Belum Iuran',
                                                                          style:
                                                                              TextStyle(
                                                                            fontSize:
                                                                                10,
                                                                            fontWeight:
                                                                                FontWeight.bold,
                                                                            color: isLunas
                                                                                ? const Color(0xFF145E53)
                                                                                : const Color(0xFFC02227),
                                                                          ),
                                                                        ),
                                                                      ),
                                                                      if (fineTotal >
                                                                          0)
                                                                        Container(
                                                                          padding: const EdgeInsets
                                                                              .symmetric(
                                                                            horizontal:
                                                                                7,
                                                                            vertical:
                                                                                2,
                                                                          ),
                                                                          decoration:
                                                                              BoxDecoration(
                                                                            color:
                                                                                const Color(0xFFFFF3E0),
                                                                            borderRadius:
                                                                                BorderRadius.circular(6),
                                                                          ),
                                                                          child:
                                                                              Text(
                                                                            'Denda Rp ${DatabaseService.formatRupiah(fineTotal)}',
                                                                            style:
                                                                                const TextStyle(
                                                                              fontSize: 10,
                                                                              fontWeight: FontWeight.bold,
                                                                              color: Color(0xFFE65100),
                                                                            ),
                                                                          ),
                                                                        ),
                                                                    ],
                                                                  );
                                                                },
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                        const Icon(
                                                          Icons
                                                              .arrow_forward_ios_rounded,
                                                          size: 16,
                                                          color:
                                                              Color(0xFFB0B7C3),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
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