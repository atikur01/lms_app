import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import 'playback_controller.dart';

class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final downloadsAsync = ref.watch(allDownloadsProvider);
    final totalBytes = ref.watch(downloadsStorageBytesProvider).value ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Offline Library')),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.secondarySoft.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.storage_rounded,
                  color: AppColors.secondary,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Offline storage used: ${Formatters.fileSize(totalBytes)}',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: downloadsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (_, _) => ErrorStateView(
                message: 'Could not read offline downloads.',
                onRetry: () => ref.invalidate(allDownloadsProvider),
              ),
              data: (downloads) {
                if (downloads.isEmpty) {
                  return const EmptyStateView(
                    icon: Icons.download_for_offline_outlined,
                    title: 'No offline lessons saved',
                    subtitle:
                        'Download videos, audio lectures, or PDFs from any course to keep studying without internet.',
                  );
                }
                return ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: downloads.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final item = downloads[index];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(
                          backgroundColor: AppColors.successSoft,
                          child: Icon(
                            item.kind == 'pdf'
                                ? Icons.picture_as_pdf_outlined
                                : item.kind == 'audio'
                                ? Icons.headphones_rounded
                                : Icons.play_arrow_rounded,
                            color: AppColors.success,
                          ),
                        ),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        subtitle: Text(
                          '${Formatters.fileSize(item.sizeBytes)} • Saved ${Formatters.relativeTime(item.downloadedAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        trailing: IconButton(
                          tooltip: 'Remove download',
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            color: AppColors.danger,
                          ),
                          onPressed: () async {
                            await ref
                                .read(playbackRepositoryProvider)
                                .deleteDownload(item.lessonId);
                            ref.invalidate(allDownloadsProvider);
                            ref.invalidate(downloadsStorageBytesProvider);
                            ref.invalidate(lessonDownloadProvider(item.lessonId));
                          },
                        ),
                        onTap: () => context.push(
                          '/courses/${item.courseId}/lessons/${item.lessonId}',
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
