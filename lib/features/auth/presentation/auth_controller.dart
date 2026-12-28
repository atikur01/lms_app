import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/di/core_providers.dart';
import '../../courses/presentation/course_controllers.dart';
import '../../notes/presentation/notes_controller.dart';
import '../../notifications/data/notification_repository.dart';
import '../../player/presentation/playback_controller.dart';
import '../data/auth_remote_data_source.dart';
import '../data/auth_repository_impl.dart';
import '../data/session_model.dart';
import '../data/user_model.dart';
import '../domain/auth_repository.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(ref.watch(apiClientProvider));
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    remote: ref.watch(authRemoteDataSourceProvider),
    tokenStorage: ref.watch(secureTokenStorageProvider),
    prefs: ref.watch(localPreferencesProvider),
    db: ref.watch(appDatabaseProvider),
    downloadService: ref.watch(fileDownloadServiceProvider),
  );
});

enum AuthStatus { loading, authenticated, unauthenticated }

class AuthState {
  const AuthState({
    required this.status,
    this.user,
    this.errorMessage,
  });

  final AuthStatus status;
  final UserModel? user;
  final String? errorMessage;

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;
}

class AuthController extends Notifier<AuthState> {
  StreamSubscription<void>? _invalidationSub;
  StreamSubscription<dynamic>? _wsSub;

  @override
  AuthState build() {
    _invalidationSub?.cancel();
    _invalidationSub = ref
        .watch(sessionInvalidationBusProvider)
        .stream
        .listen((_) => _handleForceLogout());

    ref.onDispose(() {
      _invalidationSub?.cancel();
      _wsSub?.cancel();
    });

    unawaited(_bootstrap());
    return const AuthState(status: AuthStatus.loading);
  }

  Future<void> _bootstrap() async {
    final repo = ref.read(authRepositoryProvider);
    final user = await repo.restoreSession();
    if (user == null) {
      state = const AuthState(status: AuthStatus.unauthenticated);
      return;
    }

    state = AuthState(status: AuthStatus.authenticated, user: user);
    await _startAuthenticatedServices();
    unawaited(_refreshUserQuietly());
  }

  Future<void> _refreshUserQuietly() async {
    if (!ref.read(connectivityServiceProvider).isOnline) return;
    try {
      final fresh = await ref.read(authRepositoryProvider).refreshProfile();
      if (state.isAuthenticated) {
        state = AuthState(status: AuthStatus.authenticated, user: fresh);
      }
    } catch (_) {}
  }

  Future<void> _startAuthenticatedServices() async {
    final syncEngine = ref.read(syncEngineProvider);
    await syncEngine.initialize();
    final ws = ref.read(wsClientProvider);
    _wsSub?.cancel();
    _wsSub = ws.events.listen((event) {
      if (event.type == 'sync.changed') {
        unawaited(syncEngine.syncNow());
      }
    });
    if (ref.read(connectivityServiceProvider).isOnline) {
      unawaited(ws.connect());
      unawaited(syncEngine.syncNow());
    }
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    final user = await ref
        .read(authRepositoryProvider)
        .login(email: email, password: password);
    state = AuthState(status: AuthStatus.authenticated, user: user);
    await _startAuthenticatedServices();
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    final user = await ref
        .read(authRepositoryProvider)
        .register(name: name, email: email, password: password);
    state = AuthState(status: AuthStatus.authenticated, user: user);
    await _startAuthenticatedServices();
  }

  Future<void> logout() async {
    ref.read(wsClientProvider).disconnect();
    _wsSub?.cancel();
    await ref.read(authRepositoryProvider).logout();
    _invalidateUserCaches();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> logoutAll() async {
    ref.read(wsClientProvider).disconnect();
    _wsSub?.cancel();
    await ref.read(authRepositoryProvider).logoutAll();
    _invalidateUserCaches();
    state = const AuthState(status: AuthStatus.unauthenticated);
  }

  Future<void> updateProfileName(String name) async {
    final updated = await ref.read(authRepositoryProvider).updateProfile(name);
    state = AuthState(status: AuthStatus.authenticated, user: updated);
  }

  Future<void> _handleForceLogout() async {
    if (state.status == AuthStatus.unauthenticated) return;
    ref.read(wsClientProvider).disconnect();
    _wsSub?.cancel();
    await ref.read(authRepositoryProvider).clearLocalSession();
    _invalidateUserCaches();
    state = const AuthState(
      status: AuthStatus.unauthenticated,
      errorMessage: 'Your session expired. Please sign in again.',
    );
  }

  void _invalidateUserCaches() {
    ref.invalidate(exploreCoursesProvider);
    ref.invalidate(courseCategoriesProvider);
    ref.invalidate(myCoursesProvider);
    ref.invalidate(bookmarkedCoursesProvider);
    ref.invalidate(allNotesProvider);
    ref.invalidate(allDownloadsProvider);
    ref.invalidate(downloadsStorageBytesProvider);
    ref.invalidate(unreadNotificationCountProvider);
  }
}

final authControllerProvider = NotifierProvider<AuthController, AuthState>(
  AuthController.new,
);

final sessionsProvider = FutureProvider.autoDispose<List<SessionModel>>((ref) {
  return ref.watch(authRepositoryProvider).getSessions();
});
