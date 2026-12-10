import 'package:flutter_test/flutter_test.dart';
import 'package:projeto_validade/data/datasources/remote/supabase_sync_datasource.dart';

void main() {
  test('remove campos locais sensíveis do payload de usuário', () {
    final clean = sanitizePayloadForPostgres('users', {
      'id': 'usr-1',
      'email': 'a@b.com',
      'password_hash': 'pbkdf2-sha256\$210000\$salt\$hash',
      'session_token_hash': 'hash',
      'session_expires_at': '2026-11-19T00:00:00Z',
      'password_changed_locally': true,
      'synced_at': '2026-11-19T00:00:00Z',
      'is_active': 1,
    });

    expect(clean.containsKey('password_hash'), isFalse);
    expect(clean.containsKey('session_token_hash'), isFalse);
    expect(clean.containsKey('session_expires_at'), isFalse);
    expect(clean.containsKey('password_changed_locally'), isFalse);
    expect(clean.containsKey('synced_at'), isFalse);
    expect(clean['is_active'], isTrue);
  });

  test('normaliza booleanos e preserva dados de domínio', () {
    final clean = sanitizePayloadForPostgres('expiration_records', {
      'id': 'rec-1',
      'quantity': 3.5,
      'is_approximate_qty': 1,
      'status': 'active',
    });

    expect(clean['is_approximate_qty'], isTrue);
    expect(clean['quantity'], equals(3.5));
    expect(clean['status'], equals('active'));
  });

  test('inclui a empresa autenticada em produtos e lotes legados', () {
    for (final table in ['products', 'expiration_records']) {
      final raw = {'id': 'item'};
      final clean = sanitizePayloadForPostgres(
        table,
        raw,
        companyId: 'empresa',
      );
      expect(clean['company_id'], 'empresa');
      expect(raw, isNot(contains('company_id')));
    }
  });

  test('recusa item que já pertence a outra empresa', () {
    expect(
      () => sanitizePayloadForPostgres('expiration_records', {
        'company_id': 'outra-empresa',
      }, companyId: 'empresa'),
      throwsStateError,
    );
  });

  test('inclui filial e empresa e rejeita uma filial divergente', () {
    final scoped = sanitizePayloadForPostgres(
      'users',
      {'id': 'user', 'password_hash': 'local-only'},
      companyId: 'company',
      branchId: 'branch',
    );
    expect(scoped, {
      'id': 'user',
      'company_id': 'company',
      'branch_id': 'branch',
    });
    expect(
      () => sanitizePayloadForPostgres(
        'products',
        {'branch_id': 'other-branch'},
        companyId: 'company',
        branchId: 'branch',
      ),
      throwsStateError,
    );
  });
}
