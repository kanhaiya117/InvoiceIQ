import 'package:firebase_auth/firebase_auth.dart';

import '../errors/app_exception.dart';

class FirebaseAuthService {
  FirebaseAuthService({FirebaseAuth? auth})
    : _auth = auth ?? FirebaseAuth.instance;

  final FirebaseAuth _auth;

  Stream<User?> get authStateChanges => _auth.authStateChanges();
  User? get currentUser => _auth.currentUser;

  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthException(_message(error.code));
    }
  }

  Future<void> register(String email, String password) async {
    try {
      await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );
    } on FirebaseAuthException catch (error) {
      throw AuthException(_message(error.code));
    }
  }

  Future<void> resetPassword(String email) async {
    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (error) {
      throw AuthException(_message(error.code));
    }
  }

  Future<void> signOut() => _auth.signOut();

  String _message(String code) => switch (code) {
    'invalid-credential' => 'Incorrect email or password.',
    'email-already-in-use' => 'An account already exists for this email.',
    'weak-password' => 'Please choose a stronger password.',
    'invalid-email' => 'Enter a valid email address.',
    'network-request-failed' => 'Check your internet connection and try again.',
    _ => 'Authentication failed. Please try again.',
  };
}
