import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lms_app/core/config/app_config.dart';
import 'package:lms_app/core/errors/api_error.dart';
import 'package:lms_app/core/errors/error_codes.dart';
import 'package:lms_app/core/theme/app_theme.dart';
import 'package:lms_app/features/auth/presentation/auth_controller.dart';
import 'package:lms_app/features/auth/presentation/login_screen.dart';
import 'package:lms_app/features/auth/presentation/register_screen.dart';

import '../helpers/test_doubles.dart';

class _FakeAuthController extends AuthController {
  _FakeAuthController({
    this.initialState = const AuthState(status: AuthStatus.unauthenticated),
    this.loginError,
  });

  final AuthState initialState;
  final Object? loginError;
  String? lastEmail;
  String? lastPassword;
  String? lastName;

  @override
  AuthState build() => initialState;

  @override
  Future<void> login({required String email, required String password}) async {
    lastEmail = email;
    lastPassword = password;
    if (loginError != null) throw loginError!;
    state = AuthState(status: AuthStatus.authenticated, user: sampleUser());
  }

  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    lastName = name;
    lastEmail = email;
    lastPassword = password;
    state = AuthState(status: AuthStatus.authenticated, user: sampleUser(name: name));
  }
}

void main() {
  testWidgets('LoginScreen validates empty form, fills demo credentials, and shows INVALID_CREDENTIALS error', (tester) async {
    final controller = _FakeAuthController(
      loginError: const AppException(
        code: ErrorCodes.invalidCredentials,
        message: 'Invalid email or password',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LoginScreen(),
        ),
      ),
    );

    await tester.tap(find.text('Sign In'));
    await tester.pump();
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);

    await tester.ensureVisible(find.text('Use Demo Student Account'));
    await tester.tap(find.text('Use Demo Student Account'));
    await tester.pump();

    expect(find.text(AppConfig.studentDemoEmail), findsOneWidget);

    await tester.ensureVisible(find.text('Sign In'));
    await tester.tap(find.text('Sign In'));
    await tester.pumpAndSettle();

    expect(controller.lastEmail, AppConfig.studentDemoEmail);
    expect(controller.lastPassword, AppConfig.studentDemoPassword);
    expect(find.text('Invalid email or password'), findsOneWidget);
  });

  testWidgets('LoginScreen surfaces session expired notice from AuthState', (tester) async {
    final controller = _FakeAuthController(
      initialState: const AuthState(
        status: AuthStatus.unauthenticated,
        errorMessage: 'Your session expired. Please sign in again.',
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LoginScreen(),
        ),
      ),
    );

    expect(find.text('Your session expired. Please sign in again.'), findsOneWidget);
  });

  testWidgets('LoginScreen has no layout overflow on narrow 320px screen', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final controller = _FakeAuthController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('RegisterScreen validates fields and submits valid student registration', (tester) async {
    final controller = _FakeAuthController();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(() => controller),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const RegisterScreen(),
        ),
      ),
    );

    await tester.ensureVisible(find.text('Create Student Account'));
    await tester.tap(find.text('Create Student Account'));
    await tester.pump();

    expect(find.text('Full name is required'), findsOneWidget);
    expect(find.text('Email is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'Nadia Islam');
    await tester.enterText(fields.at(1), 'nadia@lms.test');
    await tester.enterText(fields.at(2), 'secret1234');
    await tester.ensureVisible(find.text('Create Student Account'));
    await tester.tap(find.text('Create Student Account'));
    await tester.pumpAndSettle();

    expect(controller.lastName, 'Nadia Islam');
    expect(controller.lastEmail, 'nadia@lms.test');
    expect(controller.lastPassword, 'secret1234');
  });
}
