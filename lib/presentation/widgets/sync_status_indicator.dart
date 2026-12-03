import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/constants/app_colors.dart';
import '../../domain/entities/sync_status.dart';
import '../providers/sync_provider.dart';

class SyncStatusIndicator extends ConsumerWidget {
  const SyncStatusIndicator({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final syncStatusAsync = ref.watch(syncStatusStreamProvider);
    final pendingCountAsync = ref.watch(pendingSyncCountProvider);

    final status = syncStatusAsync.value ?? SyncStatus.synced;
    final pendingCount = pendingCountAsync.value ?? 0;

    Color color;
    IconData icon;
    String label;

    switch (status) {
      case SyncStatus.synced:
        color = AppColors.syncSuccess;
        icon = Icons.cloud_done_rounded;
        label = pendingCount > 0 ? '$pendingCount pendente(s)' : 'Sincronizado';
        break;
      case SyncStatus.syncing:
        color = AppColors.syncActive;
        icon = Icons.sync_rounded;
        label = 'Sincronizando...';
        break;
      case SyncStatus.offline:
        color = AppColors.syncPending;
        icon = Icons.cloud_off_rounded;
        label = pendingCount > 0
            ? 'Offline ($pendingCount pendentes)'
            : 'Offline';
        break;
      case SyncStatus.pending:
        color = AppColors.syncPending;
        icon = Icons.schedule_rounded;
        label = '$pendingCount pendente(s)';
        break;
      case SyncStatus.error:
        color = AppColors.syncError;
        icon = Icons.sync_problem_rounded;
        label = 'Erro sync ($pendingCount pendentes)';
        break;
    }

    return InkWell(
      onTap: () async {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              status == SyncStatus.syncing
                  ? 'Sincronização em andamento...'
                  : 'Iniciando sincronização agora...',
            ),
            duration: const Duration(seconds: 2),
          ),
        );
        await ref.read(syncActionsProvider).syncNow();
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            status == SyncStatus.syncing
                ? SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      valueColor: AlwaysStoppedAnimation<Color>(color),
                    ),
                  )
                : Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
