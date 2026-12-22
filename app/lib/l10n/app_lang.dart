// Lightweight localization: a language toggle + a t(en, bn) helper used at call sites.
// Keeps full-app Bangla coverage incremental and low-risk (no code generation).
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppLang { en, bn }

class LocaleController extends ChangeNotifier {
  static const _key = 'app_lang';
  AppLang _lang = AppLang.en;

  AppLang get lang => _lang;
  bool get isBn => _lang == AppLang.bn;

  Future<void> restore() async {
    final p = await SharedPreferences.getInstance();
    if (p.getString(_key) == 'bn') _lang = AppLang.bn;
    notifyListeners();
  }

  Future<void> set(AppLang l) async {
    _lang = l;
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, l == AppLang.bn ? 'bn' : 'en');
    notifyListeners();
  }

  /// Pick the string for the current language.
  String t(String en, String bn) => _lang == AppLang.bn ? bn : en;
}
