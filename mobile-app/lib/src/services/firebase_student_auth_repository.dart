import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'auth_repository.dart';

/// Firebase keeps the authentication session and manages its credentials.
class FirebaseStudentAuthRepository implements StudentAuthRepository {
  FirebaseStudentAuthRepository(this._auth, {required this.googleAvailable});

  final FirebaseAuth _auth;

  @override
  final bool googleAvailable;

  static Future<StudentAuthRepository> initialize() async {
    const apiKey = String.fromEnvironment('READY_TO_GO_FIREBASE_API_KEY');
    const appId = String.fromEnvironment('READY_TO_GO_FIREBASE_APP_ID');
    const projectId = String.fromEnvironment('READY_TO_GO_FIREBASE_PROJECT_ID');
    const senderId = String.fromEnvironment('READY_TO_GO_FIREBASE_SENDER_ID');
    const authDomain = String.fromEnvironment('READY_TO_GO_FIREBASE_AUTH_DOMAIN');
    const enableGoogle = bool.fromEnvironment('READY_TO_GO_GOOGLE_SIGN_IN');
    const emulatorHost = String.fromEnvironment('READY_TO_GO_AUTH_EMULATOR_HOST');
    const emulatorPort = int.fromEnvironment('READY_TO_GO_AUTH_EMULATOR_PORT', defaultValue: 9099);

    if (apiKey.isEmpty || appId.isEmpty || projectId.isEmpty || senderId.isEmpty) {
      return const UnavailableStudentAuthRepository();
    }
    if (emulatorHost.isNotEmpty && (!kDebugMode || !projectId.startsWith('demo-'))) {
      debugPrint('Student Auth emulator requires a debug build and a demo project.');
      return const UnavailableStudentAuthRepository();
    }

    try {
      final app = await Firebase.initializeApp(options: FirebaseOptions(
        apiKey: apiKey,
        appId: appId,
        projectId: projectId,
        messagingSenderId: senderId,
        authDomain: authDomain.isEmpty ? null : authDomain,
      ));
      final auth = FirebaseAuth.instanceFor(app: app);
      if (emulatorHost.isNotEmpty) {
        await auth.useAuthEmulator(emulatorHost, emulatorPort);
      }
      return FirebaseStudentAuthRepository(auth,
        googleAvailable: kIsWeb && enableGoogle && authDomain.isNotEmpty && emulatorHost.isEmpty);
    } on FirebaseException catch (error) {
      debugPrint('Student Firebase Auth initialization failed (${error.code}).');
      return const UnavailableStudentAuthRepository();
    }
  }

  StudentIdentity? _identity(User? user, {String? provider}) {
    final email = user?.email?.trim();
    if (user == null || email == null || email.isEmpty) return null;
    return StudentIdentity(uid: user.uid, email: email,
      provider: provider ?? (user.providerData.any((profile) => profile.providerId == 'google.com')
        ? 'google' : 'password'));
  }

  @override
  Future<StudentIdentity?> restoreSession() async =>
      _identity(await _auth.authStateChanges().first);

  Future<StudentIdentity> _authenticate(Future<UserCredential> Function() operation,
      {required String failure, required String provider}) async {
    try {
      final credential = await operation();
      final identity = _identity(credential.user, provider: provider);
      if (identity != null) return identity;
      await _auth.signOut();
      throw AuthenticationException(failure);
    } on FirebaseAuthException catch (error) {
      throw AuthenticationException(switch (error.code) {
        'network-request-failed' => 'Check your internet connection and try again.',
        'too-many-requests' => 'Too many attempts. Try again later.',
        'popup-closed-by-user' || 'cancelled-popup-request' => 'Google sign-in was cancelled.',
        'popup-blocked' => 'Allow pop-ups for this page and try again.',
        'weak-password' => 'Choose a stronger password.',
        _ => failure,
      });
    }
  }

  @override
  Future<StudentIdentity> signIn(String email, String password) => _authenticate(
      () => _auth.signInWithEmailAndPassword(email: email.trim(), password: password),
      failure: 'Check your email and password and try again.', provider: 'password');

  @override
  Future<StudentIdentity> register(String email, String password) => _authenticate(
      () => _auth.createUserWithEmailAndPassword(email: email.trim(), password: password),
      failure: 'Could not create your account. Check your details and try again.', provider: 'password');

  @override
  Future<StudentIdentity> signInWithGoogle() async {
    if (!googleAvailable) {
      throw const AuthenticationException('Google sign-in is not available yet.');
    }
    return _authenticate(() => _auth.signInWithPopup(GoogleAuthProvider()),
      failure: 'Google sign-in could not be completed. Try again.', provider: 'google');
  }

  @override
  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      if (error.code == 'user-not-found') return;
      throw const AuthenticationException('Could not request a reset right now. Try again.');
    }
  }

  @override
  Future<void> signOut() => _auth.signOut();
}
