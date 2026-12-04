import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:visura/core/database/firebase_service.dart';
import 'package:visura/core/services/api_servicec.dart';
import 'package:visura/core/utils/image_helper.dart';
import 'package:visura/core/widgets/server_settings_dialog.dart';

void main() {
  group('ApiService URL helpers', () {
    test('defaultBaseUrl points to Railway production deployment', () {
      expect(
        ApiService.defaultBaseUrl,
        'https://visura-production.up.railway.app',
      );
    });

    test('normalizeUrl trims whitespace, trailing slashes, and defaults to https', () {
      expect(
        ApiService.normalizeUrl('  visura-production.up.railway.app///  '),
        'https://visura-production.up.railway.app',
      );
      expect(
        ApiService.normalizeUrl('http://192.168.1.10:8000/'),
        'http://192.168.1.10:8000',
      );
      expect(ApiService.normalizeUrl('   '), '');
    });

    test('isValidUrl validates http/https URLs accurately', () {
      expect(
        ApiService.isValidUrl('https://visura-production.up.railway.app'),
        isTrue,
      );
      expect(ApiService.isValidUrl('visura-production.up.railway.app'), isTrue);
      expect(ApiService.isValidUrl('http://127.0.0.1:8000'), isTrue);
      expect(ApiService.isValidUrl(''), isFalse);
      expect(ApiService.isValidUrl('https://'), isFalse);
      expect(ApiService.isValidUrl('http://'), isFalse);
    });
  });

  group('ImageHelper cross-device resolution', () {
    test('returns MemoryImage for base64 data URI', () {
      const sampleDataUri =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=';
      final provider = ImageHelper.imageProvider(sampleDataUri);
      expect(provider, isA<MemoryImage>());
    });

    test('returns NetworkImage for http/https URLs', () {
      final provider =
          ImageHelper.imageProvider('https://example.com/avatar.jpg');
      expect(provider, isA<NetworkImage>());
    });

    test('returns null for empty or nonexistent local file paths', () {
      expect(ImageHelper.imageProvider(null), isNull);
      expect(ImageHelper.imageProvider(''), isNull);
      expect(
        ImageHelper.imageProvider('C:/nonexistent/visura/missing_photo.jpg'),
        isNull,
      );
    });
  });

  group('DatabaseService.checkDueStatus', () {
    test('marks past dates as overdue and future dates as remaining', () {
      final past =
          DateTime.now().subtract(const Duration(days: 2)).toIso8601String();
      final overdueResult = DatabaseService.checkDueStatus(past);
      expect(overdueResult['isOverdue'], isTrue);
      expect(overdueResult['text'].toString(), contains('Terlambat'));

      final future = DateTime.now()
          .add(const Duration(days: 3, hours: 1))
          .toIso8601String();
      final activeResult = DatabaseService.checkDueStatus(future);
      expect(activeResult['isOverdue'], isFalse);
      expect(activeResult['text'].toString(), contains('Sisa'));

      final emptyResult = DatabaseService.checkDueStatus(null);
      expect(emptyResult['isOverdue'], isFalse);
      expect(emptyResult['text'], '-');
    });
  });

  group('Server settings dialog regression', () {
    testWidgets(
      'saving URL closes dialog cleanly without _dependents.isEmpty crash',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => showServerSettingsDialog(context),
                    child: const Text('Buka Server'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Buka Server'));
        await tester.pumpAndSettle();

        expect(find.text('Konfigurasi Server'), findsOneWidget);

        await tester.enterText(
          find.byType(TextField),
          'visura-production.up.railway.app',
        );
        await tester.tap(find.text('Simpan'));
        await tester.pump();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        });
        await tester.pumpAndSettle();

        expect(find.text('Konfigurasi Server'), findsNothing);
        expect(
          ApiService.baseUrl,
          'https://visura-production.up.railway.app',
        );
        expect(
          find.text('Server diatur ke https://visura-production.up.railway.app'),
          findsOneWidget,
        );

        await tester.runAsync(() => ApiService.resetBaseUrl());
      },
    );
  });
}
