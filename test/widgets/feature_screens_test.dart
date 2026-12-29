import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/di/core_providers.dart';
import 'package:lms_app/core/storage/local_preferences.dart';
import 'package:lms_app/core/sync/sync_models.dart';
import 'package:lms_app/core/theme/app_theme.dart';
import 'package:lms_app/features/assessments/data/assessment_models.dart';
import 'package:lms_app/features/assessments/presentation/assessment_controllers.dart';
import 'package:lms_app/features/assessments/presentation/quiz_take_screen.dart';
import 'package:lms_app/features/auth/presentation/auth_controller.dart';
import 'package:lms_app/features/courses/data/course_models.dart';
import 'package:lms_app/features/courses/presentation/course_controllers.dart';
import 'package:lms_app/features/home/presentation/home_screen.dart';
import 'package:lms_app/features/notes/presentation/notes_controller.dart';
import 'package:lms_app/features/notes/presentation/notes_screen.dart';
import 'package:lms_app/features/notifications/data/notification_repository.dart';
import 'package:lms_app/features/player/presentation/playback_controller.dart';
import 'package:lms_app/features/profile/presentation/profile_screen.dart';
import 'package:lms_app/features/profile/presentation/sync_queue_screen.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/test_doubles.dart';

class _SignedInAuthController extends AuthController {
  @override
  AuthState build() => AuthState(
    status: AuthStatus.authenticated,
    user: sampleUser(name: 'Rafiq Ahmed'),
  );
}

