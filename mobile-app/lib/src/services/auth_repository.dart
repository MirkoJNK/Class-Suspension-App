/// Typed boundary for the team-owned student authentication implementation.
/// Firebase / Google must be wired by the authorized backend collaborators.
/// No local password storage or simulated successful identities are allowed.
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

/// Honest fallback for the source-only Flutter project. A UI tap cannot
/// create a real account without an explicitly authorized auth provider.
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
