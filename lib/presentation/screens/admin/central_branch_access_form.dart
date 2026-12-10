import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/failures.dart';
import '../../../core/utils/email_validation.dart';
import '../../../domain/entities/user_role.dart';
import '../../providers/central_consultation_provider.dart';
import '../../providers/central_provisioning_provider.dart';

class CentralBranchAccessForm extends ConsumerStatefulWidget {
  const CentralBranchAccessForm({super.key});

  @override
  ConsumerState<CentralBranchAccessForm> createState() =>
      _CentralBranchAccessFormState();
}

class _CentralBranchAccessFormState
    extends ConsumerState<CentralBranchAccessForm> {
  final _lookupForm = GlobalKey<FormState>();
  final _accessForm = GlobalKey<FormState>();
  final _email = TextEditingController();
  CentralAccountAccess? _account;
  String? _company;
  String? _branch;
  UserRole _role = UserRole.employee;
  bool _busy = false;
  String? _message;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _lookup() async {
    if (_busy || !(_lookupForm.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _account = null;
      _company = null;
      _branch = null;
      _role = UserRole.employee;
      _message = null;
    });
    try {
      final account = await ref
          .read(centralProvisioningProvider)
          .findBranchAccess(_email.text);
      if (!mounted) return;
      setState(() {
        _account = account;
        if (account == null) {
          _message = 'Nenhuma conta encontrada para esse e-mail.';
        }
      });
    } catch (error) {
      if (mounted) setState(() => _message = _reason(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(String? company, String? branch) async {
    final account = _account;
    if (_busy ||
        account == null ||
        !account.active ||
        !(_accessForm.currentState?.validate() ?? false) ||
        company == null ||
        branch == null) {
      return;
    }
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final service = ref.read(centralProvisioningProvider);
      await service.saveBranchAccess(
        userId: account.id,
        companyId: company,
        branchId: branch,
        role: _role,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Acesso à filial salvo.')));
      final refreshed = await service.findBranchAccess(account.email);
      if (mounted) setState(() => _account = refreshed);
    } catch (error) {
      if (mounted) setState(() => _message = _reason(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(CentralBranchAccess access) async {
    final account = _account!;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final service = ref.read(centralProvisioningProvider);
      await service.setOperatorAccess(
        email: account.email,
        branchId: access.branchId,
        enabled: false,
      );
      final updated = await service.findBranchAccess(account.email);
      if (mounted) setState(() => _account = updated);
    } catch (error) {
      if (mounted) setState(() => _message = _reason(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _reason(Object error) => error is Failure
      ? error.message
      : 'Não foi possível concluir a operação.';

  void _selectBranch(String? branch) {
    final memberships = _account!.memberships;
    final previous = memberships
        .where((row) => row.branchId == branch)
        .firstOrNull;
    setState(() {
      _branch = branch;
      _role = previous?.role ?? UserRole.employee;
    });
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 620),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Form(
              key: _lookupForm,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _email,
                    enabled: !_busy,
                    keyboardType: TextInputType.emailAddress,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'E-mail da conta existente',
                    ),
                    validator: (value) => isValidEmail(value?.trim() ?? '')
                        ? null
                        : 'Informe um e-mail válido',
                    onFieldSubmitted: (_) => _lookup(),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _busy ? null : _lookup,
                    child: const Text('Buscar usuário'),
                  ),
                ],
              ),
            ),
            if (_message case final message?) ...[
              const SizedBox(height: 12),
              Text(message),
            ],
            if (account != null) ...[
              const SizedBox(height: 24),
              Text(account.name, style: Theme.of(context).textTheme.titleLarge),
              Text(account.email),
              const SizedBox(height: 16),
              Text(
                'Acessos atuais',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (account.memberships.isEmpty)
                const ListTile(title: Text('Nenhuma filial vinculada.')),
              for (final access in account.memberships)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(access.branchName),
                  subtitle: Text(
                    '${access.companyName} · ${access.role.label}',
                  ),
                  trailing: TextButton(
                    onPressed: _busy ? null : () => _revoke(access),
                    child: const Text('Revogar acesso'),
                  ),
                ),
              if (!account.active)
                const Text('Ative a conta antes de alterar seus acessos.')
              else ...[
                const SizedBox(height: 16),
                Text(
                  'Dar acesso ou alterar papel',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                _buildAccessForm(),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAccessForm() => ref
      .watch(centralDirectoryProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => TextButton(
          onPressed: () => ref.invalidate(centralDirectoryProvider),
          child: const Text('Tentar carregar empresas e filiais novamente'),
        ),
        data: (directory) {
          final company =
              directory.companies.any((row) => row['id'] == _company)
              ? _company
              : null;
          final branches = directory.branches
              .where((row) => row['company_id'] == company)
              .toList();
          final branch = branches.any((row) => row['id'] == _branch)
              ? _branch
              : null;
          return Form(
            key: _accessForm,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String>(
                  key: ValueKey('access-company-$company'),
                  initialValue: company,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Empresa'),
                  items: _units(directory.companies),
                  validator: (value) =>
                      value == null ? 'Selecione a empresa' : null,
                  onChanged: _busy
                      ? null
                      : (value) => setState(() {
                          _company = value;
                          _branch = null;
                          _role = UserRole.employee;
                        }),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey('access-branch-$company-$branch'),
                  initialValue: branch,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Filial'),
                  items: _units(branches),
                  validator: (value) =>
                      value == null ? 'Selecione a filial' : null,
                  onChanged: _busy || company == null ? null : _selectBranch,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<UserRole>(
                  key: ValueKey('access-role-$branch-$_role'),
                  initialValue: _role,
                  decoration: const InputDecoration(
                    labelText: 'Papel na filial',
                  ),
                  items: [
                    for (final role in UserRole.values)
                      DropdownMenuItem(value: role, child: Text(role.label)),
                  ],
                  onChanged: _busy || branch == null
                      ? null
                      : (value) {
                          if (value != null) setState(() => _role = value);
                        },
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy ? null : () => _save(company, branch),
                  child: Text(_busy ? 'Salvando…' : 'Salvar acesso'),
                ),
              ],
            ),
          );
        },
      );
}

List<DropdownMenuItem<String>> _units(List<Map<String, dynamic>> rows) => [
  for (final row in rows)
    DropdownMenuItem(
      value: row['id'] as String,
      child: Text(
        '${row['name']} (${(row['code'] as String).toUpperCase()})',
        overflow: TextOverflow.ellipsis,
      ),
    ),
];