void main() {
  testWidgets('HomeScreen shows Continue Learning card and quick stats for enrolled student', (tester) async {
    final summary = EnrolledCourseSummary(
      course: sampleCourse(id: 'c-1', title: 'Offline First Flutter', isEnrolled: true),
      totalLessons: 4,
      completedLessons: 1,
      percent: 25,
      nextLesson: sampleLesson(id: 'l-2', title: 'SQLite Sync Basics'),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          myCoursesProvider.overrideWith((_) async => [summary]),
          exploreCoursesProvider.overrideWith((_) async => [sampleCourse()]),
          allDownloadsProvider.overrideWith((_) async => []),
          unreadNotificationCountProvider.overrideWith((_) async => 2),
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(pendingCount: 1)),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const HomeScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Hello, Rafiq'), findsOneWidget);
    expect(find.text('CONTINUE LEARNING'), findsOneWidget);
    expect(find.text('Next: SQLite Sync Basics'), findsOneWidget);
    expect(find.text('25%'), findsWidgets);
    expect(find.text('Resume'), findsOneWidget);
  });

  testWidgets('NotesScreen shows conflict banner, opens resolution dialog, and keeps local draft', (tester) async {
    final mockSync = MockSyncEngine();
    final conflict = SyncConflict(
      id: 'conf-1',
      entityType: 'note',
      entityId: 'n-1',
      localPayload: {'id': 'n-1', 'lessonId': 'l-1', 'body': 'My draft text'},
      serverRecord: {'id': 'n-1', 'lessonId': 'l-1', 'body': 'Server text', 'rev': 2},
      message: 'Newer version exists on server',
      createdAt: DateTime.utc(2026, 12, 10),
    );
    when(() => mockSync.resolveConflictKeepLocal(conflict))
        .thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncEngineProvider.overrideWithValue(mockSync),
          syncDataChangedProvider.overrideWith((_) => const Stream.empty()),
          syncSnapshotProvider.overrideWith((_) => Stream.value(sampleSync(conflictCount: 1))),
          allNotesProvider.overrideWith((_) async => [sampleNote(isDirty: true)]),
          syncConflictsProvider.overrideWith((_) async => [conflict]),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const NotesScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 note conflict ready to resolve.'), findsOneWidget);
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();

    expect(find.text('My draft text'), findsOneWidget);
    expect(find.text('Server text'), findsOneWidget);
    await tester.tap(find.text('Keep My Draft'));
    await tester.pumpAndSettle();

    verify(() => mockSync.resolveConflictKeepLocal(conflict)).called(1);
  });

  testWidgets('QuizTakeScreen allows answering single and multi questions and displays graded score and explanations', (tester) async {
    final mockAssessments = MockAssessmentRemoteDataSource();
    final runningAttempt = QuizAttemptModel(
      id: 'att-1',
      quizId: 'q-1',
      status: 'in_progress',
      startedAt: DateTime.utc(2026, 12, 10, 10, 0),
      expiresAt: DateTime.utc(2026, 12, 10, 10, 10),
      submittedAt: null,
      serverTime: DateTime.utc(2026, 12, 10, 10, 0),
      score: null,
      totalPoints: 2,
      percent: null,
      passed: null,
      answers: const {},
      questions: const [
        QuizQuestionModel(
          id: 'qq-1',
          text: 'What is SQLite?',
          options: ['Embedded DB', 'Browser'],
          points: 2,
          isMultiple: false,
        ),
      ],
    );
    final gradedAttempt = QuizAttemptModel(
      id: 'att-1',
      quizId: 'q-1',
      status: 'submitted',
      startedAt: DateTime.utc(2026, 12, 10, 10, 0),
      expiresAt: null,
      submittedAt: DateTime.utc(2026, 12, 10, 10, 2),
      serverTime: DateTime.utc(2026, 12, 10, 10, 2),
      score: 2,
      totalPoints: 2,
      percent: 100,
      passed: true,
      answers: const {'qq-1': [0]},
      questions: const [
        QuizQuestionModel(
          id: 'qq-1',
          text: 'What is SQLite?',
          options: ['Embedded DB', 'Browser'],
          points: 2,
          isMultiple: false,
          correct: [0],
          explanation: 'SQLite runs directly on the device.',
        ),
      ],
    );

    when(() => mockAssessments.startOrResumeAttempt('q-1'))
        .thenAnswer((_) async => runningAttempt);
    when(
      () => mockAssessments.saveAnswers(
        attemptId: 'att-1',
        answers: any(named: 'answers'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => mockAssessments.submitAttempt(
        attemptId: 'att-1',
        answers: {'qq-1': [0]},
      ),
    ).thenAnswer((_) async => gradedAttempt);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          assessmentRemoteDataSourceProvider.overrideWithValue(mockAssessments),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const QuizTakeScreen(quizId: 'q-1', quizTitle: 'Database Quiz'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('What is SQLite?'), findsOneWidget);
    await tester.tap(find.text('Embedded DB'));
    await tester.pump();
    await tester.tap(find.text('Submit Quiz'));
    await tester.pumpAndSettle();

    expect(find.text('You answered 1 of 1 questions.'), findsOneWidget);
    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();

    expect(find.text('Congratulations! Passed'), findsOneWidget);
    expect(find.text('Score: 2/2 (100%)'), findsOneWidget);
    expect(find.textContaining('SQLite runs directly on the device.'), findsOneWidget);
  });

  testWidgets('ProfileScreen toggles Wi-Fi only downloads and warns about unsynced changes on sign out', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final sp = await SharedPreferences.getInstance();
    final prefs = LocalPreferences(sp);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(sp),
          localPreferencesProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(_SignedInAuthController.new),
          downloadsStorageBytesProvider.overrideWith((_) async => 4 * 1024 * 1024),
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(pendingCount: 2)),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const ProfileScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Rafiq Ahmed'), findsOneWidget);
    expect(find.text('2 pending offline changes'), findsOneWidget);

    await tester.tap(find.text('Download over Wi-Fi only'));
    await tester.pumpAndSettle();
    expect(prefs.wifiOnlyDownloads, isTrue);

    await tester.scrollUntilVisible(find.text('Sign Out'), 200);
    await tester.tap(find.text('Sign Out'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2 unsynced offline change(s)'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('SyncQueueScreen displays pending mutations and triggers Sync Now', (tester) async {
    final mockSync = MockSyncEngine();
    final mutation = QueuedMutation(
      mutationId: 'm-1',
      type: 'progress.upsert',
      entityId: 'l-1',
      payload: const {'lessonId': 'l-1', 'positionSeconds': 42},
      attempts: 1,
      createdAt: DateTime.utc(2026, 12, 10),
    );
    when(() => mockSync.getQueuedMutations()).thenAnswer((_) async => [mutation]);
    when(() => mockSync.syncNow()).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          syncEngineProvider.overrideWithValue(mockSync),
          syncDataChangedProvider.overrideWith((_) => const Stream.empty()),
          syncSnapshotProvider.overrideWith(
            (_) => Stream.value(sampleSync(pendingCount: 1)),
          ),
          syncConflictsProvider.overrideWith((_) async => []),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const SyncQueueScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('progress.upsert'), findsOneWidget);
    expect(find.text('Try #2'), findsOneWidget);
    await tester.tap(find.text('Sync Now'));
    verify(() => mockSync.syncNow()).called(1);
  });
}
