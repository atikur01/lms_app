import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../di/core_providers.dart';
import '../sync/sync_models.dart';
import '../theme/app_colors.dart';

class SyncStatusChip extends ConsumerWidget {
  const SyncStatusChip({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot =
        ref.watch(syncSnapshotProvider).value ?? SyncSnapshot.initial;

    final (Color bg, Color fg, IconData icon, String label) = switch (snapshot) {
      SyncSnapshot(isOnline: false) => (
        AppColors.warningSoft,
        const Color(0xFF92400E),
        Icons.cloud_off_rounded,
        'Offline',
      ),
      SyncSnapshot(conflictCount: > 0) => (
        AppColors.dangerSoft,
        AppColors.danger,
        Icons.warning_amber_rounded,
        '${snapshot.conflictCount} conflict',
      ),
      SyncSnapshot(phase: SyncPhase.syncing) => (
        AppColors.infoSoft,
        AppColors.primary,
        Icons.sync_rounded,
        'Syncing',
      ),
      SyncSnapshot(pendingCount: > 0) => (
        AppColors.warningSoft,
        const Color(0xFF92400E),
        Icons.cloud_upload_outlined,
        '${snapshot.pendingCount} queued',
      ),
      _ => (
        AppColors.successSoft,
        AppColors.success,
        Icons.cloud_done_rounded,
        'Synced',
      ),
    };

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap ?? () => ref.read(syncEngineProvider).syncNow(),
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
