import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../../core/database/firebase_service.dart';
import '../../core/utils/image_helper.dart';
import 'camera_capture_screen.dart';

class AddBookScreen extends StatefulWidget {
  const AddBookScreen({super.key});

  @override
  State<AddBookScreen> createState() => _AddBookScreenState();
}

class _AddBookScreenState extends State<AddBookScreen> {
  final _judulController = TextEditingController();
  final _kodeController = TextEditingController();
  final _penulisController = TextEditingController();
  final _deskripsiController = TextEditingController();

  final List<String> _daftarKategori = const [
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

  String _selectedKategori = '-';
  String _selectedTahun = '-';
  String? _coverPath;
  int _shakeCount = 0;
  bool _isSaving = false;
  final ImagePicker _picker = ImagePicker();

  @override
  void dispose() {
    _judulController.dispose();
    _kodeController.dispose();
    _penulisController.dispose();
    _deskripsiController.dispose();
    super.dispose();
  }

  void _showImagePickerModal() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        return SafeArea(
          child: Wrap(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_rounded,
                  color: Color(0xFF145E53),
                ),
                title: const Text('Buka Kamera Langsung'),
                onTap: () async {
                  Navigator.pop(context);
                  final photoPath = await Navigator.push<String>(
                    context,
                    VisuraRoute(
                      page: const CameraCaptureScreen(),
                      type: VisuraTransitionType.slideUp,
                    ),
                  );
                  if (photoPath != null) setState(() => _coverPath = photoPath);
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.folder_open_rounded,
                  color: Color(0xFF145E53),
                ),
                title: const Text('Pilih dari File / Galeri'),
                onTap: () async {
                  Navigator.pop(context);
                  final picked =
                      await _picker.pickImage(source: ImageSource.gallery);
                  if (picked != null) setState(() => _coverPath = picked.path);
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _saveBook() async {
    if (_isSaving) return;

    if (_judulController.text.trim().isEmpty ||
        _kodeController.text.trim().isEmpty) {
      setState(() => _shakeCount++);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Judul dan Kode Buku wajib diisi!'),
          backgroundColor: Colors.redAccent,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    final newBook = {
      'judul': _judulController.text.trim(),
      'kode': _kodeController.text.trim(),
      'penulis': _penulisController.text.trim().isEmpty
          ? 'Anonim'
          : _penulisController.text.trim(),
      'kategori': _selectedKategori,
      'tahun_terbit': _selectedTahun,
      'deskripsi': _deskripsiController.text.trim(),
      'cover': _coverPath ?? '',
    };

    try {
      await DatabaseService.addBook(newBook);
      if (!mounted) return;
      Navigator.pop(
        context,
        'Buku "${_judulController.text.trim()}" berhasil disimpan!',
      );
    } catch (e) {
      if (!mounted) return;
      AppNotification.show(
        context,
        e.toString().replaceAll('Exception: ', ''),
        backgroundColor: Colors.redAccent,
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
                      'Tambah Buku',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 40),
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
                    padding: const EdgeInsets.fromLTRB(20, 22, 20, 30),
                    child: VisuraShake(
                      shakeCount: _shakeCount,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          VisuraEntrance(
                            delay: const Duration(milliseconds: 60),
                            child: VisuraPressScale(
                              child: InkWell(
                                borderRadius: BorderRadius.circular(18),
                                onTap: _showImagePickerModal,
                                child: Container(
                                  height: 180,
                                  width: double.infinity,
                                  decoration: BoxDecoration(
                                    color: Colors.white,
                                    borderRadius: BorderRadius.circular(18),
                                    border: Border.all(
                                      color: const Color(0xFF145E53),
                                      width: 1.5,
                                    ),
                                  ),
                                  child: AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 260),
                                    child: _coverPath != null
                                        ? ClipRRect(
                                            key: ValueKey(_coverPath),
                                            borderRadius:
                                                BorderRadius.circular(16),
                                            child: SizedBox(
                                              width: double.infinity,
                                              height: double.infinity,
                                              child: ImageHelper.buildImage(
                                                _coverPath,
                                                fit: BoxFit.cover,
                                                fallback: const Icon(
                                                  Icons.menu_book_rounded,
                                                  size: 52,
                                                  color: Color(0xFF145E53),
                                                ),
                                              ),
                                            ),
                                          )
                                        : const Column(
                                            key: ValueKey('no_cover'),
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                Icons.camera_alt,
                                                size: 62,
                                                color: Color(0xFF145E53),
                                              ),
                                              SizedBox(height: 12),
                                              Text(
                                                'Upload Cover Buku',
                                                style: TextStyle(
                                                  fontWeight: FontWeight.bold,
                                                  fontSize: 14,
                                                  color: Colors.black87,
                                                ),
                                              ),
                                            ],
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 22),
                          VisuraEntrance(
                            delay: const Duration(milliseconds: 120),
                            child: Column(
                              children: [
                                _buildFormRow(
                                  'Judul',
                                  _judulController,
                                  'Input Judul Buku',
                                ),
                                _buildFormRow(
                                  'Kode',
                                  _kodeController,
                                  'Input Kode Buku',
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                ),
                                _buildFormRow(
                                  'Penulis',
                                  _penulisController,
                                  'Input Nama Penulis',
                                ),

                                // Dropdown Kategori Buku
                                _buildDropdownRow(
                                  label: 'Kategori',
                                  value: _selectedKategori,
                                  items: _daftarKategori,
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _selectedKategori = val);
                                    }
                                  },
                                ),

                                // Dropdown Tahun Terbit Buku
                                _buildDropdownRow(
                                  label: 'Tahun Terbit',
                                  value: _selectedTahun,
                                  items: _daftarTahun,
                                  onChanged: (val) {
                                    if (val != null) {
                                      setState(() => _selectedTahun = val);
                                    }
                                  },
                                ),

                                _buildFormRow(
                                  'Deskripsi',
                                  _deskripsiController,
                                  'Input Deskripsi',
                                  maxLines: 3,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 24),
                          VisuraEntrance(
                            delay: const Duration(milliseconds: 180),
                            child: VisuraPressScale(
                              child: Container(
                                width: double.infinity,
                                height: 50,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(25),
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
                                child: ElevatedButton(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: Colors.transparent,
                                    shadowColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(25),
                                    ),
                                  ),
                                  onPressed: _isSaving ? null : _saveBook,
                                  child: _isSaving
                                      ? const SizedBox(
                                          width: 22,
                                          height: 22,
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2.5,
                                          ),
                                        )
                                      : const Text(
                                          'Simpan Buku Baru',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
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

  Widget _buildDropdownRow({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD6DBE2)),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: value,
                  isExpanded: true,
                  icon: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: Color(0xFF145E53),
                  ),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: Colors.black87,
                    fontWeight: FontWeight.w500,
                  ),
                  items: items.map((String item) {
                    return DropdownMenuItem<String>(
                      value: item,
                      child: Text(item),
                    );
                  }).toList(),
                  onChanged: onChanged,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFormRow(
    String label,
    TextEditingController controller,
    String hint, {
    int maxLines = 1,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment:
            maxLines > 1 ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 13.5,
                color: Colors.black87,
              ),
            ),
          ),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD6DBE2)),
              ),
              child: TextField(
                controller: controller,
                maxLines: maxLines,
                keyboardType: keyboardType,
                inputFormatters: inputFormatters,
                style: const TextStyle(fontSize: 13.5),
                decoration: InputDecoration(
                  isDense: true,
                  hintText: hint,
                  hintStyle: const TextStyle(
                    color: Color(0xFFB0B6C1),
                    fontSize: 13,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}