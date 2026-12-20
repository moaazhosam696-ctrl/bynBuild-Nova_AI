import 'dart:convert';
import 'package:http/http.dart' as http;
import 'l10n.dart';
import 'update.dart';

/// رابط الـ Worker (يُضبط من متغيّر المستودع BACKEND_URL). فارغ = الميزة متوقفة.
const backendUrl = String.fromEnvironment('BACKEND_URL');

/// آخر حالة تسجيل (للتشخيص في الإعدادات).
String backendStatus = '';

/// يسجّل المستخدم/يحدّث آخر دخول في قاعدة البيانات. فشله لا يؤثر على التطبيق.
Future<void> registerUser(String accessToken) async {
  if (backendUrl.isEmpty) {
    backendStatus = L.t('غير مفعّلة: BACKEND_URL فارغ في هذا البناء', 'Disabled: BACKEND_URL is empty in this build');
    return;
  }
  if (accessToken.isEmpty) {
    backendStatus = L.t('لا يوجد رمز دخول من Google', 'No Google access token');
    return;
  }
  try {
    String ver = '';
    try {
      ver = await currentVersion();
    } catch (_) {}
    final r = await http
        .post(
          Uri.parse('${backendUrl.replaceAll(RegExp(r'/+$'), '')}/register'),
          headers: {'authorization': 'Bearer $accessToken', 'content-type': 'application/json'},
          body: jsonEncode({'version': ver, 'platform': 'android', 'lang': L.en ? 'en' : 'ar'}),
        )
        .timeout(const Duration(seconds: 15));
    backendStatus = r.statusCode == 200
        ? L.t('متصلة ✓ تم تسجيل حسابك', 'Connected ✓ your account is registered')
        : L.t('فشل التسجيل (رمز ${r.statusCode})', 'Registration failed (code ${r.statusCode})');
  } catch (e) {
    backendStatus = L.t('تعذّر الاتصال بالخادم', 'Could not reach the server');
  }
}
