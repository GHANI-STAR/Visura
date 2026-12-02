import 'dart:io';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:tflite_flutter/tflite_flutter.dart';

typedef Point2D = List<double>;
typedef LandmarkList = List<Point2D>;

class _VisuraTfliteEngine {
  static Interpreter? _interpreter;
  static FaceDetector? _faceDetector;

  static const LandmarkList _template5 = [
    [38.2946, 51.6963],
    [73.5318, 51.5014],
    [56.0252, 71.7366],
    [41.5493, 92.3655],
    [70.7299, 92.2041],
  ];

  static Future<Interpreter> _getInterpreter() async {
    if (_interpreter != null) return _interpreter!;
    _interpreter = await Interpreter.fromAsset('assets/models/visura_face.tflite');
    return _interpreter!;
  }

  static FaceDetector _getFaceDetector() {
    _faceDetector ??= FaceDetector(
      options: FaceDetectorOptions(
        enableLandmarks: true,
        performanceMode: FaceDetectorMode.accurate,
      ),
    );
    return _faceDetector!;
  }

  /// Perkecil sisi terpanjang <= 640 px (sesuai Langkah 2 README)
  static img.Image _perkecil(img.Image foto, {int sisiMaks = 640}) {
    final sisi = max(foto.width, foto.height);
    if (sisi <= sisiMaks) return foto;
    final s = sisiMaks / sisi;
    return img.copyResize(
      foto,
      width: (foto.width * s).round(),
      height: (foto.height * s).round(),
      interpolation: img.Interpolation.average,
    );
  }

  /// Least-squares similarity transform dari 5 titik ke template5
  static List<double> _similarityTransform(LandmarkList src) {
    double msx = 0, msy = 0, mdx = 0, mdy = 0;
    for (int i = 0; i < 5; i++) {
      msx += src[i][0];
      msy += src[i][1];
      mdx += _template5[i][0];
      mdy += _template5[i][1];
    }
    msx /= 5;
    msy /= 5;
    mdx /= 5;
    mdy /= 5;

    double num1 = 0, num2 = 0, den = 0;
    for (int i = 0; i < 5; i++) {
      final sx = src[i][0] - msx;
      final sy = src[i][1] - msy;
      final dx = _template5[i][0] - mdx;
      final dy = _template5[i][1] - mdy;
      num1 += sx * dx + sy * dy;
      num2 += sx * dy - sy * dx;
      den += sx * sx + sy * sy;
    }
    final a = num1 / den;
    final b = num2 / den;
    final tx = mdx - (a * msx - b * msy);
    final ty = mdy - (b * msx + a * msy);
    return [a, -b, tx, b, a, ty];
  }

  /// Potong wajah 112x112 (bilinear, tepi replicate)
  static img.Image _warpFace(img.Image src, List<double> m) {
    final out = img.Image(width: 112, height: 112);
    final a = m[0], b = m[3], tx = m[2], ty = m[5];
    final det = a * a + b * b;

    int cx(int v) => v.clamp(0, src.width - 1);
    int cy(int v) => v.clamp(0, src.height - 1);

    for (int y = 0; y < 112; y++) {
      for (int x = 0; x < 112; x++) {
        final u = x - tx;
        final v = y - ty;
        final sx = (a * u + b * v) / det;
        final sy = (-b * u + a * v) / det;
        final x0 = sx.floor();
        final y0 = sy.floor();
        final fx = sx - x0;
        final fy = sy - y0;

        final p00 = src.getPixel(cx(x0), cy(y0));
        final p10 = src.getPixel(cx(x0 + 1), cy(y0));
        final p01 = src.getPixel(cx(x0), cy(y0 + 1));
        final p11 = src.getPixel(cx(x0 + 1), cy(y0 + 1));

        int mix(num c00, num c10, num c01, num c11) =>
            ((c00 * (1 - fx) + c10 * fx) * (1 - fy) +
                    (c01 * (1 - fx) + c11 * fx) * fy)
                .round();

        out.setPixelRgb(
          x,
          y,
          mix(p00.r, p10.r, p01.r, p11.r),
          mix(p00.g, p10.g, p01.g, p11.g),
          mix(p00.b, p10.b, p01.b, p11.b),
        );
      }
    }
    return out;
  }

  static List<double> _l2normalize(List<double> v) {
    final n = sqrt(v.fold<double>(0.0, (s, x) => s + x * x));
    return v.map((x) => x / (n + 1e-10)).toList();
  }

