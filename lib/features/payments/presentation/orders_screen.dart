import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/status_badge.dart';
import '../data/payment_repository.dart';

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ordersAsync = ref.watch(myOrdersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Purchase History')),
      body: ordersAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          isOffline: err is AppException && err.isOfflineOrNetwork,
          message: err is AppException
              ? err.userFriendlyMessage
              : 'Could not load orders.',
          onRetry: () => ref.invalidate(myOrdersProvider),
        ),
        data: (orders) {
          if (orders.isEmpty) {
            return const EmptyStateView(
              icon: Icons.receipt_long_outlined,
              title: 'No orders yet',
              subtitle: 'Your paid course receipts will appear here.',
            );
          }
          return ListView.separated(
            padding: AppSpacing.pagePadding,
            itemCount: orders.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final order = orders[index];
              final (bg, fg) = switch (order.status) {
                'paid' => (AppColors.successSoft, AppColors.success),
                'pending' => (AppColors.warningSoft, const Color(0xFF92400E)),
                _ => (AppColors.dangerSoft, AppColors.danger),
              };
              return Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.all(14),
                  leading: CircleAvatar(
                    backgroundColor: bg,
                    child: Icon(Icons.receipt_long_rounded, color: fg),
                  ),
                  title: Text(
                    order.courseTitle,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  subtitle: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      '${Formatters.dateShort(order.createdAt)} • ${order.provider.toUpperCase()}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        Formatters.price(order.amount, currency: order.currency),
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 4),
                      StatusBadge(
                        label: order.status.toUpperCase(),
                        backgroundColor: bg,
                        textColor: fg,
                      ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}
