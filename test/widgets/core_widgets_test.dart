import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/di/core_providers.dart';
import 'package:lms_app/core/sync/sync_models.dart';
import 'package:lms_app/core/theme/app_theme.dart';
import 'package:lms_app/core/widgets/app_button.dart';
import 'package:lms_app/core/widgets/app_text_field.dart';
import 'package:lms_app/core/widgets/connectivity_banner.dart';
import 'package:lms_app/core/widgets/state_views.dart';
import 'package:lms_app/core/widgets/sync_status_chip.dart';
import 'package:lms_app/features/courses/presentation/course_controllers.dart';
import 'package:lms_app/features/courses/presentation/widgets/course_card.dart';
import 'package:mocktail/mocktail.dart';

import '../helpers/test_doubles.dart';

Widget _wrap(Widget child, {List<dynamic> overrides = const [], Key? key}) {
  return ProviderScope(
    key: key,
    overrides: overrides.cast(),
    child: MaterialApp(
      theme: AppTheme.light,
      home: Scaffold(body: child),
    ),
  );
}

void main() {
  testWidgets('AppButton shows spinner and disables tap while loading', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        AppButton(
          label: 'Save',
          isLoading: true,
          onPressed: () => tapped++,
        ),
      ),
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Save'), findsNothing);
    await tester.tap(find.byType(FilledButton));
    expect(tapped, 0);
  });

  testWidgets('AppButton renders outlined destructive variant with icon and fires callback', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _wrap(
        AppButton(
          label: 'Delete',
          icon: Icons.delete_outline,
          outlined: true,
          destructive: true,
          onPressed: () => tapped++,
        ),
      ),
    );

    await tester.tap(find.text('Delete'));
    expect(tapped, 1);
    expect(find.byIcon(Icons.delete_outline), findsOneWidget);
  });

  testWidgets('AppTextField enforces single line when obscureText is true', (tester) async {
    final ctrl = TextEditingController();
    addTearDown(ctrl.dispose);
    await tester.pumpWidget(
      _wrap(
        AppTextField(
          controller: ctrl,
          label: 'Password',
          obscureText: true,
          maxLines: 5,
        ),
      ),
    );

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.obscureText, isTrue);
    expect(field.maxLines, 1);
  });

  testWidgets('ConnectivityBanner reflects synced, offline, conflict, syncing, and queued states', (tester) async {
    final mockSync = MockSyncEngine();
    when(() => mockSync.syncNow()).thenAnswer((_) async {});

    await tester.pumpWidget(
      _wrap(
        const ConnectivityBanner(),
        key: UniqueKey(),
        overrides: [
          syncSnapshotProvider.overrideWith((_) => Stream.value(sampleSync())),
        ],
      ),
    );
    await tester.pump();
    expect(find.byType(AnimatedContainer), findsNothing);

    await tester.pumpWidget(
      _wrap(
        const ConnectivityBanner(),
        key: UniqueKey(),
        overrides: [
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(isOnline: false, pendingCount: 3)),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.textContaining('3 changes queued'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const ConnectivityBanner(),
        key: UniqueKey(),
        overrides: [
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(conflictCount: 2)),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.textContaining('2 sync conflicts need review'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const ConnectivityBanner(),
        key: UniqueKey(),
        overrides: [
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(phase: SyncPhase.syncing)),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.textContaining('Syncing your progress'), findsOneWidget);

    await tester.pumpWidget(
      _wrap(
        const ConnectivityBanner(),
        key: UniqueKey(),
        overrides: [
          syncEngineProvider.overrideWithValue(mockSync),
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(pendingCount: 1)),
          ),
        ],
      ),
    );
    await tester.pump();
    expect(find.text('1 pending change'), findsOneWidget);
    await tester.tap(find.text('Sync'));
    verify(() => mockSync.syncNow()).called(1);
  });

  testWidgets('SyncStatusChip renders every sync state label', (tester) async {
    final cases = [
      (sampleSync(isOnline: false), 'Offline'),
      (sampleSync(conflictCount: 1), '1 conflict'),
      (sampleSync(phase: SyncPhase.syncing), 'Syncing'),
      (sampleSync(pendingCount: 4), '4 queued'),
      (sampleSync(), 'Synced'),
    ];

    for (final (snapshot, expected) in cases) {
      await tester.pumpWidget(
        _wrap(
          const SyncStatusChip(),
          key: UniqueKey(),
          overrides: [
            syncSnapshotProvider.overrideWith((_) => Stream.value(snapshot)),
          ],
        ),
      );
      await tester.pump();
      expect(find.text(expected), findsOneWidget);
    }
  });

  testWidgets('EmptyStateView, ErrorStateView, and OfflineFeatureCard invoke actions', (tester) async {
    var actionCalls = 0;
    await tester.pumpWidget(
      _wrap(
        SingleChildScrollView(
          child: Column(
            children: [
              EmptyStateView(
                icon: Icons.inbox,
                title: 'Empty',
                subtitle: 'Nothing here',
                actionLabel: 'Add',
                onAction: () => actionCalls++,
              ),
              ErrorStateView(
                message: 'Boom',
                onRetry: () => actionCalls++,
              ),
              OfflineFeatureCard(
                featureName: 'Quizzes',
                onRetry: () => actionCalls++,
              ),
            ],
          ),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Add'));
    await tester.tap(find.text('Add'));
    await tester.ensureVisible(find.text('Try Again').first);
    await tester.tap(find.text('Try Again').first);
    await tester.ensureVisible(find.text('Try Again').last);
    await tester.tap(find.text('Try Again').last);
    expect(actionCalls, 3);
    expect(find.textContaining('Quizzes requires an active internet connection'), findsOneWidget);
  });

  testWidgets('CourseCard renders price, enrolled progress bar, and toggles bookmark', (tester) async {
    final mockCourseRepo = MockCourseRepository();
    when(() => mockCourseRepo.toggleBookmark('c-paid', true))
        .thenAnswer((_) async {});

    await tester.pumpWidget(
      _wrap(
        CourseCard(
          course: sampleCourse(
            id: 'c-paid',
            title: 'System Design',
            price: 2500,
            isBookmarked: false,
          ),
        ),
        overrides: [
          courseRepositoryProvider.overrideWithValue(mockCourseRepo),
        ],
      ),
    );

    expect(find.text('System Design'), findsOneWidget);
    expect(find.text('৳2,500'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.bookmark_border_rounded));
    await tester.pump();
    verify(() => mockCourseRepo.toggleBookmark('c-paid', true)).called(1);

    await tester.pumpWidget(
      _wrap(
        CourseCard(
          course: sampleCourse(id: 'c-enr', title: 'Enrolled Course', isEnrolled: true),
          progressPercent: 75,
        ),
        overrides: [
          courseRepositoryProvider.overrideWithValue(mockCourseRepo),
        ],
      ),
    );

    expect(find.text('Enrolled'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });
}
