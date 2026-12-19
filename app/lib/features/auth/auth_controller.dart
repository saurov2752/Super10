// Auth state. MVP stub: email + display name held locally so the rest of the app
// can be built and navigated. Wired to the real backend (email + Google) in Step 6.
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppUser {
  final String email;
  final String name;
  const AppUser({required this.email, required this.name});
}

class AuthController extends ChangeNotifier {
  static const _kEmail = 'auth_email';
  static const _kName = 'auth_name';

  AppUser? _user;
  bool _ready = false;

  AppUser? get user => _user;
  bool get isSignedIn => _user != null;
  bool get ready => _ready;

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final email = prefs.getString(_kEmail);
    final name = prefs.getString(_kName);
    if (email != null && name != null) {
      _user = AppUser(email: email, name: name);
    }
    _ready = true;
    notifyListeners();
  }

  // TODO(step6): replace with backend auth. Never store passwords on device.
  Future<void> signIn({required String email, required String name}) async {
    _user = AppUser(email: email.trim(), name: name.trim());
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kEmail, _user!.email);
    await prefs.setString(_kName, _user!.name);
    notifyListeners();
  }

  // TODO(step6): Google sign-in via backend OAuth.
  Future<void> signInWithGoogle() async {
    await signIn(email: 'demo@cricpulse.live', name: 'Demo Scorer');
  }

  Future<void> signOut() async {
    _user = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kEmail);
    await prefs.remove(_kName);
    notifyListeners();
  }
}
