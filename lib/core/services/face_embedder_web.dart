import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

Future<List<double>> extractPlatformEmbedding(Uint8List imageBytes) async {
  final codec = await ui.instantiateImageCodec(
    imageBytes,
    targetWidth: 16,
    targetHeight: 16,
  );
  final frame = await codec.getNextFrame();
  final byteData = await frame.image.toByteData(
    format: ui.ImageByteFormat.rawRgba,
  );
  if (byteData == null) return [];

  final pixels = byteData.buffer.asUint8List();
  final rawVector = <double>[];
  for (int i = 0; i < pixels.length; i += 4) {
    final gray = 0.299 * pixels[i] + 0.587 * pixels[i + 1] + 0.114 * pixels[i + 2];
    rawVector.add(gray);
  }

  final norm = sqrt(rawVector.fold<double>(0.0, (s, v) => s + v * v));
  if (norm == 0) return rawVector;
  return rawVector.map((v) => v / norm).toList();
}