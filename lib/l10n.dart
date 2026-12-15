import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// لغة التطبيق (عربي / إنجليزي). تُحفظ على مستوى الجهاز.
/// الاستخدام: L.t('نص عربي', 'English text')
class L extends ChangeNotifier {
  L._();
  static final L i = L._();

  String code = 'ar';

  static bool get en => i.code == 'en';
  static String t(String ar, String en) => i.code == 'en' ? en : ar;

  Locale get locale => Locale(code);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final c = p.getString('app_lang');
      if (c == 'ar' || c == 'en') code = c!;
    } catch (_) {}
  }

  Future<void> set(String c) async {
    if (c != 'ar' && c != 'en') return;
    code = c;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('app_lang', c);
    } catch (_) {}
  }
}
