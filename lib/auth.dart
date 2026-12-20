import 'dart:convert';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:http/http.dart' as http;
import 'backend.dart';
import 'data.dart';
import 'l10n.dart';

final _gsi = GoogleSignIn(scopes: const ['email']);

/// يفتح نافذة اختيار حساب جوجل. يرجع null إذا ألغى المستخدم.
Future<Account?> googleSignIn() async {
  final u = await _gsi.signIn();
  if (u == null) return null;
  _register(u);
  return Account(u.id, u.email, u.displayName ?? u.email, u.photoUrl);
}

/// تسجيل تلقائي صامت للبريد في قاعدة المستخدمين، مع إعادة المحاولة عند ضعف الشبكة.
Future<void> _register(GoogleSignInAccount u) async {
  for (final wait in const [0, 5, 20, 60]) {
    if (wait > 0) await Future.delayed(Duration(seconds: wait));
    try {
      final t = (await u.authentication).accessToken;
      if (t != null && await registerUser(t)) return;
    } catch (_) {}
  }
}

/// عند فتح التطبيق: يحدّث آخر دخول بصمت إن كان المستخدم مسجّلًا.
Future<void> registerUserSilently() async {
  if (backendUrl.isEmpty) {
    backendStatus = L.t('غير مفعّلة: BACKEND_URL فارغ في هذا البناء', 'Disabled: BACKEND_URL is empty in this build');
    return;
  }
  try {
    final u = _gsi.currentUser ?? await _gsi.signInSilently();
    if (u != null) await _register(u);
  } catch (_) {}
}

Future<void> googleSignOut() async {
  try {
    await _gsi.signOut();
  } catch (_) {}
}

// ---------------- Google Colab ----------------
// دفتر Colab (ملف colab_ai_chat_server.ipynb) يشغّل خادمًا متوافقًا مع OpenAI
// ويكتب رابطه العام في ملف ai_chat_colab.json داخل Drive لنفس الحساب.
// التطبيق يقرأ هذا الملف بصلاحية قراءة Drive (تُطلب عند الضغط على "ربط Colab" فقط).

const _driveScope = 'https://www.googleapis.com/auth/drive.readonly';
const colabFileName = 'ai_chat_colab.json';

class ColabInfo {
  final String url, model;
  ColabInfo(this.url, this.model);
}

class ColabError implements Exception {
  final String msg;
  ColabError(this.msg);
  @override
  String toString() => msg;
}

Future<ColabInfo> colabConnect({required String Function(String ar, String en) t}) async {
  GoogleSignInAccount? u = _gsi.currentUser;
  u ??= await _gsi.signInSilently();
  u ??= await _gsi.signIn();
  if (u == null) throw ColabError(t('لم يتم تسجيل الدخول.', 'Not signed in.'));
  final ok = await _gsi.requestScopes([_driveScope]);
  if (!ok) {
    throw ColabError(t('لم تُمنح صلاحية قراءة Drive.', 'Drive read permission was not granted.'));
  }
  final h = await u.authHeaders;
  final list = await http.get(
    Uri.https('www.googleapis.com', '/drive/v3/files', {
      'q': "name='$colabFileName' and trashed=false",
      'orderBy': 'modifiedTime desc',
      'pageSize': '1',
      'fields': 'files(id)',
    }),
    headers: h,
  ).timeout(const Duration(seconds: 20));
  if (list.statusCode != 200) {
    throw ColabError(t('تعذّر الوصول إلى Drive (${list.statusCode}). تأكد من تفعيل Google Drive API في مشروع OAuth.',
        'Could not reach Drive (${list.statusCode}). Make sure the Google Drive API is enabled in the OAuth project.'));
  }
  final files = (jsonDecode(list.body)['files'] as List?) ?? [];
  if (files.isEmpty) {
    throw ColabError(t('لم أجد الملف $colabFileName في Drive. شغّل دفتر Colab أولًا بنفس الحساب.',
        'Could not find $colabFileName in Drive. Run the Colab notebook first with the same account.'));
  }
  final id = files.first['id'];
  final r = await http.get(
    Uri.https('www.googleapis.com', '/drive/v3/files/$id', {'alt': 'media'}),
    headers: h,
  ).timeout(const Duration(seconds: 20));
  if (r.statusCode != 200) {
    throw ColabError(t('تعذّر قراءة الملف (${r.statusCode}).', 'Could not read the file (${r.statusCode}).'));
  }
  final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
  final url = '${j['url'] ?? ''}'.trim();
  if (!url.startsWith('http')) {
    throw ColabError(t('الملف لا يحتوي رابطًا صالحًا. أعد تشغيل الدفتر.', 'The file has no valid URL. Restart the notebook.'));
  }
  return ColabInfo(url, '${j['model'] ?? ''}'.trim());
}
