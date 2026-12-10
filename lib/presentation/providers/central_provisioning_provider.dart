import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/errors/failures.dart';
import '../../domain/entities/user_role.dart';
import 'app_providers.dart';

final centralProvisioningProvider = Provider<CentralProvisioning>((ref) {
  return CentralProvisioning(ref.watch(supabaseClientProvider));
});

typedef CentralBranchAccess = ({
  String companyId,
  String companyName,
  String branchId,
  String branchName,
  UserRole role,
});

typedef CentralAccountAccess = ({
  String id,
  String name,
  String email,
  bool active,
  List<CentralBranchAccess> memberships,
});

class CentralProvisioning {
  CentralProvisioning(this._supabase);

  final SupabaseClient? _supabase;

  SupabaseClient get _client {
    final client = _supabase;
    if (client?.auth.currentSession == null) {
      throw const AuthFailure('Entre novamente para cadastrar.');
    }
    return client!;
  }

  Future<void> createCompany({
    required String companyName,
    required String companyCode,
    required String branchName,
    required String branchCode,
  }) async {
    try {
      await _client.rpc(
        'central_create_company',
        params: {
          'company_name': companyName.trim(),
          'company_code': companyCode.trim().toLowerCase(),
          'branch_name': branchName.trim(),
          'branch_code': branchCode.trim().toLowerCase(),
        },
      );
    } on PostgrestException catch (error) {
      throw switch (error.code) {
        '23505' => const ValidationFailure(
          'Já existe uma empresa com esse código.',
        ),
        '23514' => const ValidationFailure(
          'Confira os nomes e códigos informados.',
        ),
        '42501' => const PermissionFailure(
          'Cadastro exclusivo da administração central.',
        ),
        _ => const ServerFailure(
          'Não foi possível cadastrar a empresa e a filial.',
        ),
      };
    }
  }

  Future<void> createBranch({
    required String companyId,
    required String branchName,
    required String branchCode,
  }) async {
    try {
      await _client.rpc(
        'central_create_branch',
        params: {
          'target_company': companyId,
          'branch_name': branchName.trim(),
          'branch_code': branchCode.trim().toLowerCase(),
        },
      );
    } on PostgrestException catch (error) {
      throw switch (error.code) {
        '23505' => const ValidationFailure(
          'Essa empresa já tem uma filial com esse código.',
        ),
        '23503' => const ValidationFailure('Selecione uma empresa existente.'),
        '23514' => const ValidationFailure(
          'Confira o nome e o código da filial.',
        ),
        '42501' => const PermissionFailure(
          'Cadastro exclusivo da administração central.',
        ),
        _ => const ServerFailure('Não foi possível cadastrar a filial.'),
      };
    }
  }

  Future<CentralAccountAccess?> findBranchAccess(String email) async {
    try {
      final data = await _client.rpc<Map<String, dynamic>?>(
        'central_find_branch_access',
        params: {'account_email': email.trim().toLowerCase()},
      );
      if (data == null) return null;
      return (
        id: data['id'] as String,
        name: data['name'] as String,
        email: data['email'] as String,
        active: data['active'] == true,
        memberships: [
          for (final membership in data['memberships'] as List)
            (
              companyId: membership['company_id'] as String,
              companyName: membership['company_name'] as String,
              branchId: membership['branch_id'] as String,
              branchName: membership['branch_name'] as String,
              role: UserRole.fromCode(membership['role'] as String?),
            ),
        ],
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const PermissionFailure(
          'Acesso exclusivo da administração central.',
        );
      }
      throw const ServerFailure(
        'Não foi possível consultar os vínculos da conta.',
      );
    }
  }

  Future<void> saveBranchAccess({
    required String userId,
    required String companyId,
    required String branchId,
    required UserRole role,
  }) async {
    try {
      await _client.rpc(
        'central_set_branch_access',
        params: {
          'target_user': userId,
          'target_company': companyId,
          'target_branch': branchId,
          'target_role': role.code,
        },
      );
    } on PostgrestException catch (error) {
      throw switch (error.code) {
        '42501' => const PermissionFailure(
          'Acesso exclusivo da administração central.',
        ),
        '22023' => const ValidationFailure(
          'Confira se a conta está ativa e se a filial pertence à empresa.',
        ),
        '23514' => const ValidationFailure(
          'A filial precisa manter pelo menos um administrador ativo.',
        ),
        _ => const ServerFailure('Não foi possível salvar o acesso à filial.'),
      };
    }
  }

  Future<bool> setOperatorAccess({
    required String email,
    required String branchId,
    required bool enabled,
  }) async {
    try {
      return await _client.rpc<bool>(
        'manage_branch_operator',
        params: {
          'account_email': email.trim().toLowerCase(),
          'target_branch': branchId,
          'enable_access': enabled,
        },
      );
    } on PostgrestException catch (error) {
      if (error.code == '42501') {
        throw const PermissionFailure(
          'Você só pode gerenciar operadores autorizados.',
        );
      }
      if (error.code == '23514') {
        throw const ValidationFailure(
          'A filial precisa manter um administrador ativo.',
        );
      }
      throw const ServerFailure('Não foi possível alterar o acesso.');
    }
  }

  Future<void> createUser({
    required String requestId,
    required String companyId,
    required String branchId,
    required String name,
    required String email,
    required String password,
    required UserRole role,
  }) async {
    try {
      await _client.functions.invoke(
        'central-create-user',
        body: {
          'request_id': requestId,
          'company': companyId,
          'branch': branchId,
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'password': password,
          'role': role.code,
        },
      );
    } on FunctionException catch (error) {
      final details = error.details;
      final code = details is Map ? details['error'] : null;
      throw switch (code) {
        'email_exists' => const ValidationFailure(
          'Já existe uma conta com esse e-mail.',
        ),
        'invalid_branch' => const ValidationFailure(
          'Selecione uma filial da empresa escolhida.',
        ),
        'invalid_fields' || 'auth_rejected' => const ValidationFailure(
          'Confira o nome, o e-mail, a senha e o papel do usuário.',
        ),
        'forbidden' => const PermissionFailure(
          'Você não pode cadastrar este papel nesta filial.',
        ),
        'unauthorized' => const AuthFailure('Entre novamente para cadastrar.'),
        _ => const ServerFailure(
          'Não foi possível concluir o cadastro. Tente novamente.',
        ),
      };
    }
  }
}
