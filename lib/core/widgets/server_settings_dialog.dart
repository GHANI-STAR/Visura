import 'package:flutter/material.dart';
import 'package:visura/core/widgets/visura_animations.dart';
import '../database/firebase_service.dart';
import '../services/api_servicec.dart';

Future<void> showServerSettingsDialog(BuildContext context) async {
  final parentContext = context;
  final controller = TextEditingController(text: ApiService.baseUrl);
  bool isTesting = false;
  bool isSaving = false;
  bool? testOk;
  String? testMessage;

  await showVisuraDialog(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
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
                  onPressed: () => Navigator.pop(ctx),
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
                    controller: controller,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    style: const TextStyle(fontSize: 13.5),
                    decoration: InputDecoration(
                      hintText: 'https://visura-api.onrender.com',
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
                    'Catatan: Paket gratis Render dapat membutuhkan ±20–30 detik saat bangun pertama kali (cold start).',
                    style: TextStyle(
                      fontSize: 11,
                      color: Color(0xFF757575),
                      height: 1.3,
                    ),
                  ),
                  if (testMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: testOk == true
                            ? const Color(0xFFE6F4EA)
                            : const Color(0xFFFDE8E8),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: testOk == true
                              ? const Color(0xFF145E53)
                              : const Color(0xFFC02227),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            testOk == true
                                ? Icons.check_circle_rounded
                                : Icons.error_rounded,
                            size: 17,
                            color: testOk == true
                                ? const Color(0xFF145E53)
                                : const Color(0xFFC02227),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              testMessage!,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: testOk == true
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
              Row(
                children: [
                  TextButton(
                    onPressed: (isTesting || isSaving)
                        ? null
                        : () async {
                            await ApiService.resetBaseUrl();
                            controller.text = ApiService.baseUrl;
                            DatabaseService.refreshAll();
                            setDialogState(() {
                              testOk = null;
                              testMessage =
                                  'URL dikembalikan ke default (${ApiService.baseUrl}).';
                            });
                          },
                    child: const Text(
                      'Reset',
                      style: TextStyle(color: Color(0xFFC02227)),
                    ),
                  ),
                  const Spacer(),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0F364E),
                      side: const BorderSide(color: Color(0xFF0F364E)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: (isTesting || isSaving)
                        ? null
                        : () async {
                            setDialogState(() {
                              isTesting = true;
                              testMessage = null;
                            });
                            final res = await ApiService.testConnection(
                              controller.text,
                            );
                            if (dialogCtx.mounted) {
                              setDialogState(() {
                                isTesting = false;
                                testOk = res['ok'] == true;
                                testMessage = res['message']?.toString();
                                if (testOk == true && res['url'] != null) {
                                  controller.text = res['url'].toString();
                                }
                              });
                            }
                          },
                    child: isTesting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Tes Koneksi'),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF145E53),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: (isTesting || isSaving)
                        ? null
                        : () async {
                            final raw = controller.text;
                            if (!ApiService.isValidUrl(raw)) {
                              setDialogState(() {
                                testOk = false;
                                testMessage =
                                    'URL tidak valid. Masukkan URL seperti https://visura-api.onrender.com';
                              });
                              return;
                            }
                            setDialogState(() => isSaving = true);
                            await ApiService.setBaseUrl(raw);
                            DatabaseService.refreshAll();
                            if (ctx.mounted) {
                              Navigator.pop(ctx);
                            }
                            if (parentContext.mounted) {
                              AppNotification.show(
                                parentContext,
                                'Server diatur ke ${ApiService.baseUrl}',
                              );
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
              ),
            ],
          );
        },
      );
    },
  );
  controller.dispose();
}
