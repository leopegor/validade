import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/errors/failures.dart';
import '../../../core/utils/email_validation.dart';
import '../../../domain/entities/user_role.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/central_provisioning_provider.dart';
import '../../widgets/app_bottom_navigation_bar.dart';

final branchStaffProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
      final user = ref.watch(authStateProvider).asData?.value;
      final client = ref.watch(supabaseClientProvider);
      if (user == null || !user.isAdmin || client == null) {
        throw const AuthFailure('Entre novamente na filial.');
      }
      final rows = await client.rpc<List<dynamic>>('current_branch_staff');
      return rows.cast<Map<String, dynamic>>();
    });

class BranchOperatorScreen extends ConsumerStatefulWidget {
  const BranchOperatorScreen({super.key});

  @override
  ConsumerState<BranchOperatorScreen> createState() =>
      _BranchOperatorScreenState();
}

class _BranchOperatorScreenState extends ConsumerState<BranchOperatorScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _message;
  String? _requestId;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _save({bool? enabled}) async {
    final email = _email.text.trim();
    if (!isValidEmail(email) ||
        (enabled == null &&
            (_name.text.trim().isEmpty || _password.text.length < 8))) {
      setState(
        () => _message =
            'Confira os campos e use uma senha de pelo menos 8 caracteres.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final client = ref.read(supabaseClientProvider);
      final unit = await client?.rpc<Map<String, dynamic>?>(
        'current_login_branch',
      );
      if (unit == null) throw const AuthFailure('Entre novamente na filial.');
      final branch = unit['branch_id'] as String;
      final service = ref.read(centralProvisioningProvider);
      var message = 'Operador cadastrado.';
      if (enabled == null) {
        await service.createUser(
          requestId: _requestId ??= const Uuid().v4(),
          companyId: unit['company_id'] as String,
          branchId: branch,
          name: _name.text,
          email: email,
          password: _password.text,
          role: UserRole.employee,
        );
        if (mounted) _password.clear();
        _requestId = null;
      } else {
        final updated = await service.setOperatorAccess(
          email: email,
          branchId: branch,
          enabled: enabled,
        );
        message = !updated
            ? 'Conta ou vínculo não encontrado.'
            : enabled
            ? 'Acesso concedido.'
            : 'Acesso revogado.';
      }
      if (mounted) {
        ref.invalidate(branchStaffProvider);
        setState(() => _message = message);
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is Failure
              ? error.message
              : 'Não foi possível concluir a operação.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _edit(Map<String, dynamic> member) async {
    var role = UserRole.fromCode(member['role'] as String);
    var password = '';
    final form = GlobalKey<FormState>();
    final change = await showDialog<({UserRole role, String? password})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Editar ${member['full_name']}'),
        content: Form(
          key: form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<UserRole>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'Tipo de usuário'),
                items: [
                  for (final option in UserRole.values)
                    DropdownMenuItem(value: option, child: Text(option.label)),
                ],
                onChanged: (value) {
                  if (value != null) role = value;
                },
              ),
              TextFormField(
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(
                  labelText: 'Nova senha (opcional)',
                  helperText: 'Disponível para contas de uma única filial.',
                ),
                onChanged: (value) => password = value,
                validator: (value) {
                  final candidate = value ?? '';
                  if (candidate.isEmpty) return null;
                  if (candidate.runes.length < 8 ||
                      utf8.encode(candidate).length > 72) {
                    return 'Use pelo menos 8 caracteres e até 72 bytes.';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState?.validate() != true) return;
              Navigator.of(
                dialogContext,
              ).pop((role: role, password: password.isEmpty ? null : password));
            },
            child: const Text('Salvar alterações'),
          ),
        ],
      ),
    );
    if (!mounted || change == null || _busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final client = ref.read(supabaseClientProvider);
      if (client == null) throw const AuthFailure('Entre novamente na filial.');
      await client.rpc<void>(
        'edit_current_branch_staff',
        params: {
          'target_user': member['id'],
          'target_role': change.role.code,
          'new_password': change.password,
        },
      );
      if (mounted) {
        ref.invalidate(branchStaffProvider);
        setState(() => _message = 'Usuário atualizado.');
      }
    } on PostgrestException catch (error) {
      if (mounted) {
        setState(
          () => _message = switch (error.code) {
            '42501' => 'Você não tem permissão para editar esta conta.',
            '23514' => 'A filial precisa manter um administrador ativo.',
            'P0001' => 'Esta conta tem acesso a outras filiais. Peça a redefinição da senha à administração central.',
            '22023' => 'Use pelo menos 8 caracteres e até 72 bytes na senha.',
            _ => 'Não foi possível atualizar o usuário.',
          },
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = error is Failure
              ? error.message
              : 'Não foi possível atualizar o usuário.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Operadores da filial')),
    bottomNavigationBar: const AppBottomNavigationBar(),
    body: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Funcionários da filial',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            ...ref
                .watch(branchStaffProvider)
                .when(
                  skipLoadingOnRefresh: false,
                  loading: () => [const LinearProgressIndicator()],
                  error: (_, _) => [
                    TextButton(
                      onPressed: () => ref.invalidate(branchStaffProvider),
                      child: const Text('Tentar carregar a lista novamente'),
                    ),
                  ],
                  data: (staff) => [
                    if (staff.isEmpty)
                      const Text('Nenhum funcionário nesta filial.'),
                    for (final member in staff)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(member['full_name'] as String),
                        subtitle: Text(
                          "${member['email']} · ${member['is_active'] == true ? UserRole.fromCode(member['role'] as String).label : 'Sem acesso'}",
                        ),
                        trailing:
                            member['is_active'] == true &&
                                member['id'] !=
                                    ref
                                        .watch(authStateProvider)
                                        .asData
                                        ?.value
                                        ?.id
                            ? IconButton(
                                tooltip: 'Editar usuário',
                                onPressed: _busy ? null : () => _edit(member),
                                icon: const Icon(Icons.edit_outlined),
                              )
                            : null,
                      ),
                  ],
                ),
            const Divider(height: 32),
            TextField(
              controller: _email,
              enabled: !_busy,
              onChanged: (_) => _requestId = null,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'E-mail'),
            ),
            TextField(
              controller: _name,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Nome do novo operador',
              ),
            ),
            TextField(
              controller: _password,
              enabled: !_busy,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Senha inicial'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _busy ? null : () => _save(),
              child: const Text('Cadastrar operador'),
            ),
            OutlinedButton(
              onPressed: _busy ? null : () => _save(enabled: true),
              child: const Text('Dar acesso a uma conta existente'),
            ),
            TextButton(
              onPressed: _busy ? null : () => _save(enabled: false),
              child: const Text('Revogar acesso à filial'),
            ),
            if (_busy) const LinearProgressIndicator(),
            if (_message case final message?) Text(message),
          ],
        ),
      ),
    ),
  );
}
