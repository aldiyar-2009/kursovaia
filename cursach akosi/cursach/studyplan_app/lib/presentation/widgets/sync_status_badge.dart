import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../bloc/sync/sync_bloc.dart';
import '../../bloc/sync/sync_event.dart';
import '../../bloc/sync/sync_state.dart';
import '../../core/constants/app_colors.dart';

class SyncStatusBadge extends StatelessWidget {
  const SyncStatusBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SyncBloc, SyncState>(
      builder: (context, state) {
        Color badgeColor;
        IconData badgeIcon;
        String tooltip;

        if (state.status == SyncStatus.syncing) {
          badgeColor = AppColors.accent;
          badgeIcon = Icons.sync;
          tooltip = 'Синхронизация...';
        } else if (!state.isOnline) {
          badgeColor = AppColors.priorityHigh;
          badgeIcon = Icons.cloud_off;
          tooltip = 'Офлайн режим';
        } else if (state.status == SyncStatus.error) {
          badgeColor = AppColors.priorityHigh;
          badgeIcon = Icons.sync_problem;
          tooltip = 'Ошибка синхронизации: ${state.errorMessage ?? ''}';
        } else {
          badgeColor = AppColors.syncSynced;
          badgeIcon = Icons.cloud_done;
          tooltip = state.lastSyncAt != null
              ? 'Синхронизировано'
              : 'Готов к синхронизации';
        }

        return IconButton(
          icon: Stack(
            alignment: Alignment.center,
            children: [
              if (state.status == SyncStatus.syncing)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(AppColors.accent),
                  ),
                ),
              Icon(
                badgeIcon,
                color: badgeColor,
                size: 20,
              ),
            ],
          ),
          tooltip: tooltip,
          onPressed: () {
            context.read<SyncBloc>().add(const TriggerSyncEvent(isSilent: false));
          },
        );
      },
    );
  }
}
