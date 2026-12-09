import 'package:flutter/material.dart';

import '../../widgets/empty_state_widget.dart';

import '../../widgets/app_bottom_navigation_bar.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/app_colors.dart';
import '../../../domain/entities/alert_configuration.dart';
import '../../../domain/entities/expiration_urgency.dart';
import '../../providers/app_providers.dart';
import '../../providers/notification_provider.dart';
import '../../widgets/confirmation_dialog.dart';

final alertConfigsAdminProvider =
    FutureProvider.autoDispose<List<AlertConfiguration>>((ref) async {
      final repo = ref.watch(configRepositoryProvider);
      return await repo.getAlertConfigurations();
    });

class AlertRulesScreen extends ConsumerWidget {
  const AlertRulesScreen({super.key});

  Future<void> _showNotificationSettingsDialog(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final repo = ref.read(configRepositoryProvider);
    final values = await Future.wait([
      repo.getNotificationFrequency(),
      repo.getDigestPreferredHour(),
    ]);
    if (!context.mounted) return;

    var frequency = values[0];
    var hour = values[1];
    String? error;
    var saving = false;

    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setState) => AlertDialog(
            title: const Text('Frequência das Notificações'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: frequency,
                  decoration: const InputDecoration(labelText: 'Modo'),
                  items: const [
                    DropdownMenuItem(
                      value: 'band_entry',
                      child: Text('Ao entrar em nova faixa'),
                    ),
                    DropdownMenuItem(
                      value: 'daily',
                      child: Text('Diário por lote'),
                    ),
                    DropdownMenuItem(
                      value: 'digest',
                      child: Text('Resumo diário'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => frequency = value);
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  initialValue: hour,
                  enabled: !saving,
                  decoration: InputDecoration(
                    errorText: error,
                    labelText: 'Horário do resumo diário (HH:mm)',
                  ),
                  onChanged: (value) => hour = value,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              ElevatedButton(
                onPressed: saving
                    ? null
                    : () async {
                        hour = hour.trim();
                        if (!RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')
                            .hasMatch(hour)) {
                          setState(
                            () =>
                                error = 'Informe um horário de 00:00 a 23:59.',
                          );
                          return;
                        }
                        setState(() {
                          saving = true;
                          error = null;
                        });
                        try {
                          await repo.saveNotificationSchedule(frequency, hour);
                          await ref
                              .read(notificationRescheduleProvider)
                              .rescheduleAll();
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                        } catch (e) {
                          if (context.mounted) {
                            setState(() {
                              saving = false;
                              error = 'Falha ao salvar: $e';
                            });
                          }
                        }
                      },
                child: const Text('Salvar'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _showAlertConfigDialog(
    BuildContext context,
    WidgetRef ref, [
    AlertConfiguration? config,
  ]) {
    final nameCtrl = TextEditingController(text: config?.name ?? '');
    final daysCtrl = TextEditingController(
      text: config?.daysThreshold.toString() ?? '7',
    );
    ExpirationUrgency selectedUrgency =
        config?.urgencyLevel ?? ExpirationUrgency.warning;
    final isEditing = config != null;

    showDialog(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(
                isEditing ? 'Editar Regra de Alerta' : 'Nova Regra de Alerta',
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Nome do Alerta *',
                        hintText: 'Ex: Crítico 5 dias',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: daysCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Dias até o Vencimento *',
                        hintText: 'Ex: 5',
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<ExpirationUrgency>(
                      initialValue: selectedUrgency,
                      decoration: const InputDecoration(
                        labelText: 'Nível de Urgência',
                      ),
                      items: ExpirationUrgency.values
                          .where(
                            (u) =>
                                u != ExpirationUrgency.expired &&
                                u != ExpirationUrgency.normal,
                          )
                          .map((u) {
                            return DropdownMenuItem(
                              value: u,
                              child: Text(u.label),
                            );
                          })
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() => selectedUrgency = val);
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
                    final days = int.tryParse(daysCtrl.text);
                    if (nameCtrl.text.trim().isEmpty || days == null) return;
                    Navigator.pop(ctx);

                    final now = DateTime.now().toUtc();
                    final item = AlertConfiguration(
                      id: config?.id ?? '',
                      name: nameCtrl.text.trim(),
                      daysThreshold: days,
                      urgencyLevel: selectedUrgency,
                      colorHex:
                          '#${selectedUrgency.color.toARGB32().toRadixString(16).substring(2)}',
                      isActive: config?.isActive ?? true,
                      createdAt: config?.createdAt ?? now,
                      updatedAt: now,
                    );

                    await ref
                        .read(configRepositoryProvider)
                        .saveAlertConfiguration(item);
                    ref.invalidate(alertConfigsAdminProvider);
                  },
                  child: const Text('Salvar'),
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
    final configsAsync = ref.watch(alertConfigsAdminProvider);

    return Scaffold(
      bottomNavigationBar: const AppBottomNavigationBar(),
      appBar: AppBar(
        title: const Text('Regras de Alerta'),
        actions: [
          IconButton(
            icon: const Icon(Icons.schedule_rounded),
            tooltip: 'Frequência das notificações',
            onPressed: () => _showNotificationSettingsDialog(context, ref),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showAlertConfigDialog(context, ref),
        icon: const Icon(Icons.add_alert_rounded),
        label: const Text('Nova Faixa'),
      ),
      body: configsAsync.when(
        data: (configs) {
          if (configs.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.notifications_none_rounded,
              title: 'Nenhuma regra de alerta',
              message: 'Use Nova faixa para definir quando a equipe deve receber avisos.',
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 80),
            itemCount: configs.length,
            separatorBuilder: (context, index) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final config = configs[index];

              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: config.urgencyLevel.backgroundColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      config.urgencyLevel.icon,
                      color: config.urgencyLevel.iconColor,
                    ),
                  ),
                  title: Text(
                    config.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 15,
                    ),
                  ),
                  subtitle: Text(
                    'Dispara quando faltarem ${config.daysThreshold} dia(s) • Nível: ${config.urgencyLevel.label}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 20),
                        tooltip: 'Editar',
                        onPressed: () =>
                            _showAlertConfigDialog(context, ref, config),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: AppColors.statusExpired,
                          size: 20,
                        ),
                        tooltip: 'Remover',
                        onPressed: () async {
                          final confirmed = await ConfirmationDialog.show(
                            context,
                            title: 'Excluir Faixa de Alerta',
                            content: 'Deseja remover a regra "${config.name}"?',
                            confirmLabel: 'Excluir',
                            confirmColor: AppColors.statusExpired,
                          );
                          if (confirmed) {
                            await ref
                                .read(configRepositoryProvider)
                                .deleteAlertConfiguration(config.id);
                            ref.invalidate(alertConfigsAdminProvider);
                          }
                        },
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
          message: 'Não foi possível carregar regras de alerta.',
          onAction: () => ref.invalidate(alertConfigsAdminProvider),
        ),
      ),
    );
  }
}
