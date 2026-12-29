import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/assessments/presentation/assignment_detail_screen.dart';
import '../../features/assessments/presentation/quiz_take_screen.dart';
import '../../features/auth/presentation/auth_controller.dart';
import '../../features/auth/presentation/forgot_password_screen.dart';
import '../../features/auth/presentation/login_screen.dart';
import '../../features/auth/presentation/register_screen.dart';
import '../../features/auth/presentation/sessions_screen.dart';
import '../../features/certificates/presentation/certificates_screen.dart';
import '../../features/chat/presentation/course_chat_screen.dart';
import '../../features/courses/presentation/bookmarks_screen.dart';
import '../../features/courses/presentation/course_detail_screen.dart';
import '../../features/courses/presentation/explore_screen.dart';
import '../../features/courses/presentation/my_learning_screen.dart';
import '../../features/home/presentation/home_screen.dart';
import '../../features/notes/presentation/notes_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/payments/presentation/checkout_webview_screen.dart';
import '../../features/payments/presentation/orders_screen.dart';
import '../../features/player/presentation/downloads_screen.dart';
import '../../features/player/presentation/lesson_player_screen.dart';
import '../../features/profile/presentation/change_password_screen.dart';
import '../../features/profile/presentation/edit_profile_screen.dart';
import '../../features/profile/presentation/profile_screen.dart';
import '../../features/profile/presentation/sync_queue_screen.dart';
import '../widgets/connectivity_banner.dart';

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(authControllerProvider, (_, _) => notifyListeners());
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);
  ref.onDispose(refreshNotifier.dispose);

  return GoRouter(
    initialLocation: '/home',
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authControllerProvider);
      final location = state.matchedLocation;
      final isAuthRoute =
          location == '/login' ||
          location == '/register' ||
          location == '/forgot-password';
      final isSplash = location == '/splash';

      if (authState.status == AuthStatus.loading) {
        return isSplash ? null : '/splash';
      }
      if (!authState.isAuthenticated) {
        return isAuthRoute ? null : '/login';
      }
      if (isAuthRoute || isSplash) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const _SplashScreen(),
      ),
      GoRoute(
        path: '/login',
        builder: (_, _) => const LoginScreen(),
      ),
      GoRoute(
        path: '/register',
        builder: (_, _) => const RegisterScreen(),
      ),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => const ForgotPasswordScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return _MainShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/home',
                builder: (_, _) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/explore',
                builder: (_, _) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/learning',
                builder: (_, _) => const MyLearningScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/notes',
                builder: (_, _) => const NotesScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: '/profile',
                builder: (_, _) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: '/courses/:courseId',
        builder: (_, state) =>
            CourseDetailScreen(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/courses/:courseId/lessons/:lessonId',
        builder: (_, state) => LessonPlayerScreen(
          courseId: state.pathParameters['courseId']!,
          lessonId: state.pathParameters['lessonId']!,
        ),
      ),
      GoRoute(
        path: '/courses/:courseId/chat',
        builder: (_, state) =>
            CourseChatScreen(courseId: state.pathParameters['courseId']!),
      ),
      GoRoute(
        path: '/quizzes/:quizId',
        builder: (_, state) {
          final extra = state.extra as Map<String, dynamic>?;
          return QuizTakeScreen(
            quizId: state.pathParameters['quizId']!,
            quizTitle: (extra?['title'] as String?) ?? 'Quiz',
            courseId: extra?['courseId'] as String?,
          );
        },
      ),
      GoRoute(
        path: '/assignments/:assignmentId',
        builder: (_, state) => AssignmentDetailScreen(
          assignmentId: state.pathParameters['assignmentId']!,
          courseId: state.extra as String?,
        ),
      ),
      GoRoute(
        path: '/checkout',
        builder: (_, state) {
          final extra = Map<String, dynamic>.from(state.extra as Map);
          return CheckoutWebViewScreen(
            orderId: extra['orderId'] as String,
            paymentUrl: extra['paymentUrl'] as String,
            courseTitle: extra['courseTitle'] as String,
          );
        },
      ),
      GoRoute(
        path: '/bookmarks',
        builder: (_, _) => const BookmarksScreen(),
      ),
      GoRoute(
        path: '/downloads',
        builder: (_, _) => const DownloadsScreen(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
      GoRoute(
        path: '/orders',
        builder: (_, _) => const OrdersScreen(),
      ),
      GoRoute(
        path: '/certificates',
        builder: (_, _) => const CertificatesScreen(),
      ),
      GoRoute(
        path: '/sessions',
        builder: (_, _) => const SessionsScreen(),
      ),
      GoRoute(
        path: '/sync-queue',
        builder: (_, _) => const SyncQueueScreen(),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (_, _) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/change-password',
        builder: (_, _) => const ChangePasswordScreen(),
      ),
    ],
  );
});

class _MainShell extends StatelessWidget {
  const _MainShell({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  Future<void> _confirmExit(BuildContext context) async {
    final shouldExit = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Exit LearnFlow?'),
        content: const Text(
          'Your downloaded lessons, progress, and offline notes are saved safely on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Exit'),
          ),
        ],
      ),
    );
    if (shouldExit == true) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (navigationShell.currentIndex != 0) {
          navigationShell.goBranch(0);
          return;
        }
        _confirmExit(context);
      },
      child: Scaffold(
        body: Column(
          children: [
            const ConnectivityBanner(),
            Expanded(child: navigationShell),
          ],
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            border: Border(
              top: BorderSide(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          child: NavigationBar(
            selectedIndex: navigationShell.currentIndex,
            onDestinationSelected: (index) {
              navigationShell.goBranch(
                index,
                initialLocation: index == navigationShell.currentIndex,
              );
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.explore_outlined),
                selectedIcon: Icon(Icons.explore_rounded),
                label: 'Explore',
              ),
              NavigationDestination(
                icon: Icon(Icons.menu_book_outlined),
                selectedIcon: Icon(Icons.menu_book_rounded),
                label: 'Learning',
              ),
              NavigationDestination(
                icon: Icon(Icons.edit_note_outlined),
                selectedIcon: Icon(Icons.edit_note_rounded),
                label: 'Notes',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline_rounded),
                selectedIcon: Icon(Icons.person_rounded),
                label: 'Profile',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SplashScreen extends StatelessWidget {
  const _SplashScreen();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Loading your offline workspace...'),
          ],
        ),
      ),
    );
  }
}
