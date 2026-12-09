import 'package:flutter/material.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_colors.dart';
import '../../providers/app_providers.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notification_provider.dart';
import '../../providers/sync_provider.dart';
import '../../routing/route_names.dart';
import '../../widgets/confirmation_dialog.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  bool _pushEnabled = true;
  bool _dailyDigest = true;
  String _preferredHour = '08:00';
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    final configRepo = ref.read(configRepositoryProvider);
    final settings = await configRepo.getNotificationSettings(user.id);
    if (mounted) {
      setState(() {
        _pushEnabled = settings.pushEnabled;
        _dailyDigest = settings.dailyDigest;
        _preferredHour = settings.preferredHour;
      });
    }
  }

  Future<void> _saveSettings() async {
    final user = ref.read(authStateProvider).value;
    if (user == null) return;

    setState(() => _isLoading = true);
    try {
      final configRepo = ref.read(configRepositoryProvider);
      final current = await configRepo.getNotificationSettings(user.id);
      final updated = current.copyWith(
        pushEnabled: _pushEnabled,
        dailyDigest: _dailyDigest,
        preferredHour: _preferredHour,
      );
      await configRepo.saveNotificationSettings(updated);
      await ref.read(notificationRescheduleProvider).rescheduleAll();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Preferências de notificação salvas!')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final currentController = TextEditingController();
    final nextController = TextEditingController();
    final confirmController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Alterar Senha'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: currentController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Senha atual'),
            ),
            TextField(
              controller: nextController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Nova senha (mínimo 8 caracteres)',
              ),
            ),
            TextField(
              controller: confirmController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Confirmar nova senha',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );

    if (saved != true) {
      currentController.dispose();
      nextController.dispose();
      confirmController.dispose();
      return;
    }

    if (nextController.text != confirmController.text) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('As novas senhas não coincidem.')),
        );
      }
      return;
    }

    setState(() => _isLoading = true);
    try {
      await ref
          .read(authStateProvider.notifier)
          .changePassword(currentController.text, nextController.text);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Senha alterada com sucesso.')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erro: $e'),
            backgroundColor: AppColors.statusExpired,
          ),
        );
      }
    } finally {
      currentController.dispose();
      nextController.dispose();
      confirmController.dispose();
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authStateProvider).value;
    final syncStatusAsync = ref.watch(syncStatusStreamProvider);
    final pendingCountAsync = ref.watch(pendingSyncCountProvider);

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(
        title: const Text('Meu Perfil'),
        bottom: _isLoading
            ? const PreferredSize(
                preferredSize: Size.fromHeight(2),
                child: LinearProgressIndicator(minHeight: 2),
              )
            : null,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Card de Identificação do Usuário
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 36,
                      backgroundColor: AppColors.primaryContainer,
                      child: Text(
                        user?.fullName.isNotEmpty == true
                            ? user!.fullName[0].toUpperCase()
                            : 'U',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      user?.fullName ?? 'Operador',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      user?.email ?? '',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: user?.isAdmin == true
                            ? AppColors.primary
                            : AppColors.secondary,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        user?.role.label ?? 'Funcionário',
                        style: const TextStyle(
                          color: AppColors.onAccent,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Card de Status de Sincronização
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.sync_rounded, color: AppColors.primary),
                        SizedBox(width: 8),
                        Text(
                          'Sincronização & Offline',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        const Text('Estado atual'),
                        Text(
                          syncStatusAsync.value?.label ??
                              (syncStatusAsync.hasError
                                  ? 'Status indisponível'
                                  : 'Verificando…'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        const Text('Itens pendentes na fila'),
                        Text(
                          pendingCountAsync.value?.toString() ??
                              (pendingCountAsync.hasError
                                  ? 'Indisponível'
                                  : 'Verificando…'),
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        await ref.read(syncActionsProvider).syncNow();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Sincronização acionada.'),
                            ),
                          );
                        }
                      },
                      icon: const Icon(Icons.sync_rounded),
                      label: const Text('Sincronizar agora'),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // Card de Notificações
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          Icons.notifications_active_outlined,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Preferências de Alertas',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Alertas no Dispositivo'),
                      subtitle: const Text(
                        'Receber notificações de produtos vencendo',
                      ),
                      value: _pushEnabled,
                      onChanged: (val) {
                        setState(() => _pushEnabled = val);
                        _saveSettings();
                      },
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Resumo Diário'),
                      subtitle: const Text(
                        'Resumo consolidado matinal dos lotes em alerta',
                      ),
                      value: _dailyDigest,
                      onChanged: (val) {
                        setState(() => _dailyDigest = val);
                        _saveSettings();
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Horário preferido para lembretes:'),
                        DropdownButton<String>(
                          value: _preferredHour,
                          items: const [
                            DropdownMenuItem(
                              value: '07:00',
                              child: Text('07:00'),
                            ),
                            DropdownMenuItem(
                              value: '08:00',
                              child: Text('08:00'),
                            ),
                            DropdownMenuItem(
                              value: '09:00',
                              child: Text('09:00'),
                            ),
                            DropdownMenuItem(
                              value: '14:00',
                              child: Text('14:00'),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              setState(() => _preferredHour = val);
                              _saveSettings();
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _showChangePasswordDialog,
              icon: const Icon(Icons.lock_reset_outlined),
              label: const Text('Alterar Minha Senha'),
            ),
            const SizedBox(height: 24),

            // Botão Sair
            ElevatedButton.icon(
              onPressed: () async {
                final confirmed = await ConfirmationDialog.show(
                  context,
                  title: 'Encerrar Sessão',
                  content: 'Deseja realmente sair da sua conta?',
                  confirmLabel: 'Sair',
                  confirmColor: AppColors.statusExpired,
                );

                if (confirmed) {
                  await ref.read(authStateProvider.notifier).logout();
                  if (context.mounted) {
                    context.go(RouteNames.login);
                  }
                }
              },
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Sair do Aplicativo'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.statusExpired,
                minimumSize: const Size.fromHeight(48),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
