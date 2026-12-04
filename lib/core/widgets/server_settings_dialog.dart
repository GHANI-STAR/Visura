import 'package:flutter/material.dart';
import '../database/firebase_service.dart';
import '../services/api_servicec.dart';

Future<void> showServerSettingsDialog(BuildContext context) async {
  final savedUrl = await showDialog<String>(
    context: context,
    builder: (_) => const _ServerSettingsDialog(),
  );

  if (savedUrl != null && context.mounted) {
    AppNotification.show(context, 'Server diatur ke $savedUrl');
  }
}

class _ServerSettingsDialog extends StatefulWidget {
  const _ServerSettingsDialog();

  @override
  State<_ServerSettingsDialog> createState() => _ServerSettingsDialogState();
}

class _ServerSettingsDialogState extends State<_ServerSettingsDialog> {
  late final TextEditingController _controller;
  bool _isTesting = false;
  bool _isSaving = false;
  bool? _testOk;
  String? _testMessage;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ApiService.baseUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _handleReset() async {
    await ApiService.resetBaseUrl();
    DatabaseService.refreshAll();
    if (!mounted) return;
    setState(() {
      _controller.text = ApiService.baseUrl;
      _testOk = null;
      _testMessage = 'URL dikembalikan ke default (${ApiService.baseUrl}).';
    });
  }

  Future<void> _handleTest() async {
    setState(() {
      _isTesting = true;
      _testMessage = null;
    });
    final res = await ApiService.testConnection(_controller.text);
    if (!mounted) return;
    setState(() {
      _isTesting = false;
      _testOk = res['ok'] == true;
      _testMessage = res['message']?.toString();
      if (_testOk == true && res['url'] != null) {
        _controller.text = res['url'].toString();
      }
    });
  }

  Future<void> _handleSave() async {
    final raw = _controller.text;
    if (!ApiService.isValidUrl(raw)) {
      setState(() {
        _testOk = false;
        _testMessage =
            'URL tidak valid. Masukkan URL seperti https://visura-production.up.railway.app';
      });
      return;
    }

    setState(() => _isSaving = true);
    await ApiService.setBaseUrl(raw);
    DatabaseService.refreshAll();
    if (mounted) {
      Navigator.pop(context, ApiService.baseUrl);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLocal = ApiService.isLocalhost;
    final isConnected = DatabaseService.isServerConnected.value;

    final Color statusBg;
    final Color statusFg;
    final String statusLabel;

    if (isConnected && !isLocal) {
      statusBg = const Color(0xFFE6F4EA);
      statusFg = const Color(0xFF145E53);
      statusLabel = 'Terhubung ke Cloud';
    } else if (isConnected && isLocal) {
      statusBg = const Color(0xFFFFF7E6);
      statusFg = const Color(0xFFB26A00);
      statusLabel = 'Terhubung (Localhost)';
    } else if (isLocal) {
      statusBg = const Color(0xFFFFF7E6);
      statusFg = const Color(0xFFB26A00);
      statusLabel = 'Mode Localhost (Hanya PC ini)';
    } else {
      statusBg = const Color(0xFFFDE8E8);
      statusFg = const Color(0xFFC02227);
      statusLabel = 'Server Tidak Terjangkau';
    }

    return AlertDialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
      ),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 14, 0),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF5F2),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Icons.cloud_sync_rounded,
              color: Color(0xFF145E53),
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Konfigurasi Server',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20, color: Colors.grey),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: statusFg,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusFg,
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Aktif: ${ApiService.baseUrl}',
              style: const TextStyle(
                fontSize: 11.5,
                color: Color(0xFF5F6368),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'URL Server Backend (HTTPS)',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              style: const TextStyle(fontSize: 13.5),
              decoration: InputDecoration(
                hintText: 'https://visura-production.up.railway.app',
                hintStyle: const TextStyle(
                  fontSize: 12.5,
                  color: Colors.grey,
                ),
                prefixIcon: const Icon(
                  Icons.link_rounded,
                  color: Color(0xFF145E53),
                  size: 20,
                ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: Color(0xFF145E53),
                    width: 1.6,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Masukkan URL backend cloud (Railway / Render). Pastikan perangkat terhubung ke internet.',
              style: TextStyle(
                fontSize: 11,
                color: Color(0xFF757575),
                height: 1.3,
              ),
            ),
            if (_testMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _testOk == true
                      ? const Color(0xFFE6F4EA)
                      : const Color(0xFFFDE8E8),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _testOk == true
                        ? const Color(0xFF145E53)
                        : const Color(0xFFC02227),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _testOk == true
                          ? Icons.check_circle_rounded
                          : Icons.error_rounded,
                      size: 17,
                      color: _testOk == true
                          ? const Color(0xFF145E53)
                          : const Color(0xFFC02227),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _testMessage!,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: _testOk == true
                              ? const Color(0xFF145E53)
                              : const Color(0xFFC02227),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              onPressed: (_isTesting || _isSaving) ? null : _handleReset,
              child: const Text(
                'Reset',
                style: TextStyle(color: Color(0xFFC02227)),
              ),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF0F364E),
                side: const BorderSide(color: Color(0xFF0F364E)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (_isTesting || _isSaving) ? null : _handleTest,
              child: _isTesting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Tes Koneksi'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF145E53),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: (_isTesting || _isSaving) ? null : _handleSave,
              child: _isSaving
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
        ),
      ],
    );
  }
}
