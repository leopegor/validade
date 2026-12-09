import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as image;

const _maxPhotoBytes = 120 * 1024;

/// Redimensiona e codifica a foto para sincronização junto do lote.
Uint8List compressBatchPhoto(Uint8List source) {
  final decoded = image.decodeImage(source);
  if (decoded == null) {
    throw const FormatException('Formato de imagem inválido.');
  }

  final oriented = image.bakeOrientation(decoded);
  final longestSide = math.max(oriented.width, oriented.height);
  var side = math.min(1024, longestSide);

  while (true) {
    final resized = side == longestSide
        ? oriented
        : image.copyResize(
            oriented,
            width: oriented.width >= oriented.height ? side : null,
            height: oriented.height > oriented.width ? side : null,
            interpolation: image.Interpolation.average,
          );
    resized.exif.clear();

    final webp = image.encodeWebP(
      resized,
      lossless: false,
      quality: 65,
      method: 1,
      singleFrame: true,
    );
    if (webp.length <= _maxPhotoBytes) return webp;
    if (side <= 320) {
      throw const FormatException(
        'A foto ultrapassa o limite de armazenamento.',
      );
    }
    side = math.max(320, (side * 0.75).round());
  }
}
