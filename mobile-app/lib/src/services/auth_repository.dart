/// Student identity returned by the configured authentication provider.
class StudentIdentity {
  StudentIdentity({required this.uid, required this.email, required this.provider}) {
    if (uid.trim().isEmpty || email.trim().isEmpty) {
      throw ArgumentError('A verified account identity requires a uid and email');
    }
  }
  final String uid;
  final String email;
  final String provider;
}

class AuthenticationException implements Exception {
  const AuthenticationException(this.message);
  final String message;
  @override
  String toString() => message;
}

abstract class StudentAuthRepository {
  bool get googleAvailable;
  Future<StudentIdentity?> restoreSession();
  Future<StudentIdentity> signIn(String email, String password);
  Future<StudentIdentity> register(String email, String password);
  Future<StudentIdentity> signInWithGoogle();
  Future<void> sendPasswordReset(String email);
  Future<void> signOut();
}

/// Guest-mode fallback for builds without Firebase Authentication settings.
class UnavailableStudentAuthRepository implements StudentAuthRepository {
  const UnavailableStudentAuthRepository();
  @override
  bool get googleAvailable => false;
  @override
  Future<StudentIdentity?> restoreSession() async => null;
  @override
  Future<StudentIdentity> signIn(String email, String password) async =>
      throw const AuthenticationException('Log in is not available yet.');
  @override
  Future<StudentIdentity> register(String email, String password) async =>
      throw const AuthenticationException('Account creation is not available yet.');
  @override
  Future<StudentIdentity> signInWithGoogle() async =>
      throw const AuthenticationException('Google sign-in is not available yet.');
  @override
  Future<void> sendPasswordReset(String email) async =>
      throw const AuthenticationException('Password reset is not available yet.');
  @override
  Future<void> signOut() async {}
}
