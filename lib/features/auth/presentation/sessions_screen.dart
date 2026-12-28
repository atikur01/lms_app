import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import 'auth_controller.dart';

class SessionsScreen extends ConsumerWidget {
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessionsAsync = ref.watch(sessionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Active Devices')),
      body: sessionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) {
          final isOffline = err is AppException && err.isOfflineOrNetwork;
          return ErrorStateView(
            isOffline: isOffline,
            message: err is AppException
                ? err.userFriendlyMessage
                : 'Failed to load active sessions.',
            onRetry: () => ref.invalidate(sessionsProvider),
          );
        },
        data: (sessions) {
          return Column(
            children: [
              Expanded(
                child: ListView.separated(
                  padding: AppSpacing.pagePadding,
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(height: AppSpacing.md),
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    return Card(
                      child: Padding(
                        padding: AppSpacing.cardPadding,
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: session.isCurrent
                                    ? AppColors.primarySoft
                                    : Theme.of(context)
                                          .colorScheme
                                          .surfaceContainerHighest,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.smartphone_rounded,
                                color: session.isCurrent
                                    ? AppColors.primary
                                    : Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          session.deviceName ?? 'Unknown device',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                      if (session.isCurrent) ...[
                                        const SizedBox(width: 8),
                                        const StatusBadge(
                                          label: 'This device',
                                          backgroundColor:
                                              AppColors.successSoft,
                                          textColor: AppColors.success,
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Last active ${Formatters.relativeTime(session.lastUsedAt)}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                  Text(
                                    'Signed in ${Formatters.dateShort(session.createdAt)}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            if (!session.isCurrent)
                              IconButton(
                                tooltip: 'Revoke device',
                                icon: const Icon(
                                  Icons.logout_rounded,
                                  color: AppColors.danger,
                                ),
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(authRepositoryProvider)
                                        .revokeSession(session.id);
                                    ref.invalidate(sessionsProvider);
                                  } on AppException catch (e) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                e.userFriendlyMessage,
                                              ),
                                            ),
                                          );
                                    }
                                  }
                                },
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: AppButton(
                    label: 'Sign Out All Devices',
                    outlined: true,
                    destructive: true,
                    icon: Icons.devices_other_rounded,
                    onPressed: () async {
                      final confirmed = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('Sign out everywhere?'),
                          content: const Text(
                            'All devices including this one will be signed out and local offline data will be cleared.',
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(ctx, false),
                              child: const Text('Cancel'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.pop(ctx, true),
                              child: const Text('Sign Out All'),
                            ),
                          ],
                        ),
                      );
                      if (confirmed == true) {
                        await ref
                            .read(authControllerProvider.notifier)
                            .logoutAll();
                      }
                    },
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
