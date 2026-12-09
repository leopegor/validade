import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image;
import 'package:projeto_validade/core/utils/batch_photo_compression.dart';
import 'package:projeto_validade/data/models/expiration_record_model.dart';

void main() {
  test('converte uma foto em WebP com perdas e reduz as dimensões', () {
    final source = image.Image(width: 1280, height: 800);
    for (final pixel in source) {
      pixel
        ..r = pixel.x % 256
        ..g = pixel.y % 256
        ..b = (pixel.x + pixel.y) % 256;
    }
    final jpeg = image.encodeJpg(source, quality: 95);

    final compressed = compressBatchPhoto(jpeg);

    expect(ascii.decode(compressed.sublist(8, 12)), 'WEBP');
    expect(ascii.decode(compressed.sublist(12, 16)), 'VP8 ');
    expect(compressed.length, lessThanOrEqualTo(120 * 1024));
    expect(compressed.length, lessThan(jpeg.length));
    final decoded = image.decodeWebP(compressed)!;
    expect(decoded.width, 1024);
    expect(decoded.height, 640);
  });

  test('rejeita bytes inválidos', () {
    expect(() => compressBatchPhoto(Uint8List(8)), throwsFormatException);
  });

  test(
    'serializa a foto separadamente da observação e preserva o lote antigo',
    () {
      final now = DateTime.utc(2026, 12, 4);
      final record = ExpirationRecordModel(
        id: 'lote',
        productId: 'produto',
        sectorId: 'setor',
        userId: 'operador',
        quantity: 1,
        expirationDate: now,
        notes: 'Embalagem intacta',
        createdAt: now,
        updatedAt: now,
      );
      final encoded = base64Encode(
        compressBatchPhoto(image.encodeJpg(image.Image(width: 24, height: 24))),
      );
      expect(record.toMap().containsKey('photo_webp_base64'), isFalse);
      expect(
        ExpirationRecordModel.fromMap(record.toMap()).photoWebpBase64,
        isNull,
      );

      final attached = ExpirationRecordModel.fromEntity(
        record.copyWith(photoWebpBase64: encoded),
      );
      final restored = ExpirationRecordModel.fromMap(attached.toMap());
      expect(restored.notes, 'Embalagem intacta');
      expect(restored.photoWebpBase64, encoded);
      expect(restored.copyWith(quantity: 2).photoWebpBase64, encoded);
    },
  );
}
