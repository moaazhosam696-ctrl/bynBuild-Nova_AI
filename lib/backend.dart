import 'dart:convert';
import 'package:http/http.dart' as http;
import 'l10n.dart';
import 'update.dart';

/// رابط الـ Worker (يُضبط من متغيّر المستودع BACKEND_URL). فارغ = الميزة متوقفة.
const backendUrl = String.fromEnvironment('BACKEND_URL');

/// ينظّف الرابط: يضيف https:// إن غاب، ويحذف /admin والشرطات الزائدة.
String _base() {
  var u = backendUrl.trim();
  if (!RegExp(r'^https?://', caseSensitive: false).hasMatch(u)) u = 'https://$u';
  u = u.replaceAll(RegExp(r'/admin/?$'), '').replaceAll(RegExp(r'/+$'), '');
  return u;
}

/// آخر حالة تسجيل (للتشخيص في الإعدادات).
String backendStatus = '';

/// يسجّل المستخدم/يحدّث آخر دخول في قاعدة البيانات. فشله لا يؤثر على التطبيق.
Future<bool> registerUser(String accessToken) async {
  if (backendUrl.isEmpty) {
    backendStatus = L.t('غير مفعّلة: BACKEND_URL فارغ في هذا البناء', 'Disabled: BACKEND_URL is empty in this build');
    return false;
  }
  if (accessToken.isEmpty) {
    backendStatus = L.t('لا يوجد رمز دخول من Google', 'No Google access token');
    return false;
  }
  try {
    String ver = '';
    try {
      ver = await currentVersion();
    } catch (_) {}
    final r = await http
        .post(
          Uri.parse('${_base()}/register'),
          headers: {'authorization': 'Bearer $accessToken', 'content-type': 'application/json'},
          body: jsonEncode({'version': ver, 'platform': 'android', 'lang': L.en ? 'en' : 'ar'}),
        )
        .timeout(const Duration(seconds: 15));
    final ok = r.statusCode == 200;
    backendStatus = ok
        ? L.t('متصلة ✓ تم تسجيل حسابك', 'Connected ✓ your account is registered')
        : L.t('فشل التسجيل (رمز ${r.statusCode})', 'Registration failed (code ${r.statusCode})');
    return ok;
  } catch (e) {
    final d = '$e'.replaceAll(RegExp(r'\s+'), ' ');
    backendStatus = L.t('تعذّر الاتصال بالخادم', 'Could not reach the server') +
        ' — ${_base()} — ${d.length > 90 ? d.substring(0, 90) : d}';
    return false;
  }
}
