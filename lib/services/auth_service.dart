import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../models.dart';

final _auth = FirebaseAuth.instance;
final _db = FirebaseFirestore.instance;

class AuthService {
  static User? get user => _auth.currentUser;
  static String get uid => _auth.currentUser!.uid;
  static Stream<User?> get changes => _auth.authStateChanges();

  static Future<void> register(String name, String email, String password, String uni) async {
    final c = await _auth.createUserWithEmailAndPassword(email: email, password: password);
    await c.user!.updateDisplayName(name);
    await _db.collection('users').doc(c.user!.uid).set({
      'name': name, 'email': email, 'university': uni,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  static Future<void> login(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  static Future<void> logout() => _auth.signOut();

  static Future<void> reset(String email) => _auth.sendPasswordResetEmail(email: email);

  static Stream<AppUser?> profile() => _db.collection('users').doc(uid).snapshots().map((d) {
        final m = d.data();
        if (m == null) return null;
        return AppUser(d.id, m['name'] ?? '', m['email'] ?? '', m['university'] ?? '',
            banned: m['banned'] ?? false, isDemo: m['isDemo'] ?? false);
      });

  /// The admin is the account registered with [kAdminEmail]. Firebase allows each
  /// email only once, so after you register it nobody else can take it. The
  /// Firestore rules check the same email, so hiding buttons is only cosmetic.
  static Future<bool> isAdmin() async => (_auth.currentUser?.email ?? '').toLowerCase() == kAdminEmail;

  static Future<void> updateProfile(String name, String uni) async {
    await _auth.currentUser!.updateDisplayName(name);
    await _db.collection('users').doc(uid).update({'name': name, 'university': uni});
  }

  /// Friendly text for Firebase auth errors.
  static String message(Object e) {
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-credential':
        case 'wrong-password':
        case 'user-not-found':
          return 'Email or password is incorrect.';
        case 'email-already-in-use':
          return 'An account with this email already exists.';
        case 'weak-password':
          return 'Choose a password with at least 6 characters.';
        case 'invalid-email':
          return 'Enter a valid email address.';
        case 'network-request-failed':
          return 'No connection. Check your internet and try again.';
      }
      return '${e.code}: ${e.message}';
    }
    return 'Something went wrong. Try again.';
  }
}
