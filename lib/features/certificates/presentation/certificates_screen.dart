import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/state_views.dart';
import '../data/certificate_repository.dart';

class CertificatesScreen extends ConsumerWidget {
  const CertificatesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final certsAsync = ref.watch(myCertificatesProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Certificates')),
      body: certsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => ErrorStateView(
          isOffline: err is AppException && err.isOfflineOrNetwork,
          message: err is AppException
              ? err.userFriendlyMessage
              : 'Could not load certificates.',
          onRetry: () => ref.invalidate(myCertificatesProvider),
        ),
        data: (certs) {
          if (certs.isEmpty) {
            return const EmptyStateView(
              icon: Icons.workspace_premium_outlined,
              title: 'No certificates earned yet',
              subtitle:
                  'Complete all lessons in an enrolled course to claim your verified certificate.',
            );
          }
          return ListView.separated(
            padding: AppSpacing.pagePadding,
            itemCount: certs.length,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
            itemBuilder: (context, index) {
              final cert = certs[index];
              final verifyUrl = AppConfig.resolveUrl(cert.verifyUrl);
              final pdfUrl = AppConfig.resolveUrl(cert.pdfUrl);
              return Card(
                child: Padding(
                  padding: AppSpacing.cardPadding,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.primarySoft,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.workspace_premium_rounded,
                              color: AppColors.primary,
                              size: 26,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  cert.courseTitle,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                                Text(
                                  'Issued ${Formatters.dateShort(cert.issuedAt)}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Serial: ${cert.serial}',
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      Text(
                        'Instructor: ${cert.instructorName}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => launchUrl(
                                Uri.parse(pdfUrl),
                                mode: LaunchMode.externalApplication,
                              ),
                              icon: const Icon(
                                Icons.picture_as_pdf_outlined,
                                size: 18,
                              ),
                              label: const Text('PDF'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () => launchUrl(
                                Uri.parse(verifyUrl),
                                mode: LaunchMode.externalApplication,
                              ),
                              icon: const Icon(
                                Icons.verified_outlined,
                                size: 18,
                              ),
                              label: const Text('Verify'),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Share certificate',
                            icon: const Icon(Icons.share_outlined),
                            onPressed: () {
                              SharePlus.instance.share(
                                ShareParams(
                                  text:
                                      'I completed "${cert.courseTitle}"! Verify certificate (${cert.serial}): $verifyUrl',
                                ),
                              );
                            },
                          ),
                        ],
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
