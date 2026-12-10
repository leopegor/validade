import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import 'package:go_router/go_router.dart';

import '../../providers/auth_provider.dart';
import '../../routing/route_names.dart';

import '../../../core/errors/failures.dart';
import '../../../core/security/branch_login.dart';
import '../../../core/utils/email_validation.dart';
import '../../../domain/entities/user_role.dart';
import '../../providers/central_consultation_provider.dart';
import '../../providers/central_provisioning_provider.dart';
import 'central_branch_access_form.dart';

class CentralProvisioningScreen extends ConsumerWidget {
  const CentralProvisioningScreen({super.key, this.showUsers = false});

  final bool showUsers;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(centralConsultationAccessProvider);
    return DefaultTabController(
      length: showUsers ? 2 : 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(showUsers ? 'Usuários e vínculos' : 'Cadastros centrais'),
          bottom: access.asData?.value == true
              ? TabBar(
                  tabs: [
                    if (!showUsers) const Tab(text: 'Empresa e filial'),
                    const Tab(text: 'Usuário'),
                    const Tab(text: 'Vínculos'),
                  ],
                )
              : null,
        ),
        body: access.when(
          skipLoadingOnRefresh: false,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => const Center(
            child: Text('Não foi possível verificar sua permissão.'),
          ),
          data: (allowed) => allowed
              ? TabBarView(
                  children: [
                    if (!showUsers) const CentralCompanyForm(),
                    const _UserForm(),
                    const CentralBranchAccessForm(),
                  ],
                )
              : const Center(
                  child: Text('Acesso exclusivo da administração central.'),
                ),
        ),
      ),
    );
  }
}

