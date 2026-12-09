import 'package:flutter/material.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../providers/auth_provider.dart';
import '../../providers/product_provider.dart';
import '../../providers/sector_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/empty_state_widget.dart';

class ProductListScreen extends ConsumerStatefulWidget {
  const ProductListScreen({super.key});

  @override
  ConsumerState<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends ConsumerState<ProductListScreen> {
  final _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _searchController.text = ref.read(productSearchQueryProvider);
  }

  void _clearFilters() {
    _searchController.clear();
    ref.read(productSearchQueryProvider.notifier).state = '';
    ref.read(productSectorFilterProvider.notifier).state = null;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final productsAsync = ref.watch(productListProvider);
    final sectorsAsync = ref.watch(sectorsProvider);
    final selectedSectorId = ref.watch(productSectorFilterProvider);
    final isAdmin = ref.watch(authStateProvider).value?.isAdmin == true;

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(
        title: const Text('Catálogo de Produtos'),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_scanner_rounded),
            tooltip: 'Escanear Código de Barras',
            onPressed: () => context.push(RouteNames.scanner),
          ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => context.push(RouteNames.productForm),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Novo Produto'),
            )
          : null,
      body: Column(
        children: [
          // Barra de Pesquisa
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Pesquisar produto, marca ou código GTIN...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        tooltip: 'Limpar pesquisa',
                        onPressed: () {
                          _searchController.clear();
                          ref.read(productSearchQueryProvider.notifier).state =
                              '';
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onChanged: (val) {
                ref.read(productSearchQueryProvider.notifier).state = val;
              },
            ),
          ),

          // Filtro por Setores (Chips Horizontais)
          sectorsAsync.when(
            data: (sectors) {
              return SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: const Text('Todos os Setores'),
                        selected: selectedSectorId == null,
                        onSelected: (_) {
                          ref.read(productSectorFilterProvider.notifier).state =
                              null;
                        },
                      ),
                    ),
                    ...sectors.map((s) {
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(s.name),
                          selected: selectedSectorId == s.id,
                          onSelected: (selected) {
                            ref
                                .read(productSectorFilterProvider.notifier)
                                .state = selected
                                ? s.id
                                : null;
                          },
                        ),
                      );
                    }),
                  ],
                ),
              );
            },
            loading: () => const SizedBox(height: 48),
            error: (error, stack) => const SizedBox.shrink(),
          ),

          const Divider(height: 16),

          // Lista de Produtos
          Expanded(
            child: productsAsync.when(
              data: (products) {
                if (products.isEmpty) {
                  final hasFilters =
                      _searchController.text.trim().isNotEmpty ||
                      selectedSectorId != null;
                  return EmptyStateWidget(
                    icon: hasFilters
                        ? Icons.search_off_rounded
                        : Icons.inventory_2_outlined,
                    title: hasFilters
                        ? 'Nenhum produto com esses filtros'
                        : 'Nenhum produto cadastrado',
                    message: hasFilters
                        ? 'Limpe a busca e o setor para ver todo o catálogo.'
                        : 'Os produtos cadastrados aparecerão aqui.',
                    actionLabel: hasFilters ? 'Limpar filtros' : null,
                    actionIcon: Icons.filter_alt_off_outlined,
                    onAction: hasFilters ? _clearFilters : null,
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
                  itemCount: products.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final product = products[index];
                    return Card(
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                        leading: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.shopping_bag_outlined,
                            color: AppColors.primary,
                          ),
                        ),
                        title: Text(
                          product.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 15,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 4),
                            Text(
                              '${product.brand ?? 'Sem marca'} • ${product.unit.code} ${product.netContent != null ? '(${product.netContent})' : ''}',
                              style: const TextStyle(
                                fontSize: 13,
                                color: AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                const Icon(
                                  Icons.qr_code_rounded,
                                  size: 14,
                                  color: AppColors.textMuted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  product.gtin,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textMuted,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        trailing: const Icon(
                          Icons.arrow_forward_ios_rounded,
                          size: 14,
                        ),
                        onTap: () => context.push('/products/${product.id}'),
                      ),
                    );
                  },
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => EmptyStateWidget.retry(
                title: 'Falha ao carregar',
                message: 'Não foi possível carregar produtos.',
                onAction: () => ref.invalidate(productListProvider),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
