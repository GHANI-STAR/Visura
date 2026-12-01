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
  String _selectedProdi = 'Semua';

  // Daftar Filter Seluruh Program Studi UTY
  final List<String> _prodiFilterList = const [
    'Semua',
    'Informatika',
    'Sistem Informasi',
    'Teknik Komputer',
    'Sains Data',
    'Teknik Sipil',
    'Arsitektur',
    'Perencanaan Wilayah & Kota',
    'Teknik Industri',
    'Teknik Elektro',
    'Bisnis Digital',
    'Manajemen',
    'Akuntansi',
    'Ilmu Komunikasi',
    'Hubungan Internasional',
    'Psikologi',
    'Sastra Inggris',
    'Hukum',
    'D3 Sistem Informasi',
    'D3 Akuntansi',
    'D4 Manajemen Informatika',
  ];

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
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
                      height: 34,
                      errorBuilder: (context, error, stackTrace) => Image.asset(
                        'assets/logo.png',
                        height: 32,
                        errorBuilder: (context, error, stackTrace) =>
                            const Text(
                          'Visura',
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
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
                      // Kotak Pencarian NPM / Nama
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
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
                      const SizedBox(height: 12),

                      // Bar Filter Program Studi UTY (Horizontal Chips)
                      SizedBox(
                        height: 36,
                        child: ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          scrollDirection: Axis.horizontal,
                          itemCount: _prodiFilterList.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final prodi = _prodiFilterList[index];
                            final isSelected = _selectedProdi == prodi;
                            return VisuraPressScale(
                              pressedScale: 0.94,
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedProdi = prodi),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 220),
                                  curve: Curves.easeOutCubic,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFF145E53)
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color(0xFF145E53)
                                          : const Color(0xFFD6DBE2),
                                    ),
                                    boxShadow: isSelected
                                        ? [
                                            BoxShadow(
                                              color: const Color(0xFF145E53)
                                                  .withValues(alpha: 0.3),
                                              blurRadius: 4,
                                              offset: const Offset(0, 2),
                                            ),
                                          ]
                                        : [],
                                  ),
                                  child: Center(
                                    child: Text(
                                      prodi,
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : const Color(0xFF616161),
                                        fontSize: 12,
                                        fontWeight: isSelected
                                            ? FontWeight.bold
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Daftar Anggota Berdasarkan Pencarian & Filter Prodi
                      Expanded(
                        child: StreamBuilder<List>(
                          stream: DatabaseService.getMembers(),
                          builder: (context, snapshot) {
                            final members = snapshot.data ?? [];
                            final filtered = members.where((m) {
                              final nama =
                                  m['nama']?.toString().toLowerCase() ?? '';
                              final npm =
                                  m['npm']?.toString().toLowerCase() ?? '';
                              final prodi =
                                  m['prodi']?.toString().toLowerCase() ?? '';
                              final q = _searchQuery.toLowerCase();

                              final matchesQuery =
                                  nama.contains(q) || npm.contains(q);
                              final matchesProdi = _selectedProdi == 'Semua' ||
                                  prodi == _selectedProdi.toLowerCase();

                              return matchesQuery && matchesProdi;
                            }).toList();

                            return AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              child: filtered.isEmpty
                                  ? const Center(
                                      key: ValueKey('empty_members'),
                                      child: Text(
                                        'Belum ada data anggota yang cocok.',
                                        style: TextStyle(color: Colors.grey),
                                      ),
                                    )
                                  : ListView.builder(
                                      key: ValueKey(
                                        'members_${_selectedProdi}_${filtered.length}',
                                      ),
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