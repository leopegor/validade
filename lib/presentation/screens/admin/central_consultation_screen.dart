import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_formatter.dart';
import '../../../domain/entities/user_role.dart';
import '../../providers/central_consultation_provider.dart';

class CentralConsultationScreen extends ConsumerStatefulWidget {
  const CentralConsultationScreen({super.key});

  @override
  ConsumerState<CentralConsultationScreen> createState() =>
      _CentralConsultationScreenState();
}

class _CentralConsultationScreenState
    extends ConsumerState<CentralConsultationScreen> {
  String? _companyId;
  String? _branchId;
  CentralDataset _dataset = CentralDataset.products;
  int _page = 0;
  String _search = '';
  final _searchInput = TextEditingController();

  @override
  void dispose() {
    _searchInput.dispose();
    super.dispose();
  }

  void _applySearch() => setState(() {
    _search = _searchInput.text.trim();
    _page = 0;
  });

  @override
  Widget build(BuildContext context) {
    final access = ref.watch(centralConsultationAccessProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Consulta central'),
        actions: [
          IconButton(
            tooltip: 'Atualizar consulta',
            icon: const Icon(Icons.refresh),
            onPressed: _refresh,
          ),
        ],
      ),
      body: access.when(
        skipLoadingOnRefresh: false,
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => const Center(
          child: Text('Não foi possível verificar a permissão central.'),
        ),
        data: (allowed) => allowed
            ? _buildDirectory()
            : const Center(
                child: Text('Acesso exclusivo da administração central.'),
              ),
      ),
    );
  }

  void _refresh() {
    ref.invalidate(centralConsultationAccessProvider);
    ref.invalidate(centralDirectoryProvider);
    ref.invalidate(centralPageProvider);
  }

  Widget _buildDirectory() {
    final directory = ref.watch(centralDirectoryProvider);
    return directory.when(
      skipLoadingOnRefresh: false,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => const Center(
        child: Text('Não foi possível carregar empresas e filiais.'),
      ),
      data: (directory) {
        final companyNames = {
          for (final row in directory.companies)
            row['id'] as String: row['name'] as String,
        };
        final branchNames = {
          for (final row in directory.branches)
            row['id'] as String: row['name'] as String,
        };
        final companyId = companyNames.containsKey(_companyId)
            ? _companyId
            : null;
        final branches = directory.branches.where(
          (row) => companyId == null || row['company_id'] == companyId,
        );
        final branchId = branches.any((row) => row['id'] == _branchId)
            ? _branchId
            : null;
        final filter = (
          companyId: companyId,
          branchId: branchId,
          dataset: _dataset,
          page: _page,
          search: _dataset == CentralDataset.users ? _search : '',
        );
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Somente leitura',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 12),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 660 ? 3 : 1;
                      final width =
                          (constraints.maxWidth - (columns - 1) * 12) / columns;
                      return Wrap(
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          SizedBox(
                            width: width,
                            child: _filterField<String>(
                              label: 'Empresa',
                              value: companyId ?? '',
                              options: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Todas as empresas'),
                                ),
                                for (final row in directory.companies)
                                  DropdownMenuItem(
                                    value: row['id'] as String,
                                    child: Text(
                                      '${row['name']} (${(row['code'] as String).toUpperCase()})',
                                    ),
                                  ),
                              ],
                              onChanged: (value) => setState(() {
                                _companyId = value == '' ? null : value;
                                _branchId = null;
                                _page = 0;
                              }),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _filterField<String>(
                              label: 'Filial',
                              value: branchId ?? '',
                              options: [
                                const DropdownMenuItem(
                                  value: '',
                                  child: Text('Todas as filiais'),
                                ),
                                for (final row in branches)
                                  DropdownMenuItem(
                                    value: row['id'] as String,
                                    child: Text(
                                      companyId == null
                                          ? '${row['name']} · ${companyNames[row['company_id']] ?? ''}'
                                          : '${row['name']} (${(row['code'] as String).toUpperCase()})',
                                    ),
                                  ),
                              ],
                              onChanged: (value) => setState(() {
                                _branchId = value == '' ? null : value;
                                _page = 0;
                              }),
                            ),
                          ),
                          SizedBox(
                            width: width,
                            child: _filterField<CentralDataset>(
                              label: 'Consultar',
                              value: _dataset,
                              options: [
                                for (final dataset in CentralDataset.values)
                                  DropdownMenuItem(
                                    value: dataset,
                                    child: Text(dataset.label),
                                  ),
                              ],
                              onChanged: (value) {
                                if (value == null) return;
                                setState(() {
                                  _dataset = value;
                                  _page = 0;
                                });
                              },
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_dataset == CentralDataset.users) ...[
                    TextField(
                      controller: _searchInput,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _applySearch(),
                      decoration: InputDecoration(
                        labelText: 'Nome ou e-mail',
                        suffixIcon: IconButton(
                          tooltip: 'Buscar usuários',
                          onPressed: _applySearch,
                          icon: const Icon(Icons.search),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Expanded(
                    child: _buildResults(filter, companyNames, branchNames),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _filterField<T>({
    required String label,
    required T value,
    required List<DropdownMenuItem<T>> options,
    required ValueChanged<T?> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(labelText: label),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          items: options,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildResults(
    CentralQuery filter,
    Map<String, String> companies,
    Map<String, String> branches,
  ) {
    final results = ref.watch(centralPageProvider(filter));
    return results.when(
      skipLoadingOnRefresh: false,
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) =>
          const Center(child: Text('Não foi possível carregar a consulta.')),
      data: (page) => Column(
        children: [
          Expanded(
            child: page.rows.isEmpty
                ? const Center(
                    child: Text('Nenhum registro para estes filtros.'),
                  )
                : ListView.separated(
                    itemCount: page.rows.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final row = page.rows[index];
                      final location = [
                        companies[row['company_id']],
                        branches[row['branch_id']],
                      ].nonNulls.join(' · ');
                      final (title, detail) = _describe(filter.dataset, row);
                      return ListTile(
                        title: Text(title),
                        subtitle: Text('$location\n$detail'),
                      );
                    },
                  ),
          ),
          if (_page > 0 || page.hasNext)
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: 'Página anterior',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: _page > 0 ? () => setState(() => _page--) : null,
                ),
                Text('Página ${_page + 1}'),
                IconButton(
                  tooltip: 'Próxima página',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: page.hasNext
                      ? () => setState(() => _page++)
                      : null,
                ),
              ],
            ),
        ],
      ),
    );
  }

  (String, String) _describe(CentralDataset dataset, Map<String, dynamic> row) {
    final state = row['is_active'] == true ? 'Ativo' : 'Inativo';
    switch (dataset) {
      case CentralDataset.users:
        final role = UserRole.fromCode(row['role'] as String?);
        return (
          row['full_name'] as String,
          "${row['email']} · ${role.label} · $state",
        );
      case CentralDataset.products:
        return (row['name'] as String, 'GTIN ${row['gtin']} · $state');
      case CentralDataset.sectors:
        return (row['name'] as String, state);
      case CentralDataset.expirations:
        final date = DateTime.tryParse(row['expiration_date'] as String? ?? '');
        final batch = row['batch_number'] as String?;
        final product = row['product'] as Map<String, dynamic>?;
        final status = switch (row['status']) {
          'active' => 'Ativo',
          'closed' => 'Encerrado',
          'deleted' => 'Excluído',
          _ => 'Sem situação',
        };
        return (
          product?['name'] as String? ?? 'Produto',
          [
            if (batch != null && batch.isNotEmpty) 'Lote $batch',
            if (date != null) 'Validade ${DateFormatter.format(date)}',
            'Qtd. ${row['quantity']}',
            status,
          ].join(' · '),
        );
    }
  }
}
