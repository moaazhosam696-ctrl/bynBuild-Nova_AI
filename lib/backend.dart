import 'dart:convert';
import 'package:http/http.dart' as http;
import 'l10n.dart';
import 'update.dart';

/// رابط الـ Worker (يُضبط من متغيّر المستودع BACKEND_URL). فارغ = الميزة متوقفة.
const backendUrl = String.fromEnvironment('BACKEND_URL');

/// يسجّل المستخدم/يحدّث آخر دخول في قاعدة البيانات. فشله لا يؤثر على التطبيق.
Future<void> registerUser(String accessToken) async {
  if (backendUrl.isEmpty || accessToken.isEmpty) return;
  try {
    String ver = '';
    try {
      ver = await currentVersion();
    } catch (_) {}
    await http
        .post(
          Uri.parse('${backendUrl.replaceAll(RegExp(r'/+$'), '')}/register'),
          headers: {'authorization': 'Bearer $accessToken', 'content-type': 'application/json'},
          body: jsonEncode({'version': ver, 'platform': 'android', 'lang': L.en ? 'en' : 'ar'}),
        )
        .timeout(const Duration(seconds: 15));
  } catch (_) {}
}
