import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide User;

import '../../core/errors/failures.dart';
import '../../core/security/branch_login.dart';
import '../../domain/entities/user.dart';
import 'app_providers.dart';
import 'auth_provider.dart';

enum CentralDataset {
  products(
    'Produtos',
    'products',
    'id,company_id,branch_id,name,gtin,is_active',
    'name',
  ),
  expirations(
    'Validades',
    'expiration_records',
    'id,company_id,branch_id,batch_number,expiration_date,quantity,status,'
        'product:products!expiration_records_product_id_fkey(name)',
    'expiration_date',
  ),
  sectors(
    'Setores',
    'sectors',
    'id,company_id,branch_id,name,is_active',
    'name',
  ),
  users('Usuários', '', '', 'full_name');

  const CentralDataset(this.label, this.table, this.columns, this.orderBy);

  final String label;
  final String table;
  final String columns;
  final String orderBy;
}

typedef CentralQuery = ({
  String? companyId,
  String? branchId,
  CentralDataset dataset,
  int page,
  String search,
});
typedef CentralDirectory = ({
  List<Map<String, dynamic>> companies,
  List<Map<String, dynamic>> branches,
});
typedef CentralPage = ({List<Map<String, dynamic>> rows, bool hasNext});

const centralPageSize = 50;

Future<bool> _checkAccess(SupabaseClient? client, User? user) async {
  if (client == null ||
      user == null ||
      !user.isActive ||
      client.auth.currentUser?.id != user.id) {
    return false;
  }
  return await client.rpc<bool>('is_central_administrator') &&
      client.auth.currentUser?.id == user.id;
}

final centralConsultationAccessProvider = FutureProvider.autoDispose<bool>((
  ref,
) {
  if (!branchLoginEnabled) return false;
  return _checkAccess(
    ref.watch(supabaseClientProvider),
    ref.watch(authStateProvider).asData?.value,
  );
});

final centralDirectoryProvider = FutureProvider.autoDispose<CentralDirectory>((
  ref,
) async {
  final client = ref.watch(supabaseClientProvider);
  final user = ref.watch(authStateProvider).asData?.value;
  if (!await _checkAccess(client, user)) {
    throw const PermissionFailure(
      'Consulta exclusiva da administração central.',
    );
  }
  final results = await Future.wait([
    _loadDirectory(client!, 'companies', 'id,name,code'),
    _loadDirectory(client, 'branches', 'id,company_id,name,code'),
  ]);
  if (client.auth.currentUser?.id != user!.id) {
    throw const PermissionFailure('A sessão foi encerrada.');
  }
  return (companies: results[0], branches: results[1]);
});

Future<List<Map<String, dynamic>>> _loadDirectory(
  SupabaseClient client,
  String table,
  String columns,
) async {
  const limit = 200;
  final result = <Map<String, dynamic>>[];
  for (var offset = 0; ; offset += limit) {
    final rows = await client
        .from(table)
        .select(columns)
        .order('name')
        .order('id')
        .range(offset, offset + limit - 1);
    result.addAll(rows);
    if (rows.length < limit) return result;
  }
}

final centralPageProvider = FutureProvider.autoDispose
    .family<CentralPage, CentralQuery>((ref, filter) async {
      final client = ref.watch(supabaseClientProvider);
      final user = ref.watch(authStateProvider).asData?.value;
      if (!await _checkAccess(client, user)) {
        throw const PermissionFailure(
          'Consulta exclusiva da administração central.',
        );
      }
      final offset = filter.page * centralPageSize;
      final List<Map<String, dynamic>> rows;
      if (filter.dataset == CentralDataset.users) {
        rows = await client!
            .rpc<List<Map<String, dynamic>>>(
              'central_search_staff',
              params: {
                'target_company': filter.companyId,
                'target_branch': filter.branchId,
                'search_text': filter.search,
              },
            )
            .order('full_name')
            .order('id')
            .order('branch_id')
            .range(offset, offset + centralPageSize);
      } else {
        var query = client!
            .from(filter.dataset.table)
            .select(filter.dataset.columns);
        if (filter.companyId case final companyId?) {
          query = query.eq('company_id', companyId);
        }
        if (filter.branchId case final branchId?) {
          query = query.eq('branch_id', branchId);
        }
        rows = await query
            .order(filter.dataset.orderBy)
            .order('id')
            .range(offset, offset + centralPageSize);
      }
      if (client.auth.currentUser?.id != user!.id) {
        throw const PermissionFailure('A sessão foi encerrada.');
      }
      return (
        rows: rows.take(centralPageSize).toList(growable: false),
        hasNext: rows.length > centralPageSize,
      );
    });
