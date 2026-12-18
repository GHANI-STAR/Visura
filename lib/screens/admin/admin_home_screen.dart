import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../../core/database/firebase_service.dart';
import 'member_list_screen.dart';
import 'edit_member_screen.dart';
import 'book_list_screen.dart';
import 'subscription_screen.dart';
import '../kiosk/face_scan_screen.dart';

typedef JsonMap = Map<String, dynamic>;

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  int _currentIndex = 0;
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _switchTab(int index) {
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
      _pageController.animateToPage(
        index,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardTab(onNavigateTab: _switchTab),
      const MemberListScreen(),
      const BookListScreen(),
      const SubscriptionScreen(),
    ];

    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: PageView(
        controller: _pageController,
        physics: const BouncingScrollPhysics(),
        onPageChanged: (index) {
          if (_currentIndex != index) {
            setState(() => _currentIndex = index);
          }
        },
        children: pages,
      ),
      bottomNavigationBar: VisuraSlidingNavBar(
        currentIndex: _currentIndex,
        onTap: _switchTab,
        items: const [
          VisuraNavItemData(icon: Icons.home_rounded, label: 'Home'),
          VisuraNavItemData(icon: Icons.groups_rounded, label: 'Anggota'),
          VisuraNavItemData(icon: Icons.menu_book_rounded, label: 'Buku'),
          VisuraNavItemData(
            icon: Icons.account_balance_wallet_rounded,
            label: 'Pembayaran',
          ),
        ],
      ),
    );
  }
}

class DashboardTab extends StatefulWidget {
  final ValueChanged<int>? onNavigateTab;

  const DashboardTab({super.key, this.onNavigateTab});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _logSectionKey = GlobalKey();
  int _logHighlightTrigger = 0;
  int _refreshSeed = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _handleRefresh() async {
    await Future.delayed(const Duration(milliseconds: 500));
    if (mounted) {
      setState(() => _refreshSeed++);
    }
  }