class CentralDashboardScreen extends ConsumerWidget {
  const CentralDashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Administração central'),
        actions: [
          IconButton(
            tooltip: 'Sair',
            onPressed: () => ref.read(authStateProvider.notifier).logout(),
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ListTile(
                leading: const Icon(Icons.manage_accounts_outlined),
                title: const Text('Usuários e vínculos'),
                subtitle: const Text(
                  'Cadastre usuários e gerencie o acesso por filial',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () =>
                    context.push('${RouteNames.centralProvisioning}?tab=users'),
              ),
              ListTile(
                leading: const Icon(Icons.apartment_outlined),
                title: const Text('Empresas e filiais'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(RouteNames.centralCompanies),
              ),
              ListTile(
                leading: const Icon(Icons.search),
                title: const Text('Consulta central'),
                subtitle: const Text(
                  'Consulte produtos e validades por filial',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push(RouteNames.centralConsultation),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CentralCompaniesScreen extends ConsumerWidget {
  const CentralCompaniesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = ref.watch(centralConsultationAccessProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Empresas e filiais')),
      body: access.when(
        skipLoadingOnRefresh: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(centralConsultationAccessProvider),
            child: const Text('Tentar verificar a permissão novamente'),
          ),
        ),
        data: (allowed) => allowed
            ? const CentralCompanyForm()
            : const Center(
                child: Text('Acesso exclusivo da administração central.'),
              ),
      ),
    );
  }
}

class CentralCompanyForm extends ConsumerStatefulWidget {
  const CentralCompanyForm({super.key});

  @override
  ConsumerState<CentralCompanyForm> createState() => _CompanyFormState();
}

class _CompanyFormState extends ConsumerState<CentralCompanyForm> {
  final _form = GlobalKey<FormState>();
  final _companyName = TextEditingController();
  final _companyCode = TextEditingController();
  final _branchName = TextEditingController();
  final _branchCode = TextEditingController();
  bool _saving = false;
  bool _newCompany = true;
  String? _companyId;

  @override
  void dispose() {
    _companyName.dispose();
    _companyCode.dispose();
    _branchName.dispose();
    _branchCode.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      final service = ref.read(centralProvisioningProvider);
      if (_newCompany) {
        await service.createCompany(
          companyName: _companyName.text,
          companyCode: _companyCode.text,
          branchName: _branchName.text,
          branchCode: _branchCode.text,
        );
      } else {
        final company = _companyId;
        if (company == null) return;
        await service.createBranch(
          companyId: company,
          branchName: _branchName.text,
          branchCode: _branchCode.text,
        );
      }
      if (!mounted) return;
      ref.invalidate(centralDirectoryProvider);
      _form.currentState?.reset();
      for (final field in [
        _companyName,
        _companyCode,
        _branchName,
        _branchCode,
      ]) {
        field.clear();
      }
      _feedback(
        context,
        _newCompany
            ? 'Empresa e primeira filial cadastradas.'
            : 'Filial cadastrada.',
      );
    } catch (error) {
      if (mounted) _feedback(context, _message(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _FormLayout(
    form: _form,
    children: [
      SegmentedButton<bool>(
        segments: const [
          ButtonSegment(value: true, label: Text('Nova empresa')),
          ButtonSegment(value: false, label: Text('Nova filial')),
        ],
        selected: {_newCompany},
        onSelectionChanged: _saving
            ? null
            : (value) => setState(() {
                _newCompany = value.single;
              }),
      ),
      if (_newCompany) ...[
        _textField(
          _companyName,
          'Nome da empresa',
          _saving,
          validator: _validateName,
        ),
        _textField(
          _companyCode,
          'Código da empresa',
          _saving,
          validator: validateBranchLoginCode,
        ),
        Text('Primeira filial', style: Theme.of(context).textTheme.titleLarge),
      ] else
        _companyPicker(),
      _textField(
        _branchName,
        'Nome da filial',
        _saving,
        validator: _validateName,
      ),
      _textField(
        _branchCode,
        'Código da filial',
        _saving,
        validator: validateBranchLoginCode,
      ),
      FilledButton(
        onPressed: _saving || (!_newCompany && _companyId == null)
            ? null
            : _submit,
        child: Text(
          _saving
              ? 'Cadastrando…'
              : _newCompany
              ? 'Cadastrar empresa e filial'
              : 'Cadastrar filial',
        ),
      ),
    ],
  );
  Widget _companyPicker() => ref
      .watch(centralDirectoryProvider)
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (_, _) => TextButton(
          onPressed: () => ref.invalidate(centralDirectoryProvider),
          child: const Text('Tentar carregar empresas novamente'),
        ),
        data: (directory) {
          if (directory.companies.isEmpty) {
            return const Text(
              'Cadastre uma empresa para adicionar outra filial.',
            );
          }
          final selected =
              directory.companies.any((row) => row['id'] == _companyId)
              ? _companyId
              : null;
          return DropdownButtonFormField<String>(
            key: ValueKey(selected),
            initialValue: selected,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Empresa existente'),
            items: _directoryItems(directory.companies),
            validator: (value) => value == null ? 'Selecione a empresa' : null,
            onChanged: _saving
                ? null
                : (value) => setState(() => _companyId = value),
          );
        },
      );
}

class _UserForm extends ConsumerStatefulWidget {
  const _UserForm();

  @override
  ConsumerState<_UserForm> createState() => _UserFormState();
}

class _UserFormState extends ConsumerState<_UserForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _companyId;
  String? _branchId;
  UserRole _role = UserRole.employee;
  String? _requestId;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit(String? company, String? branch) async {
    if (_saving ||
        !(_form.currentState?.validate() ?? false) ||
        company == null ||
        branch == null) {
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(centralProvisioningProvider)
          .createUser(
            requestId: _requestId ??= const Uuid().v4(),
            companyId: company,
            branchId: branch,
            name: _name.text,
            email: _email.text,
            password: _password.text,
            role: _role,
          );
      if (!mounted) return;
      _name.clear();
      _email.clear();
      _password.clear();
      _requestId = null;
      _feedback(context, 'Usuário cadastrado na filial selecionada.');
    } catch (error) {
      if (mounted) _feedback(context, _message(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => ref
      .watch(centralDirectoryProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => Center(
          child: TextButton(
            onPressed: () => ref.invalidate(centralDirectoryProvider),
            child: const Text('Tentar carregar empresas e filiais novamente'),
          ),
        ),
        data: (directory) {
          final company =
              directory.companies.any((row) => row['id'] == _companyId)
              ? _companyId
              : null;
          final branches = directory.branches
              .where((row) => row['company_id'] == company)
              .toList();
          final selectedBranch = branches.any((row) => row['id'] == _branchId)
              ? _branchId
              : null;
          return _FormLayout(
            form: _form,
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey('company-$company'),
                initialValue: company,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Empresa'),
                items: _directoryItems(directory.companies),
                validator: (value) =>
                    value == null ? 'Selecione a empresa' : null,
                onChanged: _saving
                    ? null
                    : (value) => setState(() {
                        _companyId = value;
                        _branchId = null;
                        _requestId = null;
                      }),
              ),
              DropdownButtonFormField<String>(
                key: ValueKey('branch-$company-$selectedBranch'),
                initialValue: selectedBranch,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Filial'),
                items: _directoryItems(branches),
                validator: (value) =>
                    value == null ? 'Selecione a filial' : null,
                onChanged: _saving || company == null
                    ? null
                    : (value) => setState(() {
                        _branchId = value;
                        _requestId = null;
                      }),
              ),
              DropdownButtonFormField<UserRole>(
                initialValue: _role,
                decoration: const InputDecoration(labelText: 'Papel na filial'),
                items: [
                  for (final role in UserRole.values)
                    DropdownMenuItem(value: role, child: Text(role.label)),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() {
                            _role = value;
                            _requestId = null;
                          });
                        }
                      },
              ),
              _textField(
                _name,
                'Nome completo',
                _saving,
                validator: _validateName,
                onChanged: _changed,
              ),
              _textField(
                _email,
                'E-mail',
                _saving,
                type: TextInputType.emailAddress,
                validator: (value) => isValidEmail(value ?? '')
                    ? null
                    : 'Informe um e-mail válido',
                onChanged: _changed,
              ),
              _textField(
                _password,
                'Senha inicial',
                _saving,
                obscure: true,
                onChanged: _changed,
                validator: (value) {
                  final password = value ?? '';
                  return password.length >= 8 &&
                          utf8.encode(password).length <= 72
                      ? null
                      : 'Use pelo menos 8 caracteres e no máximo 72 bytes';
                },
              ),
              FilledButton(
                onPressed: _saving
                    ? null
                    : () => _submit(company, selectedBranch),
                child: Text(_saving ? 'Cadastrando…' : 'Cadastrar usuário'),
              ),
            ],
          );
        },
      );

  void _changed(String _) => _requestId = null;
}

List<DropdownMenuItem<String>> _directoryItems(
  List<Map<String, dynamic>> rows,
) => [
  for (final row in rows)
    DropdownMenuItem(
      value: row['id'] as String,
      child: Text(
        '${row['name']} (${(row['code'] as String).toUpperCase()})',
        overflow: TextOverflow.ellipsis,
      ),
    ),
];

class _FormLayout extends StatelessWidget {
  const _FormLayout({required this.form, required this.children});
  final GlobalKey<FormState> form;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 560),
      child: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            for (final child in children)
              Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
          ],
        ),
      ),
    ),
  );
}

String? _validateName(String? value) {
  final name = value?.trim() ?? '';
  if (name.isEmpty || name.length > 120) {
    return 'Informe um nome de até 120 caracteres';
  }
  return null;
}

Widget _textField(
  TextEditingController controller,
  String label,
  bool saving, {
  required FormFieldValidator<String> validator,
  ValueChanged<String>? onChanged,
  TextInputType? type,
  bool obscure = false,
}) => TextFormField(
  controller: controller,
  enabled: !saving,
  decoration: InputDecoration(labelText: label),
  keyboardType: type,
  obscureText: obscure,
  autocorrect: !obscure && type != TextInputType.emailAddress,
  enableSuggestions: !obscure && type != TextInputType.emailAddress,
  validator: validator,
  onChanged: onChanged,
);

String _message(Object error) =>
    error is Failure ? error.message : 'Não foi possível concluir o cadastro.';
void _feedback(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
