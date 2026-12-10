import 'package:flutter/material.dart';

import '../../widgets/empty_state_widget.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../core/errors/failures.dart';
import '../../../core/security/branch_login.dart';
import '../../../domain/entities/user.dart';
import '../../../domain/entities/user_role.dart';
import '../../providers/app_providers.dart';
import 'branch_operator_screen.dart';
import '../../widgets/confirmation_dialog.dart';

final allUsersProvider = FutureProvider.autoDispose<List<User>>((ref) async {
  final repo = ref.watch(authRepositoryProvider);
  return await repo.getAllUsers();
});

class UserManagementEntryScreen extends ConsumerWidget {
  const UserManagementEntryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!branchLoginEnabled) return const UserManagementScreen();
    return const BranchOperatorScreen();
  }
}

class UserManagementScreen extends ConsumerWidget {
  const UserManagementScreen({super.key});

  void _showUserFormDialog(BuildContext context, WidgetRef ref, [User? user]) {
    final nameCtrl = TextEditingController(text: user?.fullName ?? '');
    final emailCtrl = TextEditingController(text: user?.email ?? '');
    final passCtrl = TextEditingController();
    UserRole selectedRole = user?.role ?? UserRole.employee;
    final isEditing = user != null;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(isEditing ? 'Editar Usuário' : 'Novo Usuário'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome Completo *',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: emailCtrl,
                      keyboardType: TextInputType.emailAddress,
                      enabled: !isEditing,
                      decoration: const InputDecoration(labelText: 'E-mail *'),
                    ),
                    if (!isEditing) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: passCtrl,
                        obscureText: true,
                        decoration: const InputDecoration(
                          labelText: 'Senha Inicial (mín. 6 chars) *',
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    DropdownButtonFormField<UserRole>(
                      initialValue: selectedRole,
                      decoration: const InputDecoration(
                        labelText: 'Perfil de Acesso',
                      ),
                      items: UserRole.values.map((r) {
                        return DropdownMenuItem(value: r, child: Text(r.label));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedRole = val);
                        }
                      },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text('Cancelar'),
                ),
                ElevatedButton(
                  onPressed: () async {
                    if (nameCtrl.text.trim().isEmpty ||
                        emailCtrl.text.trim().isEmpty) {
                      return;
                    }
                    if (!isEditing && passCtrl.text.length < 6) {
                      return;
                    }

                    Navigator.pop(ctx);
                    final repo = ref.read(authRepositoryProvider);

                    try {
                      if (isEditing) {
                        await repo.updateUser(
                          user.copyWith(
                            fullName: nameCtrl.text.trim(),
                            role: selectedRole,
                          ),
                        );
                      } else {
                        await repo.createUser(
                          email: emailCtrl.text.trim(),
                          fullName: nameCtrl.text.trim(),
                          password: passCtrl.text,
                          role: selectedRole.code,
                        );
                      }
                      ref.invalidate(allUsersProvider);
                    } catch (error) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            error is Failure
                                ? error.message
                                : 'Não foi possível salvar o usuário.',
                          ),
                        ),
                      );
                    }
                  },
                  child: Text(isEditing ? 'Salvar' : 'Criar Conta'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usersAsync = ref.watch(allUsersProvider);

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(title: const Text('Gerenciar Funcionários')),
      floatingActionButton: branchLoginEnabled
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showUserFormDialog(context, ref),
              icon: const Icon(Icons.person_add_rounded),
              label: const Text('Novo Usuário'),
            ),
      body: usersAsync.when(
        data: (users) {
          if (users.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.people_outline_rounded,
              title: 'Nenhum funcionário cadastrado',
              message: branchLoginEnabled
                  ? 'O cadastro de novos usuários é feito pela administração central.'
                  : 'Use Novo Usuário para cadastrar alguém da equipe.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            itemCount: users.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final user = users[index];

              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: user.isActive
                        ? AppColors.primaryContainer
                        : AppColors.surfaceVariant,
                    child: Text(
                      user.fullName.isNotEmpty
                          ? user.fullName[0].toUpperCase()
                          : 'U',
                      style: TextStyle(
                        color: user.isActive
                            ? AppColors.primary
                            : AppColors.textMuted,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Row(
                    children: [
                      Expanded(
                        child: Text(
                          user.fullName,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            decoration: user.isActive
                                ? null
                                : TextDecoration.lineThrough,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: user.isAdmin
                              ? AppColors.primary
                              : AppColors.secondary,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          user.role.label,
                          style: const TextStyle(
                            color: AppColors.onAccent,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Text(
                        user.email,
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.isActive ? 'Status: Ativo' : 'Status: Desativado',
                        style: TextStyle(
                          fontSize: 12,
                          color: user.isActive
                              ? AppColors.statusNormal
                              : AppColors.statusExpired,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (val) async {
                      if (val == 'edit') {
                        _showUserFormDialog(context, ref, user);
                      } else if (val == 'reset') {
                        final temporary = await ref
                            .read(authRepositoryProvider)
                            .adminResetPassword(user.id);
                        if (!context.mounted) return;
                        showDialog(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Senha redefinida'),
                            content: Text(
                              temporary == null
                                  ? 'Um e-mail de redefinição foi enviado para ${user.email}.'
                                  : 'Senha temporária: $temporary\nEntregue ao usuário em mãos e solicite troca no primeiro acesso.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () =>
                                    Navigator.of(dialogContext).pop(),
                                child: const Text('OK'),
                              ),
                            ],
                          ),
                        );
                      } else if (val == 'toggle') {
                        final confirmed = await ConfirmationDialog.show(
                          context,
                          title: user.isActive
                              ? 'Desativar Usuário'
                              : 'Ativar Usuário',
                          content:
                              'Confirma a alteração do status de acesso de ${user.fullName}?',
                        );
                        if (confirmed) {
                          await ref
                              .read(authRepositoryProvider)
                              .setUserActiveStatus(user.id, !user.isActive);
                          ref.invalidate(allUsersProvider);
                        }
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Editar Dados'),
                      ),
                      const PopupMenuItem(
                        value: 'reset',
                        child: Text('Redefinir Senha'),
                      ),
                      PopupMenuItem(
                        value: 'toggle',
                        child: Text(
                          user.isActive ? 'Desativar Conta' : 'Ativar Conta',
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => EmptyStateWidget.retry(
          title: 'Falha ao carregar',
          message: 'Não foi possível carregar funcionários.',
          onAction: () => ref.invalidate(allUsersProvider),
        ),
      ),
    );
  }
}
