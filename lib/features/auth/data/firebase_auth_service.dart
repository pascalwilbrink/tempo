import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const allowedEmail = 'pascal.wilbrink@gmail.com';

final firebaseAuthProvider = Provider<FirebaseAuth>((ref) {
  return FirebaseAuth.instance;
});

final authServiceProvider = Provider<FirebaseAuthService>((ref) {
  return FirebaseAuthService(ref.watch(firebaseAuthProvider));
});

final authStateProvider = StreamProvider<User?>((ref) {
  return ref.watch(firebaseAuthProvider).authStateChanges();
});

class FirebaseAuthService {
  FirebaseAuthService(this._auth);

  final FirebaseAuth _auth;

  bool get isAuthorized {
    final user = _auth.currentUser;

    return user != null &&
        user.email?.toLowerCase() == allowedEmail &&
        user.emailVerified;
  }

  Future<void> signInWithGoogle() async {
    final provider = GoogleAuthProvider()..addScope('email');

    final credential = kIsWeb
        ? await _auth.signInWithPopup(provider)
        : await _auth.signInWithProvider(provider);
    final user = credential.user;

    if (user == null ||
        user.email?.toLowerCase() != allowedEmail ||
        !user.emailVerified) {
      await _auth.signOut();
      throw FirebaseAuthException(
        code: 'unauthorized-user',
        message: 'This Google account is not authorized to use Tempo.',
      );
    }
  }

  Future<void> signOut() => _auth.signOut();
}
