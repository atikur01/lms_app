import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../../core/sync/sync_models.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/status_badge.dart';
import '../../notes/presentation/notes_controller.dart';

final queuedMutationsProvider =
    FutureProvider.autoDispose<List<QueuedMutation>>((ref) {
      ref.watch(syncSnapshotProvider);
      return ref.watch(syncEngineProvider).getQueuedMutations();
    });

class SyncQueueScreen extends ConsumerWidget {
  const SyncQueueScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot =
        ref.watch(syncSnapshotProvider).value ?? SyncSnapshot.initial;
    final queueAsync = ref.watch(queuedMutationsProvider);
    final conflictsAsync = ref.watch(syncConflictsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Sync Center')),
      body: ListView(
        padding: AppSpacing.pagePadding,
        children: [
          Card(
            child: Padding(
              padding: AppSpacing.cardPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        snapshot.isOnline
                            ? Icons.cloud_done_rounded
                            : Icons.cloud_off_rounded,
                        color: snapshot.isOnline
                            ? AppColors.success
                            : AppColors.warning,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              snapshot.isOnline ? 'Online & Ready' : 'Offline',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              snapshot.lastSyncedAt != null
                                  ? 'Last synced ${Formatters.dateTime(snapshot.lastSyncedAt)}'
                                  : 'Not synced yet in this session',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (snapshot.lastError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.warningSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        snapshot.lastError!,
                        style: const TextStyle(
                          color: Color(0xFF92400E),
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Sync Now',
                          icon: Icons.sync_rounded,
                          isLoading: snapshot.phase == SyncPhase.syncing,
                          onPressed: () =>
                              ref.read(syncEngineProvider).syncNow(),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: AppButton(
                          label: 'Full Re-sync',
                          outlined: true,
                          icon: Icons.restart_alt_rounded,
                          onPressed: snapshot.phase == SyncPhase.syncing
                              ? null
                              : () => ref
                                    .read(syncEngineProvider)
                                    .syncNow(resetCursor: true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Conflicts (${conflictsAsync.value?.length ?? 0})',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          conflictsAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (conflicts) {
              if (conflicts.isEmpty) {
                return Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      'No sync conflicts.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final c in conflicts) ...[
                    Card(
                      child: Padding(
                        padding: AppSpacing.cardPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.message,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Local: ${c.localPayload['body'] ?? ''}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(
                                  onPressed: () async {
                                    await ref
                                        .read(syncEngineProvider)
                                        .resolveConflictKeepServer(c.id);
                                    ref.invalidate(syncConflictsProvider);
                                  },
                                  child: const Text('Keep Server'),
                                ),
                                FilledButton(
                                  onPressed: () async {
                                    await ref
                                        .read(syncEngineProvider)
                                        .resolveConflictKeepLocal(c);
                                    ref.invalidate(syncConflictsProvider);
                                  },
                                  child: const Text('Keep Local'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
          Text(
            'Pending Outbox (${queueAsync.value?.length ?? 0})',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          queueAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => const SizedBox.shrink(),
            data: (items) {
              if (items.isEmpty) {
                return Card(
                  child: Padding(
                    padding: AppSpacing.cardPadding,
                    child: Text(
                      'All offline mutations have been uploaded to the server.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                );
              }
              return Column(
                children: [
                  for (final m in items) ...[
                    Card(
                      child: ListTile(
                        leading: const CircleAvatar(
                          backgroundColor: AppColors.warningSoft,
                          child: Icon(
                            Icons.schedule_send_rounded,
                            color: AppColors.warning,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          m.type,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          '${Formatters.relativeTime(m.createdAt)}${m.lastError != null ? ' • ${m.lastError}' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        trailing: StatusBadge(
                          label: 'Try #${m.attempts + 1}',
                          backgroundColor: AppColors.infoSoft,
                          textColor: AppColors.primary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
