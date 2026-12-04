import 'dart:math';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'face_embedder_web.dart'
    if (dart.library.io) 'face_embedder_mobile.dart';

typedef JsonMap = Map<String, dynamic>;
typedef EmbeddingVector = List<double>;

class FaceRecognitionService {
  // Diperketat ke 0.68 agar orang asing tidak mudah lolos saat memakai detektor ML Kit
  static const double similarityThreshold = 0.68;

  static Future<EmbeddingVector> extractEmbedding(Uint8List imageBytes) async {
    try {
      return await extractPlatformEmbedding(imageBytes);
    } catch (e) {
      debugPrint('Error extractEmbedding: $e');
      return [];
    }
  }

  static EmbeddingVector l2Normalize(EmbeddingVector v) {
    if (v.isEmpty) return [];
    final norm = sqrt(v.fold<double>(0.0, (s, x) => s + x * x));
    return v.map((x) => x / (norm + 1e-10)).toList();
  }

  static EmbeddingVector makeTemplate(List<EmbeddingVector> embeddings) {
    if (embeddings.isEmpty) return [];
    final dim = embeddings.first.length;
    final avg = List<double>.filled(dim, 0.0);

    int validCount = 0;
    for (final emb in embeddings) {
      if (emb.length == dim) {
        validCount++;
        for (int i = 0; i < dim; i++) {
          avg[i] += emb[i];
        }
      }
    }
    if (validCount == 0) return [];
    for (int i = 0; i < dim; i++) {
      avg[i] /= validCount;
    }
    return l2Normalize(avg);
  }

  static double calculateCosineSimilarity(
    EmbeddingVector vectorA,
    EmbeddingVector vectorB,
  ) {
    if (vectorA.length != vectorB.length || vectorA.isEmpty) return -1.0;

    double dotProduct = 0.0;
    for (int i = 0; i < vectorA.length; i++) {
      dotProduct += vectorA[i] * vectorB[i];
    }
    return dotProduct;
  }

  static JsonMap? matchFace(
    EmbeddingVector currentEmbedding,
    List<JsonMap> registeredMembers, {
    double threshold = similarityThreshold,
  }) {
    if (currentEmbedding.isEmpty || registeredMembers.isEmpty) return null;

    JsonMap? bestMatch;
    double highestScore = -1.0;

    for (final member in registeredMembers) {
      double memberScore = -1.0;

      final dynamic rawPrimary = member['face_embedding'] ?? member['embedding'];
      if (rawPrimary is List && rawPrimary.length == currentEmbedding.length) {
        final vector = rawPrimary.map((e) => (e as num).toDouble()).toList();
        memberScore = calculateCosineSimilarity(currentEmbedding, vector);
      }

      if (memberScore < 0) {
        final dynamic rawMulti = member['embeddings'];
        if (rawMulti is List && rawMulti.isNotEmpty) {
          final multiVectors = <EmbeddingVector>[];
          for (final item in rawMulti) {
            if (item is List && item.length == currentEmbedding.length) {
              multiVectors.add(item.map((e) => (e as num).toDouble()).toList());
            }
          }
          if (multiVectors.isNotEmpty) {
            final template = makeTemplate(multiVectors);
            memberScore = calculateCosineSimilarity(currentEmbedding, template);
          }
        }
      }

      debugPrint(
        '🔍 Kandidat: ${member['nama'] ?? member['npm']} -> Skor: ${memberScore.toStringAsFixed(4)}',
      );

      if (memberScore > highestScore) {
        highestScore = memberScore;
        bestMatch = member;
      }
    }

    debugPrint(
      '📊 Skor tertinggi: ${highestScore.toStringAsFixed(4)} (Batas: $threshold)',
    );

    if (highestScore >= threshold) {
      return bestMatch;
    }
    return null;
  }
}