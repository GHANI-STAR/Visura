import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:visura/main.dart';
import '../../core/database/firebase_service.dart';
import '../../core/services/face_recognition_service.dart';
import '../../core/utils/image_helper.dart';

// Alias tipe agar aman dari pemotongan kurung generics saat copy-paste
typedef JsonMap = Map<String, dynamic>;

class FaceScanScreen extends StatefulWidget {
  final List<CameraDescription>? cameras;
  const FaceScanScreen({super.key, this.cameras});

  @override
  State<FaceScanScreen> createState() => _FaceScanScreenState();
}

class _FaceScanScreenState extends State<FaceScanScreen>
    with SingleTickerProviderStateMixin {
  CameraController? _controller;
  List<CameraDescription>? cameras;
  Timer? _autoScanTimer;
  Timer? _cooldownTimer;

  bool _isCameraReady = false;
  bool _isProcessing = false;
  bool _isFaceRejected = false;
  bool _isUnpaidRejected = false;
  String _statusBadgeText = 'Auto Scanner Aktif';
  int _cooldownSeconds = 0;

  JsonMap? _recognizedMember;
  String? _scanAction;
  List<JsonMap> _registeredMembers = [];
  StreamSubscription? _membersSubscription;

  late AnimationController _animController;
  late Animation<double> _laserAnimation;

  @override
  void initState() {
    super.initState();
    _initScannerAnimation();
    _initCamera();
    _listenToMembers();
  }

  void _initScannerAnimation() {
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat(reverse: true);

    _laserAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOut),
    );
  }

  void _listenToMembers() {
    _membersSubscription = DatabaseService.getMembers().listen((members) {
      if (mounted) {
        setState(() {
          _registeredMembers = List<JsonMap>.from(members);
        });
      }
    });
  }

  Future<void> _initCamera() async {
    try {
      cameras = widget.cameras ?? await availableCameras();
      if (cameras != null && cameras!.isNotEmpty) {
        final frontCam = cameras!.firstWhere(
          (c) => c.lensDirection == CameraLensDirection.front,
          orElse: () => cameras!.first,
        );

        _controller = CameraController(
          frontCam,
          ResolutionPreset.medium,
          enableAudio: false,
        );

        await _controller!.initialize();
        if (mounted) {
          setState(() => _isCameraReady = true);
          _startContinuousFaceScanning();
        }
      }
    } catch (e) {
      debugPrint('Kamera Kiosk gagal dinyalakan: $e');
    }
  }

  void _startContinuousFaceScanning() {
    _autoScanTimer?.cancel();
    _autoScanTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) {
      if (_isCameraReady &&
          !_isProcessing &&
          _recognizedMember == null &&
          !_isFaceRejected &&
          !_isUnpaidRejected &&
          _controller != null &&
          _controller!.value.isInitialized) {
        _detectAndRecognizeFace();
      }
    });
  }

  void _startCooldownCountdown(int seconds, VoidCallback onFinished) {
    _cooldownTimer?.cancel();
    setState(() => _cooldownSeconds = seconds);

    _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_cooldownSeconds <= 1) {
        timer.cancel();
        setState(() => _cooldownSeconds = 0);
        onFinished();
      } else {
        setState(() => _cooldownSeconds--);
      }
    });
  }

  Future<void> _detectAndRecognizeFace() async {
    if (_registeredMembers.isEmpty) {
      if (mounted) {
        setState(() => _statusBadgeText = 'Anggota Kosong');
      }
      return;
    }

    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final XFile photo = await _controller!.takePicture();
      final bytes = await photo.readAsBytes();

      final currentEmbedding =
          await FaceRecognitionService.extractEmbedding(bytes);

      if (currentEmbedding.isEmpty) {
        if (mounted && _statusBadgeText != 'Auto Scanner Aktif') {
          setState(() => _statusBadgeText = 'Auto Scanner Aktif');
        }
        return;
      }

      if (mounted) {
        setState(() => _statusBadgeText = 'Verifikasi...');
      }

      final match = FaceRecognitionService.matchFace(
        currentEmbedding,
        _registeredMembers,
        threshold: FaceRecognitionService.similarityThreshold,
      );

      if (!mounted) return;

      if (match != null) {
        final bool isLunas = match['lunas'] == true;
        _autoScanTimer?.cancel();

        // Cek status iuran: jika belum bayar (lunas == false), blokir akses masuk
        if (!isLunas) {
          setState(() {
            _recognizedMember = match;
            _scanAction = null;
            _isUnpaidRejected = true;
            _isFaceRejected = false;
            _statusBadgeText = 'Akses Ditolak';
          });

          _startCooldownCountdown(8, () {
            if (!mounted) return;
            setState(() {
              _recognizedMember = null;
              _scanAction = null;
              _isUnpaidRejected = false;
              _statusBadgeText = 'Auto Scanner Aktif';
            });
            _startContinuousFaceScanning();
          });
          return;
        }

        // Sudah lunas -> catat masuk / keluar bergantian & jeda 8 detik
        try {
          final action = await DatabaseService.recordVisitor(
            match['nama'],
            match['npm'],
            foto: match['foto'],
          );

          if (!mounted) return;
          setState(() {
            _recognizedMember = match;
            _scanAction = action;
            _isUnpaidRejected = false;
            _isFaceRejected = false;
            _statusBadgeText = 'Tercatat: $action';
          });

          _startCooldownCountdown(8, () {
            if (!mounted) return;
            setState(() {
              _recognizedMember = null;
              _scanAction = null;
              _statusBadgeText = 'Auto Scanner Aktif';
            });
            _startContinuousFaceScanning();
          });
        } catch (e) {
          debugPrint('Gagal mencatat presensi ke server: $e');
          if (!mounted) return;
          setState(() {
            _statusBadgeText = 'Gagal Koneksi Server';
          });
        }
      } else {
        // Wajah tidak dikenali / belum terdaftar -> tolak & jeda 8 detik
        _autoScanTimer?.cancel();

        setState(() {
          _recognizedMember = null;
          _scanAction = null;
          _isUnpaidRejected = false;
          _isFaceRejected = true;
          _statusBadgeText = 'Tidak Dikenali';
        });

        _startCooldownCountdown(8, () {
          if (!mounted) return;
          setState(() {
            _isFaceRejected = false;
            _statusBadgeText = 'Auto Scanner Aktif';
          });
          _startContinuousFaceScanning();
        });
      }
    } catch (e) {
      debugPrint('Error proses pemindaian: $e');
    } finally {
      _isProcessing = false;
    }
  }

  Future<void> _showExitKioskDialog() async {
    final TextEditingController passController = TextEditingController();
    String? errorText;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.lock_rounded, color: Color(0xFF0F364E)),
                  SizedBox(width: 10),
                  Text(
                    'Keluar Mode Tablet',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Masukkan password staf untuk menutup terminal presensi:',
                    style: TextStyle(fontSize: 13, color: Colors.black87),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passController,
                    obscureText: true,
                    autofocus: true,
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      hintText: 'Password (123)',
                      errorText: errorText,
                      prefixIcon: const Icon(Icons.password_rounded, size: 20),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Batal', style: TextStyle(color: Colors.grey)),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F364E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () {
                    if (passController.text.trim() == '123') {
                      Navigator.pop(context);
                      Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(builder: (_) => const DeviceModeScreen()),
                      );
                    } else {
                      setDialogState(() {
                        errorText = 'Password salah!';
                      });
                    }
                  },
                  child: const Text('Verifikasi', style: TextStyle(color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _autoScanTimer?.cancel();
    _cooldownTimer?.cancel();
    _membersSubscription?.cancel();
    _animController.dispose();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool hasAlertCard = _recognizedMember != null || _isFaceRejected;
    final bool isRejectedState = _isFaceRejected || _isUnpaidRejected;

    final Color ovalBorderColor = _isUnpaidRejected || _isFaceRejected
        ? const Color(0xFFFF5252)
        : (_recognizedMember != null
            ? const Color(0xFF00E676)
            : const Color(0xFF145E53));

    final Color badgeDotColor =
        isRejectedState ? const Color(0xFFFF5252) : const Color(0xFF00E676);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _showExitKioskDialog();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            if (_isCameraReady && _controller != null)
              SizedBox.expand(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: _controller!.value.previewSize?.height ?? 1,
                    height: _controller!.value.previewSize?.width ?? 1,
                    child: CameraPreview(_controller!),
                  ),
                ),
              )
            else
              const Center(
                child: CircularProgressIndicator(color: Color(0xFF145E53)),
              ),
            SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Image.asset(
                          'assets/logo.png',
                          height: 30,
                          errorBuilder: (context, error, stackTrace) =>
                              const Text(
                            'Visura',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Container(
                            margin: const EdgeInsets.symmetric(horizontal: 8),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: isRejectedState
                                  ? const Color(0xFFC02227)
                                      .withValues(alpha: 0.85)
                                  : Colors.black54,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: isRejectedState
                                    ? const Color(0xFFFF8A80)
                                    : Colors.white24,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: badgeDotColor,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _statusBadgeText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close,
                              color: Colors.white, size: 26),
                          onPressed: _showExitKioskDialog,
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  Center(
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: 270,
                          height: 350,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(160),
                            border: Border.all(
                              color: ovalBorderColor,
                              width: 3.5,
                            ),
                            boxShadow: isRejectedState
                                ? [
                                    BoxShadow(
                                      color: const Color(0xFFC02227)
                                          .withValues(alpha: 0.35),
                                      blurRadius: 24,
                                      spreadRadius: 4,
                                    ),
                                  ]
                                : null,
                          ),
                        ),
                        if (!hasAlertCard && !_isUnpaidRejected)
                          AnimatedBuilder(
                            animation: _laserAnimation,
                            builder: (context, child) {
                              return Positioned(
                                top: 20 + (_laserAnimation.value * 300),
                                child: Container(
                                  width: 230,
                                  height: 2,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF00E676)
                                        .withValues(alpha: 0.8),
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0xFF00E676),
                                        blurRadius: 8,
                                        spreadRadius: 2,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!hasAlertCard && !_isUnpaidRejected)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 20, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Text(
                        'Dekatkan wajah Anda ke kamera untuk presensi otomatis',
                        style: TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                    ),
                  const Spacer(),
                  const SizedBox(height: 110),
                ],
              ),
            ),
            if (_isUnpaidRejected && _recognizedMember != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 24,
                child: _buildUnpaidRejectedCard(_recognizedMember!),
              )
            else if (_recognizedMember != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 24,
                child: _buildBottomIdentityCard(),
              ),
            if (_isFaceRejected)
              Positioned(
                left: 12,
                right: 12,
                bottom: 24,
                child: _buildRejectedWarningCard(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnpaidRejectedCard(JsonMap member) {
    final foto = member['foto']?.toString() ?? '';
    final nama = member['nama'] ?? 'Mahasiswa';
    final npm = member['npm'] ?? '-';
    final kekurangan = member['kekurangan_iuran']?.toString();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFC02227), width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40C02227),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Builder(
                builder: (context) {
                  final imgProvider = ImageHelper.imageProvider(foto);
                  return CircleAvatar(
                    radius: 24,
                    backgroundColor: const Color(0xFFFFEBEE),
                    backgroundImage: imgProvider,
                    child: imgProvider == null
                        ? const Icon(Icons.person_off_rounded,
                            size: 28, color: Color(0xFFC02227))
                        : null,
                  );
                },
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFC02227),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'AKSES DITOLAK',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.4,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFEBEE),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Text(
                            'IURAN BELUM LUNAS',
                            style: TextStyle(
                              color: Color(0xFFC02227),
                              fontSize: 9,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '$nama ($npm)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1E1E1E),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (kekurangan != null &&
                              kekurangan.isNotEmpty &&
                              kekurangan != '0')
                          ? 'Belum bayar iuran (sisa Rp $kekurangan). Silakan bayar iuran terlebih dahulu sebelum masuk!'
                          : 'Belum bayar iuran. Silakan bayar iuran terlebih dahulu sebelum masuk!',
                      style: const TextStyle(
                        fontSize: 11,
                        color: Color(0xFF424242),
                        height: 1.3,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_cooldownSeconds > 0) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFFFEBEE),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Peringatan tampil $_cooldownSeconds detik — Bayar iuran dulu untuk dapat masuk',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFC02227),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildRejectedWarningCard() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFC02227), width: 2),
        boxShadow: const [
          BoxShadow(
            color: Color(0x40C02227),
            blurRadius: 20,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFFFEBEE),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.gpp_bad_rounded,
              color: Color(0xFFC02227),
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFC02227),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'AKSES DITOLAK',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 9.5,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _cooldownSeconds > 0
                          ? 'Scan ulang dalam ${_cooldownSeconds}d'
                          : '',
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF757575),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                const Text(
                  'Wajah Tidak Dikenali / Belum Terdaftar',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E1E1E),
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'Pastikan pencahayaan cukup atau hubungi petugas perpustakaan untuk pendaftaran biometrik.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF555555),
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomIdentityCard() {
    final member = _recognizedMember!;
    final foto = member['foto']?.toString() ?? '';
    final nama = member['nama'] ?? 'Mahasiswa';
    final npm = member['npm'] ?? '-';
    final jurusan = member['prodi'] ?? 'Informatika';
    final bool isMasuk = _scanAction != 'Keluar';
    final bool isLunas = member['lunas'] == true;
    final rawBorrowed = (member['borrowed_books'] as List?) ?? [];
    final List<JsonMap> borrowedBooks = rawBorrowed.map((b) {
      if (b is Map) return Map<String, dynamic>.from(b);
      return {'judul': b.toString(), 'kode': '-'};
    }).toList();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isMasuk ? const Color(0xFF1B6B5D) : const Color(0xFFC02227),
          width: 1.5,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 18,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                flex: 38,
                child: Row(
                  children: [
                    Builder(
                      builder: (context) {
                        final imgProvider = ImageHelper.imageProvider(foto);
                        return CircleAvatar(
                          radius: 24,
                          backgroundColor: const Color(0xFFDCE8F5),
                          backgroundImage: imgProvider,
                          child: imgProvider == null
                              ? const Icon(Icons.person,
                                  size: 28, color: Color(0xFF1B4965))
                              : null,
                        );
                      },
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            nama,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'NPM: $npm',
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF424242),
                            ),
                          ),
                          Text(
                            'Jurusan: $jurusan',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 10,
                              color: Color(0xFF424242),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 64,
                color: const Color(0xFFE2E4E8),
                margin: const EdgeInsets.symmetric(horizontal: 8),
              ),
              Expanded(
                flex: 25,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Status Akses',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF333333),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isMasuk
                            ? const Color(0xFF1B6B5D)
                            : const Color(0xFFC02227),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isMasuk ? 'MASUK' : 'KELUAR',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Status Iuran',
                      style: TextStyle(
                        fontSize: 10.5,
                        color: Color(0xFF333333),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 2.5),
                      decoration: BoxDecoration(
                        color: isLunas
                            ? const Color(0xFF1B6B5D)
                            : const Color(0xFFC02227),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        isLunas ? 'LUNAS' : 'BELUM',
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                width: 1,
                height: 64,
                color: const Color(0xFFE2E4E8),
                margin: const EdgeInsets.symmetric(horizontal: 8),
              ),
              Expanded(
                flex: 37,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Buku Dipinjam',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 4),
                    if (borrowedBooks.isEmpty)
                      const Text(
                        'Tidak ada pinjaman',
                        style: TextStyle(fontSize: 9.5, color: Colors.grey),
                      )
                    else ...[
                      Builder(
                        builder: (context) {
                          final due0 = DatabaseService.checkBorrowDueStatus(
                            borrowedBooks[0],
                          );
                          final bool overdue0 = due0['isOverdue'] == true;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '1. ${borrowedBooks[0]['judul'] ?? 'Buku'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  color: Colors.black87,
                                ),
                              ),
                              Text(
                                due0['text']?.toString() ?? '-',
                                style: TextStyle(
                                  fontSize: 8.5,
                                  color: overdue0
                                      ? const Color(0xFFE53935)
                                      : const Color(0xFF145E53),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (borrowedBooks.length > 1) ...[
                                const SizedBox(height: 2),
                                Builder(
                                  builder: (context) {
                                    final due1 =
                                        DatabaseService.checkBorrowDueStatus(
                                      borrowedBooks[1],
                                    );
                                    final bool overdue1 =
                                        due1['isOverdue'] == true;
                                    return Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '2. ${borrowedBooks[1]['judul'] ?? 'Buku'}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 9.5,
                                            color: Colors.black87,
                                          ),
                                        ),
                                        Text(
                                          due1['text']?.toString() ?? '-',
                                          style: TextStyle(
                                            fontSize: 8.5,
                                            color: overdue1
                                                ? const Color(0xFFE53935)
                                                : const Color(0xFF757575),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                            ],
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (_cooldownSeconds > 0) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 10),
              decoration: BoxDecoration(
                color: const Color(0xFFF3F5F7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Jeda $_cooldownSeconds detik — Scan berikutnya akan tercatat sebagai ${isMasuk ? "KELUAR" : "MASUK"}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF0F364E),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}