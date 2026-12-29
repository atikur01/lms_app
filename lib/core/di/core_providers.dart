import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../database/app_database.dart';
import '../network/api_client.dart';
import '../network/connectivity_service.dart';
import '../network/token_refresh_manager.dart';
import '../network/ws_client.dart';
import '../storage/file_download_service.dart';
import '../storage/local_preferences.dart';
import '../storage/secure_token_storage.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_models.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPreferencesProvider must be overridden');
});

final localPreferencesProvider = Provider<LocalPreferences>((ref) {
  return LocalPreferences(ref.watch(sharedPreferencesProvider));
});

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase.instance;
});

final secureTokenStorageProvider = Provider<SecureTokenStorage>((ref) {
  return SecureTokenStorage();
});

final connectivityServiceProvider = Provider<ConnectivityService>((ref) {
  final service = ConnectivityService();
  ref.onDispose(service.dispose);
  return service;
});

final isOnlineProvider = StreamProvider<bool>((ref) async* {
  final service = ref.watch(connectivityServiceProvider);
  yield service.isOnline;
  yield* service.onlineStream;
});

class SessionInvalidationBus {
  final _controller = StreamController<void>.broadcast();
  Stream<void> get stream => _controller.stream;
  void notify() => _controller.add(null);
  void dispose() => _controller.close();
}

final sessionInvalidationBusProvider = Provider<SessionInvalidationBus>((ref) {
  final bus = SessionInvalidationBus();
  ref.onDispose(bus.dispose);
  return bus;
});

class TokenRefreshedBus {
  final _controller = StreamController<String>.broadcast();
  Stream<String> get stream => _controller.stream;
  void notify(String accessToken) => _controller.add(accessToken);
  void dispose() => _controller.close();
}

final tokenRefreshedBusProvider = Provider<TokenRefreshedBus>((ref) {
  final bus = TokenRefreshedBus();
  ref.onDispose(bus.dispose);
  return bus;
});

final tokenRefreshManagerProvider = Provider<TokenRefreshManager>((ref) {
  return TokenRefreshManager(
    tokenStorage: ref.watch(secureTokenStorageProvider),
    onSessionInvalidated: () {
      ref.read(sessionInvalidationBusProvider).notify();
    },
    onTokenRefreshed: (tokens) {
      ref.read(tokenRefreshedBusProvider).notify(tokens.accessToken);
    },
  );
});

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    tokenStorage: ref.watch(secureTokenStorageProvider),
    refreshManager: ref.watch(tokenRefreshManagerProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
  );
});

final wsClientProvider = Provider<WsClient>((ref) {
  final client = WsClient(
    tokenStorage: ref.watch(secureTokenStorageProvider),
    refreshManager: ref.watch(tokenRefreshManagerProvider),
  );
  final sub = ref.watch(tokenRefreshedBusProvider).stream.listen(
    client.reauthenticate,
  );
  ref.onDispose(() {
    sub.cancel();
    client.dispose();
  });
  return client;
});

final fileDownloadServiceProvider = Provider<FileDownloadService>((ref) {
  return FileDownloadService(ref.watch(apiClientProvider).rawDio);
});

final syncEngineProvider = Provider<SyncEngine>((ref) {
  final engine = SyncEngine(
    db: ref.watch(appDatabaseProvider),
    apiClient: ref.watch(apiClientProvider),
    connectivityService: ref.watch(connectivityServiceProvider),
    prefs: ref.watch(localPreferencesProvider),
  );
  ref.onDispose(engine.dispose);
  return engine;
});

final syncSnapshotProvider = StreamProvider<SyncSnapshot>((ref) async* {
  final engine = ref.watch(syncEngineProvider);
  yield engine.state;
  yield* engine.stateStream;
});

final syncDataChangedProvider = StreamProvider<String>((ref) {
  return ref.watch(syncEngineProvider).dataChangedStream;
});

final wsEventsProvider = StreamProvider<WsEvent>((ref) {
  return ref.watch(wsClientProvider).events;
});

class ThemeModeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final stored = ref.watch(localPreferencesProvider).themeMode;
    return switch (stored) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  Future<void> setMode(ThemeMode mode) async {
    state = mode;
    final key = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await ref.read(localPreferencesProvider).setThemeMode(key);
  }
}

final themeModeProvider = NotifierProvider<ThemeModeController, ThemeMode>(
  ThemeModeController.new,
);
