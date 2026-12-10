import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/failures.dart';
import '../../../domain/entities/branch_login_choice.dart';
import '../../providers/auth_provider.dart';
import '../../providers/branch_switch_provider.dart';
import '../../routing/route_names.dart';

class BranchSwitchScreen extends ConsumerStatefulWidget {
  const BranchSwitchScreen({super.key});

  @override
  ConsumerState<BranchSwitchScreen> createState() => _BranchSwitchScreenState();
}

class _BranchSwitchScreenState extends ConsumerState<BranchSwitchScreen> {
  bool _switching = false;
  String? _error;

  Future<void> _switchTo(BranchLoginChoice branch) async {
    setState(() {
      _switching = true;
      _error = null;
    });
    try {
      await ref.read(authStateProvider.notifier).switchBranch(branch);
      if (mounted) context.go(RouteNames.dashboard);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _switching = false;
        _error = error is Failure
            ? error.message
            : 'Não foi possível trocar de filial.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = ref.watch(branchSwitchOptionsProvider);
    return PopScope(
      canPop: !_switching,
      child: Scaffold(
        appBar: AppBar(title: const Text('Trocar filial')),
        body: _switching
            ? const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Trocando de filial',
                ),
              )
            : options.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        error is Failure
                            ? error.message
                            : 'Não foi possível carregar suas filiais.',
                      ),
                      TextButton(
                        onPressed: () =>
                            ref.invalidate(branchSwitchOptionsProvider),
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
                data: (options) => Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 640),
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        if (_error case final error?) Text(error),
                        if (options.branches.isEmpty)
                          const ListTile(
                            title: Text('Nenhuma filial disponível.'),
                          ),
                        if (options.branches.length == 1 &&
                            options.branches.single.id ==
                                options.currentBranchId)
                          const ListTile(
                            title: Text(
                              'Você tem acesso somente à filial atual.',
                            ),
                          ),
                        for (final branch in options.branches)
                          ListTile(
                            leading: const Icon(Icons.storefront_outlined),
                            title: Text(branch.branchName),
                            subtitle: Text(branch.companyName),
                            trailing: branch.id == options.currentBranchId
                                ? const Text('Filial atual')
                                : const Icon(Icons.chevron_right),
                            onTap: branch.id == options.currentBranchId
                                ? null
                                : () => _switchTo(branch),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
