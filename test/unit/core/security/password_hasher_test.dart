import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/core/security/password_hasher.dart';

void main() {
  final hasher = PasswordHasher();
  final salt = utf8.encode('saltfixo');

  test('gera hash PBKDF2 com formato versionado', () {
    final hash = hasher.hash('senhaSegura123', salt);
    final parts = hash.split(r'$');

    expect(parts, hasLength(4));
    expect(parts[0], 'pbkdf2-sha256-v2');
    expect(parts[1], '210000');
    expect(base64.decode(parts[2]), equals(salt));
    expect(parts[3], 'TXzPvll/jVafdlLcW87rvQApXeCqBqVBrkn9C5S8rLw=');
  });

  test('verifica senha correta e rejeita senha incorreta', () {
    final hash = hasher.hash('senhaSegura123', salt);

    expect(hasher.verify('senhaSegura123', hash), isTrue);
    expect(hasher.verify('senhaErrada', hash), isFalse);
  });

  test('valida hashes antigos para migração', () {
    const legacy =
        r'pbkdf2-sha256$210000$c2FsdGZpeG8=$Sk1GP6gHXAotzT0Jsd1rnc3xkSEUwN2In0myTBvTXZg=';
    expect(hasher.needsUpgrade(legacy), isTrue);
    expect(hasher.verify('senhaSegura123', legacy), isTrue);
    expect(hasher.verify('senhaErrada', legacy), isFalse);
  });

  test('rejeita hashes malformados, legados e com digest fora do tamanho', () {
    final hash = hasher.hash('senhaSegura123', salt);
    final parts = hash.split(r'$');
    final longDigest =
        '${parts[0]}\$${parts[1]}\$${parts[2]}\$${base64.encode(List<int>.filled(40, 1))}';
    final highIterations = '${parts[0]}\$99999999\$${parts[2]}\$${parts[3]}';

    expect(hasher.verify('senhaSegura123', null), isFalse);
    expect(hasher.verify('senhaSegura123', ''), isFalse);
    expect(hasher.verify('senhaSegura123', 'abc123'), isFalse);
    expect(hasher.verify('senhaSegura123', longDigest), isFalse);
    expect(hasher.verify('senhaSegura123', highIterations), isFalse);
  });
}
