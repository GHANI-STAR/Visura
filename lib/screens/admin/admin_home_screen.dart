import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../../core/database/firebase_service.dart';
import 'member_list_screen.dart';
import 'book_list_screen.dart';
import 'subscription_screen.dart';
import '../../main.dart';

typedef JsonMap = Map<String, dynamic>;

class AdminHomeScreen extends StatefulWidget {
  const AdminHomeScreen({super.key});

  @override
  State<AdminHomeScreen> createState() => _AdminHomeScreenState();
}

class _AdminHomeScreenState extends State<AdminHomeScreen> {
  int _currentIndex = 0;

  void _switchTab(int index) {
    if (_currentIndex != index) {
      setState(() => _currentIndex = index);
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
      body: VisuraDirectionalSwitcher(
        currentIndex: _currentIndex,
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
            label: 'Langganan',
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

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _focusVisitorLogs() {
    setState(() => _logHighlightTrigger++);
    final logContext = _logSectionKey.currentContext;
    if (logContext != null) {
      Scrollable.ensureVisible(
        logContext,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF7F8FA),
      body: SingleChildScrollView(
        controller: _scrollController,
        child: Stack(
          children: [
            // Latar Belakang Gradasi Atas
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
                    // Header Brand (Logo Visura penuh sama seperti di Langganan) & Tombol Switch Mode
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
                                page: const DeviceModeScreen(),
                                type: VisuraTransitionType.fadeScale,
                              ),
                              (route) => false,
                            );
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),

                    // Grid Kartu Statistik Real-time Interaktif
                    StreamBuilder<List>(
                      stream: DatabaseService.getMembers(),
                      builder: (context, memberSnapshot) {
                        final members = memberSnapshot.data ?? [];

                        int totalBukuDipinjam = 0;
                        int totalTunggakan = 0;

                        for (final m in members) {
                          final books = (m['borrowed_books'] as List?) ?? [];
                          totalBukuDipinjam += books.length;

                          final bool isLunas = m['lunas'] == true;
                          final String kekurangan =
                              m['kekurangan_iuran']?.toString() ?? '0';
                          if (!isLunas ||
                              (kekurangan != '0' && kekurangan.isNotEmpty)) {
                            totalTunggakan++;
                          }
                        }

                        return StreamBuilder<List>(
                          stream: DatabaseService.getVisitorLogs(),
                          builder: (context, logSnapshot) {
                            final logs = logSnapshot.data ?? [];

                            final Map<String, String> userStatus = {};
                            for (final log in logs) {
                              final user = log['user']?.toString() ?? '';
                              final aksi = log['aksi']?.toString() ?? '';
                              if (user.isNotEmpty &&
                                  !userStatus.containsKey(user)) {
                                userStatus[user] = aksi;
                              }
                            }
                            final int totalDiPerpus =
                                userStatus.values.where((aksi) {
                              final status = aksi.toLowerCase();
                              return status.contains('mengunjungi') ||
                                  status.contains('masuk');
                            }).length;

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
                                    title: 'Pengunjung di Perpus',
                                    icon: Icons.people_alt_rounded,
                                    circleColor: const Color(0xFF0F364E),
                                    onTap: _focusVisitorLogs,
                                  ),
                                ),
                                VisuraEntrance(
                                  delay: const Duration(milliseconds: 110),
                                  child: VisuraInteractiveStatCard(
                                    value: '$totalBukuDipinjam',
                                    title: 'Buku Dipinjam',
                                    icon: Icons.menu_book_rounded,
                                    circleColor: const Color(0xFF145E53),
                                    onTap: () => widget.onNavigateTab?.call(2),
                                  ),
                                ),
                                VisuraEntrance(
                                  delay: const Duration(milliseconds: 170),
                                  child: StreamBuilder<JsonMap>(
                                    stream: DatabaseService.getDashboardStats(),
                                    builder: (context, statsSnap) {
                                      final bukuTenggat = statsSnap
                                              .data?['buku_lewat']
                                              ?.toString() ??
                                          '0';
                                      return VisuraInteractiveStatCard(
                                        value: bukuTenggat,
                                        title: 'Buku Tenggat',
                                        icon: Icons.access_time_filled_rounded,
                                        circleColor: const Color(0xFFBA1A1A),
                                        onTap: () =>
                                            widget.onNavigateTab?.call(2),
                                      );
                                    },
                                  ),
                                ),
                                VisuraEntrance(
                                  delay: const Duration(milliseconds: 230),
                                  child: VisuraInteractiveStatCard(
                                    value: '$totalTunggakan',
                                    title: 'Tunggakan Iuran',
                                    icon: Icons.account_balance_wallet_rounded,
                                    circleColor: const Color(0xFFBA1A1A),
                                    onTap: () => widget.onNavigateTab?.call(3),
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
    );
  }
}