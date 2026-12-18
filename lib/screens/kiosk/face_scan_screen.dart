import 'dart:async';

import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import 'package:visura/screens/admin/admin_home_screen.dart';
import 'package:visura/screens/admin/face_enrollment_screen.dart';

import '../../core/database/firebase_service.dart';
import '../../core/services/face_recognition_service.dart';
import '../../core/utils/image_helper.dart';
import '../../core/widgets/server_settings_dialog.dart';

typedef JsonMap = Map<String, dynamic>;
typedef DoubleList = List<double>;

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
  bool _isDialogOpen = false;
  String _statusBadgeText = 'Auto Scanner Aktif';
  int _cooldownSeconds = 0;

  JsonMap? _recognizedMember;
  String? _scanAction;
  List<JsonMap> _registeredMembers = [];
  List<JsonMap> _registeredAdmins = [];
  StreamSubscription? _membersSubscription;
  StreamSubscription? _adminsSubscription;

  late AnimationController _animController;
  late Animation<double> _laserAnimation;

  @override
  void initState() {
    super.initState();
    _initScannerAnimation();
    _initCamera();
    _listenToData();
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

  void _listenToData() {
    _membersSubscription = DatabaseService.getMembers().listen((members) {
      if (mounted) {
        setState(() {
          _registeredMembers = List<JsonMap>.from(members);
        });
      }
    });

    _adminsSubscription = DatabaseService.getAdmins().listen((admins) {
      if (mounted) {
        setState(() {
          _registeredAdmins = List<JsonMap>.from(admins);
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
          !_isDialogOpen &&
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

  void _goToAdminHome({String? adminName}) {
    _autoScanTimer?.cancel();
    _cooldownTimer?.cancel();
    if (adminName != null && mounted) {
      AppNotification.show(
        context,
        'Selamat datang, Admin $adminName!',
        backgroundColor: const Color(0xFF145E53),
      );
    }
    Navigator.pushReplacement(
      context,
      VisuraRoute(
        page: const AdminHomeScreen(),
        type: VisuraTransitionType.fadeScale,
      ),
    );
  }

  // POPUP VERIFIKASI SAAT WAJAH ADMIN TERDETEKSI
  Future<void> _showAdminDetectedDialog(JsonMap admin) async {
    _isDialogOpen = true;
    final String nama = admin['nama']?.toString() ?? 'Admin';
    final String foto = admin['foto']?.toString() ?? '';

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          contentPadding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Builder(
                builder: (context) {
                  final imgProvider = ImageHelper.imageProvider(foto);
                  return CircleAvatar(
                    radius: 42,
                    backgroundColor: const Color(0xFFEAF5F2),
                    backgroundImage: imgProvider,
                    child: imgProvider == null
                        ? const Icon(
                            Icons.admin_panel_settings_rounded,
                            size: 42,
                            color: Color(0xFF145E53),
                          )
                        : null,
                  );
                },
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFEAF5F2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'ADMIN TERDETEKSI',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF145E53),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                nama,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Apakah Anda ingin pindah ke halaman Admin?',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: Color(0xFF616161)),
              ),
            ],
          ),
          actionsAlignment: MainAxisAlignment.spaceEvenly,
          actions: [
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFD0D5DD)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
              },
              child: const Text(
                'Batal',
                style: TextStyle(
                  color: Color(0xFF475467),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF145E53),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
              ),
              onPressed: () {
                Navigator.pop(ctx);
                _goToAdminHome(adminName: nama);
              },
              child: const Text(
                'Masuk Admin',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );

    _isDialogOpen = false;
    if (mounted) {
      setState(() => _statusBadgeText = 'Auto Scanner Aktif');
      _startContinuousFaceScanning();
    }
  }

  Future<void> _detectAndRecognizeFace() async {
    if (_registeredAdmins.isEmpty && _registeredMembers.isEmpty) {
      if (mounted) {
        setState(() => _statusBadgeText = 'Data Wajah Kosong');
      }
      return;
    }

    if (_isProcessing) return;
    _isProcessing = true;

    try {
      final XFile photo = await _controller!.takePicture();
      final bytes = await photo.readAsBytes();

      final currentEmbedding = await FaceRecognitionService.extractEmbedding(
        bytes,
      );

      if (currentEmbedding.isEmpty) {
        if (mounted && _statusBadgeText != 'Auto Scanner Aktif') {
          setState(() => _statusBadgeText = 'Auto Scanner Aktif');
        }
        return;
      }

      if (mounted) {
        setState(() => _statusBadgeText = 'Verifikasi...');
      }

      // 1. CEK WAJAH ADMIN DULU
      if (_registeredAdmins.isNotEmpty) {
        final adminMatch = FaceRecognitionService.matchFace(
          currentEmbedding,
          _registeredAdmins,
          threshold: FaceRecognitionService.similarityThreshold,
        );
        if (adminMatch != null && mounted) {
          _autoScanTimer?.cancel();
          _showAdminDetectedDialog(adminMatch);
          return;
        }
      }

      // 2. JIKA BUKAN ADMIN, CEK WAJAH MAHASISWA (ALGORITMA NORMAL)
      final match = FaceRecognitionService.matchFace(
        currentEmbedding,
        _registeredMembers,
        threshold: FaceRecognitionService.similarityThreshold,
      );

      if (!mounted) return;

      if (match != null) {
        final bool isLunas = DatabaseService.isMemberSubscriptionPaid(match);
        final bool isInside = match['is_inside'] == true ||
            DatabaseService.isMemberInside(match['npm']?.toString() ?? '');
        _autoScanTimer?.cancel();

        if (!isLunas && !isInside) {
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

        try {
          final action = await DatabaseService.recordVisitor(
            match['nama']?.toString() ?? '',
            match['npm']?.toString() ?? '',
            foto: match['foto']?.toString(),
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
          _startCooldownCountdown(4, () {
            if (!mounted) return;
            setState(() {
              _statusBadgeText = 'Auto Scanner Aktif';
            });
            _startContinuousFaceScanning();
          });
        }
      } else {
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

  // DIALOG 1: DAFTAR ADMIN BARU (Pakai FaceEnrollmentScreen 3 Sudut: Depan, Kiri, Kanan)
  Future<void> _showRegisterAdminDialog() async {
    _autoScanTimer?.cancel();
    _isDialogOpen = true;

    final nameController = TextEditingController();
    final passController = TextEditingController();
    DoubleList? capturedEmbedding;
    List<DoubleList>? capturedEmbeddings;
    String capturedPhotoPath = '';
    bool isCapturing = false;
    bool isSaving = false;
    String? errorText;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(
                    Icons.person_add_alt_1_rounded,
                    color: Color(0xFF145E53),
                  ),
                  SizedBox(width: 10),
                  Text(
                    'Daftar Admin',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Daftarkan nama, wajah, dan password untuk masuk ke halaman Admin:',
                      style: TextStyle(fontSize: 12.5, color: Colors.black87),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nameController,
                      decoration: InputDecoration(
                        labelText: 'Nama Admin',
                        prefixIcon: const Icon(Icons.person_outline, size: 20),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: passController,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Password Switch',
                        prefixIcon: const Icon(
                          Icons.password_rounded,
                          size: 20,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          side: BorderSide(
                            color: capturedEmbedding != null
                                ? const Color(0xFF145E53)
                                : const Color(0xFF0F364E),
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: isCapturing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Icon(
                                capturedEmbedding != null
                                    ? Icons.check_circle_rounded
                                    : Icons.face_retouching_natural_rounded,
                                color: capturedEmbedding != null
                                    ? const Color(0xFF145E53)
                                    : const Color(0xFF0F364E),
                              ),
                        label: Text(
                          isCapturing
                              ? 'Membuka kamera...'
                              : (capturedEmbedding != null
                                    ? 'Wajah Berhasil Direkam'
                                    : 'Scan Wajah (3 Sudut)'),
                          style: TextStyle(
                            color: capturedEmbedding != null
                                ? const Color(0xFF145E53)
                                : const Color(0xFF0F364E),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: isCapturing
                            ? null
                            : () async {
                                setDialogState(() {
                                  isCapturing = true;
                                  errorText = null;
                                });

                                // Lepas kamera Kiosk dulu sebelum buka FaceEnrollmentScreen
                                final oldCam = _controller;
                                _controller = null;
                                if (mounted) {
                                  setState(() => _isCameraReady = false);
                                }
                                await oldCam?.dispose();
                                if (!mounted) return;

                                final adminName = nameController.text.trim();
                                final result = await Navigator.push<JsonMap>(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => FaceEnrollmentScreen(
                                      memberName: adminName.isEmpty
                                          ? 'Admin'
                                          : adminName,
                                    ),
                                  ),
                                );

                                if (!ctx.mounted) return;
                                if (result != null &&
                                    result['embedding'] != null) {
                                  final rawMulti = result['embeddings'];
                                  List<DoubleList>? parsedMulti;
                                  if (rawMulti is List) {
                                    parsedMulti = rawMulti
                                        .whereType<List>()
                                        .map(
                                          (vec) => vec
                                              .map((e) => (e as num).toDouble())
                                              .toList(),
                                        )
                                        .toList();
                                  }
                                  setDialogState(() {
                                    capturedEmbedding =
                                        (result['embedding'] as List)
                                            .map((e) => (e as num).toDouble())
                                            .toList();
                                    capturedEmbeddings = parsedMulti;
                                    capturedPhotoPath =
                                        result['photoPath']?.toString() ?? '';
                                    isCapturing = false;
                                    errorText = null;
                                  });
                                } else {
                                  // Kalau user batal scan wajah, nyalakan lagi kamera Kiosk
                                  if (mounted) {
                                    await _initCamera();
                                  }
                                  if (!ctx.mounted) return;
                                  setDialogState(() {
                                    isCapturing = false;
                                  });
                                }
                              },
                      ),
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        errorText!,
                        style: const TextStyle(
                          color: Color(0xFFC02227),
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isSaving ? null : () => Navigator.pop(ctx),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF145E53),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: isSaving
                      ? null
                      : () async {
                          final nama = nameController.text.trim();
                          final pass = passController.text.trim();
                          if (nama.isEmpty || pass.isEmpty) {
                            setDialogState(() {
                              errorText = 'Nama dan password wajib diisi!';
                            });
                            return;
                          }
                          if (capturedEmbedding == null) {
                            setDialogState(() {
                              errorText =
                                  'Silakan scan wajah admin terlebih dahulu!';
                            });
                            return;
                          }

                          setDialogState(() {
                            isSaving = true;
                            errorText = null;
                          });

                          try {
                            await DatabaseService.addAdmin(
                              nama: nama,
                              password: pass,
                              faceEmbedding: capturedEmbedding!,
                              foto: capturedPhotoPath,
                              embeddings: capturedEmbeddings,
                            );

                            if (ctx.mounted) Navigator.pop(ctx);
                            if (mounted) {
                              _goToAdminHome(adminName: nama);
                            }
                          } catch (e) {
                            if (ctx.mounted) {
                              setDialogState(() {
                                isSaving = false;
                                errorText = e.toString().replaceFirst(
                                  'Exception: ',
                                  '',
                                );
                              });
                            }
                          }
                        },
                  child: isSaving
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Simpan',
                          style: TextStyle(color: Colors.white),
                        ),
                ),
              ],
            );
          },
        );
      },
    );

    _isDialogOpen = false;
    if (mounted) {
      if (!_isCameraReady || _controller == null) {
        await _initCamera();
      } else {
        _startContinuousFaceScanning();
      }
    }
  }

  // DIALOG 2: SWITCH ADMIN (Opsi kedua login pakai Password)
  Future<void> _showSwitchAdminDialog() async {
    _autoScanTimer?.cancel();
    _isDialogOpen = true;

    final passController = TextEditingController();
    String? errorText;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              title: const Row(
                children: [
                  Icon(Icons.swap_horiz_rounded, color: Color(0xFF0F364E)),
                  SizedBox(width: 10),
                  Text(
                    'Switch ke Admin',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Masukkan password admin yang sudah didaftarkan:',
                    style: TextStyle(fontSize: 13, color: Colors.black87),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: passController,
                    obscureText: true,
                    autofocus: true,
                    textAlignVertical: TextAlignVertical.center,
                    decoration: InputDecoration(
                      hintText: _registeredAdmins.isEmpty
                          ? 'Password default: 123'
                          : 'Password Admin',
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
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'Batal',
                    style: TextStyle(color: Colors.grey),
                  ),
                ),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0F364E),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    try {
                      final admin = await DatabaseService.verifyAdminPassword(
                        passController.text,
                      );
                      if (admin != null) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          _goToAdminHome(adminName: admin['nama']?.toString());
                        }
                      } else {
                        setDialogState(() {
                          errorText = 'Password admin salah!';
                        });
                      }
                    } catch (e) {
                      setDialogState(() {
                        errorText = e.toString().replaceFirst('Exception: ', '');
                      });
                    }
                  },
                  child: const Text(
                    'Masuk',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    _isDialogOpen = false;
    _startContinuousFaceScanning();
  }

  @override
  void dispose() {
    _autoScanTimer?.cancel();
    _cooldownTimer?.cancel();
    _membersSubscription?.cancel();
    _adminsSubscription?.cancel();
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

    final Color badgeDotColor = isRejectedState
        ? const Color(0xFFFF5252)
        : const Color(0xFF00E676);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) {
          _showSwitchAdminDialog();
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
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        GestureDetector(
                          onLongPress: () => showServerSettingsDialog(context),
                          child: Image.asset(
                            'assets/logo.png',
                            height: 28,
                            errorBuilder: (context, error, stackTrace) =>
                                const Text(
                              'Visura',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.center,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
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
                                    width: 7,
                                    height: 7,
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
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Tombol Daftar Admin
                        IconButton(
                          tooltip: 'Daftar Admin',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black45,
                          ),
                          icon: const Icon(
                            Icons.person_add_alt_1_rounded,
                            color: Colors.white,
                            size: 21,
                          ),
                          onPressed: _showRegisterAdminDialog,
                        ),
                        const SizedBox(width: 4),
                        // Tombol Switch Admin (Password)
                        IconButton(
                          tooltip: 'Switch Admin',
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black45,
                          ),
                          icon: const Icon(
                            Icons.swap_horiz_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          onPressed: _showSwitchAdminDialog,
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
                        horizontal: 20,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(24),
                      ),
                      child: const Text(
                        'Dekatkan wajah untuk presensi atau login admin',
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
                        ? const Icon(
                            Icons.person_off_rounded,
                            size: 28,
                            color: Color(0xFFC02227),
                          )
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
                            horizontal: 8,
                            vertical: 2,
                          ),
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
                            horizontal: 7,
                            vertical: 2,
                          ),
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
                        horizontal: 8,
                        vertical: 2,
                      ),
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
                              ? const Icon(
                                  Icons.person,
                                  size: 28,
                                  color: Color(0xFF1B4965),
                                )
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