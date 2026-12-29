import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config/app_config.dart';
import 'core/di/core_providers.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/presentation/auth_controller.dart';

class LearnFlowApp extends ConsumerStatefulWidget {
  const LearnFlowApp({super.key});

  @override
  ConsumerState<LearnFlowApp> createState() => _LearnFlowAppState();
}

class _LearnFlowAppState extends ConsumerState<LearnFlowApp>
    with WidgetsBindingObserver {
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<String>? _rejectedSub;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _rejectedSub = ref.read(syncEngineProvider).rejectedMessageStream.listen((
      message,
    ) {
      _messengerKey.currentState?.showSnackBar(
        SnackBar(content: Text(message)),
      );
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _rejectedSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final isAuth = ref.read(authControllerProvider).isAuthenticated;
      if (isAuth && ref.read(connectivityServiceProvider).isOnline) {
        unawaited(ref.read(syncEngineProvider).syncNow());
        unawaited(ref.read(wsClientProvider).connect());
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(themeModeProvider);

    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _messengerKey,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}
