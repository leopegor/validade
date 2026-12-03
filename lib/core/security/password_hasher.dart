import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

class PasswordHasher {
  static const int iterations = 210000;
  static const String _prefix = 'pbkdf2-sha256-v2';
  static const String _legacyPrefix = 'pbkdf2-sha256';

  String hash(String password, [List<int>? salt]) {
    final saltBytes = salt ?? _randomSalt();
    final derived = _derive(utf8.encode(password), saltBytes, iterations);
    return '$_prefix\$$iterations\$${base64Encode(saltBytes)}\$${base64Encode(derived)}';
  }

  bool needsUpgrade(String? stored) =>
      stored?.startsWith('$_legacyPrefix\$') ?? false;

  bool verify(String password, String? stored) {
    if (stored == null || stored.isEmpty) return false;
    final parts = stored.split(r'$');
    if (parts.length != 4 ||
        (parts[0] != _prefix && parts[0] != _legacyPrefix)) {
      return false;
    }
    final storedIterations = int.tryParse(parts[1]);
    if (storedIterations == null ||
        storedIterations < 100000 ||
        storedIterations > 5000000) {
      return false;
    }

    List<int> salt;
    List<int> expected;
    try {
      salt = base64.decode(parts[2]);
      expected = base64.decode(parts[3]);
    } catch (_) {
      return false;
    }
    if (salt.isEmpty || salt.length > 128 || expected.length != 32) {
      return false;
    }

    final actual = parts[0] == _legacyPrefix
        ? _deriveLegacy(utf8.encode(password), salt, storedIterations)
        : _derive(utf8.encode(password), salt, storedIterations);

    var diff = 0;
    for (var i = 0; i < expected.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }

  Uint8List _derive(List<int> password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, password);
    final block = Uint8List.fromList([...salt, 0, 0, 0, 1]);
    var u = hmac.convert(block).bytes;
    final result = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= u[j];
      }
    }
    return result;
  }

  Uint8List _deriveLegacy(List<int> password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, password);
    final first = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = Uint8List.fromList(first);
    // A versão anterior repetia U2 e o XOR cancela cada par.
    if (iterations.isEven) {
      final second = hmac.convert(first).bytes;
      for (var i = 0; i < result.length; i++) {
        result[i] ^= second[i];
      }
    }
    return result;
  }

  List<int> _randomSalt() =>
      List<int>.generate(16, (_) => Random.secure().nextInt(256));
}