  void _showInsideVisitorsPopup(List<JsonMap> visitorsInside) {
    setState(() => _logHighlightTrigger++);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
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
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pengunjung di Dalam Perpus',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Colors.black87,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Ketuk anggota untuk melihat detail profilnya',
                            style: TextStyle(
                              fontSize: 12,
                              color: Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF5F2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        '${visitorsInside.length} Orang',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12.5,
                          color: Color(0xFF145E53),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Divider(height: 1),
                const SizedBox(height: 10),
                if (visitorsInside.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            Icons.people_outline_rounded,
                            size: 46,
                            color: Colors.grey,
                          ),
                          SizedBox(height: 8),
                          Text(
                            'Saat ini tidak ada anggota di dalam perpustakaan.',
                            style: TextStyle(color: Colors.grey, fontSize: 13),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  Flexible(
                    child: Material(
                      type: MaterialType.transparency,
                      child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: visitorsInside.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = visitorsInside[index];
                        final foto = item['foto']?.toString() ?? '';
                        final nama = item['nama']?.toString() ?? '-';
                        final npm = item['npm']?.toString() ?? '-';
                        final prodi = item['prodi']?.toString() ?? '';
                        final waktu = item['waktu']?.toString() ?? '';
                        final JsonMap? memberData =
                            item['memberData'] as JsonMap?;

                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 4,
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            final targetMember = memberData ??
                                {
                                  'id': npm,
                                  'nama': nama,
                                  'npm': npm,
                                  'prodi': prodi.isNotEmpty ? prodi : '-',
                                  'tanggal_lahir': '-',
                                  'lunas': true,
                                  'foto': foto,
                                  'borrowed_books': [],
                                };
                            Navigator.push(
                              this.context,
                              VisuraRoute(
                                page: EditMemberScreen(member: targetMember),
                                type: VisuraTransitionType.slideRight,
                              ),
                            );
                          },
                          leading: CircleAvatar(
                            radius: 22,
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
                                ? const Icon(
                                    Icons.person,
                                    color: Color(0xFF1B4965),
                                  )
                                : null,
                          ),
                          title: Text(
                            nama,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          subtitle: Text(
                            prodi.isNotEmpty
                                ? 'NPM: $npm • $prodi'
                                : 'NPM: $npm',
                            style: const TextStyle(fontSize: 12),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEAF5F2),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  waktu.isNotEmpty ? 'Masuk $waktu' : 'Di Dalam',
                                  style: const TextStyle(
                                    color: Color(0xFF145E53),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.chevron_right_rounded,
                                color: Color(0xFF9E9E9E),
                                size: 20,
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: RefreshIndicator(
        color: const Color(0xFF145E53),
        onRefresh: _handleRefresh,
        child: SingleChildScrollView(
          key: ValueKey('dashboard_scroll_$_refreshSeed'),
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          child: Stack(
            children: [
              Container(
                height: 315,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      Color(0xFF0F364E),
                      Color(0xFF145E53),
                    ],
                  ),
                  borderRadius: BorderRadius.only(
                    bottomLeft: Radius.circular(36),
                    bottomRight: Radius.circular(36),
                  ),
                ),
              ),

              SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Image.asset(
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
                          VisuraSpinIconButton(
                            icon: Icons.swap_horiz_rounded,
                            color: Colors.white,
                            size: 28,
                            tooltip: 'Ganti Perangkat',
                            onPressed: () {
                              Navigator.pushAndRemoveUntil(
                                context,
                                VisuraRoute(
                                  page: const FaceScanScreen(),
                                  type: VisuraTransitionType.fadeScale,
                                ),
                                (route) => false,
                              );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      StreamBuilder<List>(
                        stream: DatabaseService.getMembers(),
                        builder: (context, memberSnapshot) {
                          final members = memberSnapshot.data ?? [];

                          int totalBukuDipinjam = 0;
                          int totalTunggakan = 0;
                          final Map<String, JsonMap> memberByNpm = {};
                          final Map<String, JsonMap> memberByName = {};

                          for (final raw in members) {
                            final m = Map<String, dynamic>.from(raw as Map);
                            final npm = m['npm']?.toString() ?? '';
                            final nama =
                                m['nama']?.toString().toLowerCase() ?? '';
                            if (npm.isNotEmpty) memberByNpm[npm] = m;
                            if (nama.isNotEmpty) memberByName[nama] = m;

                            final books = (m['borrowed_books'] as List?) ?? [];
                            totalBukuDipinjam += books.length;

                            if (DatabaseService.hasUnpaidBilling(m)) {
                              totalTunggakan++;
                            }
                          }

                          return StreamBuilder<List>(
                            stream: DatabaseService.getVisitorLogs(),
                            builder: (context, logSnapshot) {
                              final logs = logSnapshot.data ?? [];

                              final Map<String, JsonMap> latestLogPerUser = {};
                              for (final rawLog in logs) {
                                final log =
                                    Map<String, dynamic>.from(rawLog as Map);
                                final userKey = log['npm']?.toString() ??
                                    log['user']?.toString() ??
                                    '';
                                if (userKey.isNotEmpty &&
                                    !latestLogPerUser.containsKey(userKey)) {
                                  latestLogPerUser[userKey] = log;
                                }
                              }

                              final List<JsonMap> visitorsInside = [];
                              latestLogPerUser.forEach((key, log) {
                                final status =
                                    (log['aksi']?.toString() ?? '').toLowerCase();
                                if (status.contains('mengunjungi') ||
                                    status.contains('masuk')) {
                                  final userText =
                                      log['user']?.toString() ?? '-';
                                  final npmLog = log['npm']?.toString() ?? '';
                                  final matchedMember = memberByNpm[npmLog] ??
                                      memberByName[userText.toLowerCase()];

                                  visitorsInside.add({
                                    'nama': matchedMember?['nama'] ?? userText,
                                    'npm': matchedMember?['npm'] ??
                                        (npmLog.isNotEmpty ? npmLog : '-'),
                                    'prodi': matchedMember?['prodi'] ?? '',
                                    'foto': matchedMember?['foto'] ??
                                        log['foto'] ??
                                        '',
                                    'waktu': log['waktu']?.toString() ?? '',
                                    'memberData': matchedMember,
                                  });
                                }
                              });

                              final int totalDiPerpus = visitorsInside.length;

                              return GridView.count(
                                crossAxisCount: 2,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                childAspectRatio: 1.08,
                                children: [
                                  VisuraEntrance(
                                    delay: const Duration(milliseconds: 50),
                                    child: VisuraInteractiveStatCard(
                                      value: '$totalDiPerpus',
                                      title: 'Pengunjung Perpus',
                                      icon: Icons.people_alt_rounded,
                                      circleColor: const Color(0xFF0F364E),
                                      onTap: () => _showInsideVisitorsPopup(
                                        visitorsInside,
                                      ),
                                    ),
                                  ),
                                  VisuraEntrance(
                                    delay: const Duration(milliseconds: 110),
                                    child: VisuraInteractiveStatCard(
                                      value: '$totalBukuDipinjam',
                                      title: 'Buku Dipinjam',
                                      icon: Icons.menu_book_rounded,
                                      circleColor: const Color(0xFF145E53),
                                      onTap: () =>
                                          widget.onNavigateTab?.call(2),
                                    ),
                                  ),
                                  VisuraEntrance(
                                    delay: const Duration(milliseconds: 170),
                                    child: StreamBuilder<JsonMap>(
                                      stream:
                                          DatabaseService.getDashboardStats(),
                                      builder: (context, statsSnap) {
                                        final bukuTenggat = statsSnap
                                                .data?['buku_lewat']
                                                ?.toString() ??
                                            '0';
                                        return VisuraInteractiveStatCard(
                                          value: bukuTenggat,
                                          title: 'Buku Tenggat',
                                          icon:
                                              Icons.access_time_filled_rounded,
                                          circleColor: const Color(0xFFBA1A1A),
                                          onTap: () =>
                                              widget.onNavigateTab?.call(2),
                                        );
                                      },
                                    ),
                                  ),
                                  VisuraEntrance(
                                    delay: const Duration(milliseconds: 230),
                                    child: StreamBuilder<JsonMap>(
                                      stream:
                                          DatabaseService.getDashboardStats(),
                                      builder: (context, statsSnap) {
                                        final tunggakan = statsSnap
                                                .data?['tunggakan_iuran']
                                                ?.toString() ??
                                            '$totalTunggakan';
                                        return VisuraInteractiveStatCard(
                                          value: tunggakan,
                                          title: 'Tunggakan & Denda',
                                          icon: Icons
                                              .account_balance_wallet_rounded,
                                          circleColor: const Color(0xFFBA1A1A),
                                          onTap: () =>
                                              widget.onNavigateTab?.call(3),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              );
                            },
                          );
                        },
                      ),
                      const SizedBox(height: 26),

                      Text(
                        'LOG PENGUNJUNG',
                        key: _logSectionKey,
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Colors.black87,
                          letterSpacing: 0.5,
                        ),
                      ),
                      const SizedBox(height: 12),
                      VisuraHighlightContainer(
                        highlightTrigger: _logHighlightTrigger,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: StreamBuilder<List>(
                            stream: DatabaseService.getVisitorLogs(),
                            builder: (context, snapshot) {
                              final logs = snapshot.data ?? [];
                              if (logs.isEmpty) {
                                return const Padding(
                                  padding: EdgeInsets.all(24.0),
                                  child: Center(
                                    child: Text(
                                      'Belum ada aktivitas presensi pengunjung.',
                                      style: TextStyle(
                                        color: Colors.grey,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                );
                              }
                              return ListView.separated(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                itemCount: logs.length,
                                separatorBuilder: (context, index) =>
                                    const Divider(
                                  height: 1,
                                  thickness: 0.8,
                                  indent: 68,
                                  endIndent: 16,
                                  color: Color(0xFFEEEEEE),
                                ),
                                itemBuilder: (context, index) {
                                  final log = logs[index];
                                  final foto = log['foto']?.toString() ?? '';
                                  final bool isKeluar = (log['aksi'] ?? '')
                                          .toString()
                                          .toLowerCase() ==
                                      'keluar';

                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 12,
                                    ),
                                    child: Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              const Color(0xFFD6E2EC),
                                          backgroundImage: foto.isNotEmpty
                                              ? (foto.startsWith('http')
                                                  ? NetworkImage(foto)
                                                  : (kIsWeb
                                                      ? NetworkImage(foto)
                                                      : FileImage(File(foto))
                                                          as ImageProvider))
                                              : null,
                                          child: foto.isEmpty
                                              ? const Icon(
                                                  Icons.person,
                                                  color: Color(0xFF1B4965),
                                                  size: 22,
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                log['aksi'] ?? 'Mengunjungi',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 13.5,
                                                  color: isKeluar
                                                      ? const Color(0xFFE65100)
                                                      : const Color(0xFF145E53),
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                log['user'] ?? '-',
                                                style: const TextStyle(
                                                  color: Color(0xFF757575),
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Text(
                                          log['waktu'] ?? '',
                                          style: const TextStyle(
                                            color: Color(0xFF9E9E9E),
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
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