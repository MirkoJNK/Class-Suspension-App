import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/features/auth/auth_entry_screen.dart';
import 'package:ready_to_go/src/services/auth_repository.dart';
import 'package:ready_to_go/src/theme/ready_theme.dart';

void main() {
  testWidgets('login offers registration and reset without fake authentication',
      (tester) async {
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: const AuthEntryScreen(
        repository: UnavailableStudentAuthRepository())));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);

    await tester.ensureVisible(find.text('Create an account'));
    await tester.tap(find.text('Create an account'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Create your account'), findsOneWidget);
    expect(find.text('Confirm password'), findsOneWidget);

    await tester.ensureVisible(find.text('Log in').last);
    await tester.tap(find.text('Log in').last);
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Welcome back'), findsOneWidget);

    await tester.ensureVisible(find.text('Forgot password?'));
    await tester.tap(find.text('Forgot password?'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Reset password'), findsOneWidget);
    expect(find.text('Send reset email'), findsOneWidget);
    await tester.tap(find.text('Return to login'));
    await tester.pump(const Duration(milliseconds: 450));
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('form validates and reports unavailable provider honestly',
      (tester) async {
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: const AuthEntryScreen(
        repository: UnavailableStudentAuthRepository())));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Log in').first);
    await tester.pump(const Duration(milliseconds: 140));
    expect(find.text('Enter your email address.'), findsOneWidget);
    expect(find.text('Enter your password.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'student@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'a-test-password');
    await tester.ensureVisible(find.text('Log in').first);
    await tester.tap(find.text('Log in').first);
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('Log in is not available yet.'), findsOneWidget);
    expect(find.text('Welcome back'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('registration blocks mismatched passwords', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: readyTheme(),
      home: const AuthEntryScreen(
        repository: UnavailableStudentAuthRepository(),
        initialPage: AuthPage.register)));
    await tester.pump(const Duration(milliseconds: 120));
    await tester.enterText(find.byType(TextFormField).at(0), 'student@example.com');
    await tester.enterText(find.byType(TextFormField).at(1), 'password');
    await tester.enterText(find.byType(TextFormField).at(2), 'different');
    await tester.ensureVisible(find.text('Create account'));
    await tester.tap(find.text('Create account'));
    await tester.pump(const Duration(milliseconds: 220));
    expect(find.text('Passwords do not match.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
