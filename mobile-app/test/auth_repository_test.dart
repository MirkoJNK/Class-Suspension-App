import 'package:flutter_test/flutter_test.dart';
import 'package:ready_to_go/src/services/auth_repository.dart';

void main() {
  test('unconfigured repository never creates a real session', () async {
    const repo = UnavailableStudentAuthRepository();
    expect(await repo.restoreSession(), isNull);
    expect(repo.googleAvailable, false);
    await expectLater(repo.signIn('test@example.com', 'password'),
      throwsA(isA<AuthenticationException>()));
    await expectLater(repo.register('test@example.com', 'password'),
      throwsA(isA<AuthenticationException>()));
    await expectLater(repo.sendPasswordReset('test@example.com'),
      throwsA(isA<AuthenticationException>()));
    await expectLater(repo.signInWithGoogle(),
      throwsA(isA<AuthenticationException>()));
  });
}
