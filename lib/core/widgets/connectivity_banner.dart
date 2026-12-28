import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../di/core_providers.dart';
import '../sync/sync_models.dart';
import '../theme/app_colors.dart';

class ConnectivityBanner extends ConsumerWidget {
  const ConnectivityBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot =
        ref.watch(syncSnapshotProvider).value ?? SyncSnapshot.initial;

    if (snapshot.isOnline &&
        snapshot.phase != SyncPhase.syncing &&
        snapshot.pendingCount == 0 &&
        snapshot.conflictCount == 0) {
      return const SizedBox.shrink();
    }

    final (Color bg, Color fg, IconData icon, String text, Widget? action) =
        !snapshot.isOnline
        ? (
            AppColors.warningSoft,
            const Color(0xFF92400E),
            Icons.cloud_off_rounded,
            snapshot.pendingCount > 0
                ? 'Offline mode • ${snapshot.pendingCount} change${snapshot.pendingCount == 1 ? '' : 's'} queued'
                : 'Offline mode • Studying from saved data',
            null,
          )
        : snapshot.conflictCount > 0
        ? (
            AppColors.dangerSoft,
            const Color(0xFF991B1B),
            Icons.sync_problem_rounded,
            '${snapshot.conflictCount} sync conflict${snapshot.conflictCount == 1 ? '' : 's'} need review',
            null,
          )
        : snapshot.phase == SyncPhase.syncing
        ? (
            AppColors.infoSoft,
            AppColors.primaryDark,
            Icons.sync_rounded,
            'Syncing your progress and notes...',
            const SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          )
        : (
            AppColors.warningSoft,
            const Color(0xFF92400E),
            Icons.schedule_send_rounded,
            '${snapshot.pendingCount} pending change${snapshot.pendingCount == 1 ? '' : 's'}',
            TextButton(
              onPressed: () => ref.read(syncEngineProvider).syncNow(),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                foregroundColor: const Color(0xFF92400E),
              ),
              child: const Text('Sync'),
            ),
          );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      width: double.infinity,
      color: bg,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Icon(icon, size: 17, color: fg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(
                  color: fg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ?action,
          ],
        ),
      ),
    );
  }
}