  static List<double> runEmbedOnAligned112(
    Interpreter interpreter,
    img.Image alignedFace,
  ) {
    final input = List.generate(
      1,
      (_) => List.generate(
        112,
        (y) => List.generate(112, (x) {
          final p = alignedFace.getPixel(x, y);
          return <double>[
            (p.r - 128.0) / 128.0,
            (p.g - 128.0) / 128.0,
            (p.b - 128.0) / 128.0,
          ];
        }),
      ),
    );
    final output = List.generate(1, (_) => List<double>.filled(192, 0.0));
    interpreter.run(input, output);
    return _l2normalize(output[0]);
  }
}

Future<List<double>> extractPlatformEmbedding(Uint8List imageBytes) async {
  File? tempFile;
  try {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) return [];

    // 1. Putar gambar tegak sesuai orientasi kamera
    final upright = img.bakeOrientation(decoded);

    // 2. Perkecil bila sisi terpanjang > 640 px
    img.Image workingImg = _VisuraTfliteEngine._perkecil(upright, sisiMaks: 640);

    // 3. Deteksi wajah & 5 titik landmark
    final tempDir = Directory.systemTemp;
    tempFile = File(
      '${tempDir.path}/visura_scan_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await tempFile.writeAsBytes(img.encodeJpg(workingImg, quality: 95));

    final inputImage = InputImage.fromFilePath(tempFile.path);
    final faces = await _VisuraTfliteEngine._getFaceDetector().processImage(
          inputImage,
        );

    if (faces.isEmpty) {
      debugPrint('⚠️ Wajah tidak terdeteksi.');
      return [];
    }

    // Ambil wajah terbesar jika > 1 wajah
    faces.sort((a, b) {
      final areaA = a.boundingBox.width * a.boundingBox.height;
      final areaB = b.boundingBox.width * b.boundingBox.height;
      return areaB.compareTo(areaA);
    });
    final face = faces.first;

    // Tolak jika kepala menoleh atau miring terlalu ekstrem (> 25 derajat)
    final yaw = face.headEulerAngleY?.abs() ?? 0.0;
    final roll = face.headEulerAngleZ?.abs() ?? 0.0;
    if (yaw > 25.0 || roll > 25.0) {
      debugPrint('⚠️ Wajah terlalu miring/menoleh (yaw: $yaw, roll: $roll).');
      return [];
    }

    final rightEye = face.landmarks[FaceLandmarkType.rightEye]?.position;
    final leftEye = face.landmarks[FaceLandmarkType.leftEye]?.position;
    final nose = face.landmarks[FaceLandmarkType.noseBase]?.position;
    final rightMouth = face.landmarks[FaceLandmarkType.rightMouth]?.position;
    final leftMouth = face.landmarks[FaceLandmarkType.leftMouth]?.position;

    if (rightEye == null ||
        leftEye == null ||
        nose == null ||
        rightMouth == null ||
        leftMouth == null) {
      debugPrint('⚠️ 5 titik wajah tidak lengkap.');
      return [];
    }

    // Koreksi posisi hidung ML Kit (pangkal bawah -> ujung hidung seperti YuNet)
    final eyeMidX = (rightEye.x + leftEye.x) / 2.0;
    final eyeMidY = (rightEye.y + leftEye.y) / 2.0;
    final noseTipX = nose.x * 0.75 + eyeMidX * 0.25;
    final noseTipY = nose.y * 0.75 + eyeMidY * 0.25;

    LandmarkList landmarks5 = <Point2D>[
      [rightEye.x.toDouble(), rightEye.y.toDouble()],
      [leftEye.x.toDouble(), leftEye.y.toDouble()],
      [noseTipX, noseTipY],
      [rightMouth.x.toDouble(), rightMouth.y.toDouble()],
      [leftMouth.x.toDouble(), leftMouth.y.toDouble()],
    ];

    // Guard Anti-Mirror: pada gambar non-mirror, mata kanan orang ada di sisi kiri (x lebih kecil).
    // Jika kamera bawaan HP terlanjur mencerminkan gambar (rightEye.x > leftEye.x), balikkan kembali.
    if (landmarks5[0][0] > landmarks5[1][0]) {
      final w = workingImg.width.toDouble();
      workingImg = img.flipHorizontal(workingImg);
      landmarks5 = landmarks5
          .map((pt) => <double>[(w - 1.0) - pt[0], pt[1]])
          .toList();
    }

    // 4. Alignment 112x112 + inferensi TFLite 192-D
    final matrix = _VisuraTfliteEngine._similarityTransform(landmarks5);
    final aligned112 = _VisuraTfliteEngine._warpFace(workingImg, matrix);
    final interpreter = await _VisuraTfliteEngine._getInterpreter();

    return _VisuraTfliteEngine.runEmbedOnAligned112(interpreter, aligned112);
  } catch (e) {
    debugPrint('❌ Error TFLite Face Recognition: $e');
    return [];
  } finally {
    if (tempFile != null && await tempFile.exists()) {
      await tempFile.delete().catchError((_) => tempFile!);
    }
  }
}