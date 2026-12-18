import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';

class VoiceError implements Exception {
  final String msg;
  VoiceError(this.msg);
  @override
  String toString() => msg;
}

/// إدخال صوتي (مُعرّف الكلام في النظام) وقراءة الردود بصوت الجهاز (TTS).
class Voice extends ChangeNotifier {
  Voice._() {
    _ch.setMethodCallHandler((c) async {
      if (c.method == 'done') {
        speaking = null;
        notifyListeners();
      }
      return null;
    });
  }
  static final Voice i = Voice._();
  static const _ch = MethodChannel('voice');

  Object? speaking; // الرسالة التي تُقرأ الآن
  bool auto = false; // قراءة الردود تلقائيًا

  Future<void> load() async {
    try {
      auto = (await SharedPreferences.getInstance()).getBool('auto_tts') ?? false;
    } catch (_) {}
  }

  Future<void> setAuto(bool v) async {
    auto = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setBool('auto_tts', v);
    } catch (_) {}
  }

  /// يحذف رموز الماركداون والروابط والأكواد حتى لا تُنطق.
  static String clean(String t) {
    return t
        .replaceAll(RegExp(r'```[\s\S]*?```'), ' ')
        .replaceAll(RegExp(r'`[^`]*`'), ' ')
        .replaceAllMapped(RegExp(r'\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1) ?? '')
        .replaceAll(RegExp(r'https?://\S+'), ' ')
        .replaceAll(RegExp(r'^\s{0,3}#{1,6}\s*', multiLine: true), '')
        .replaceAll(RegExp(r'^\s*[-*+]\s+', multiLine: true), '')
        .replaceAll(RegExp(r'[*_~>|#]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _lang(String t) {
    final ar = RegExp(r'[\u0600-\u06FF]').allMatches(t).length;
    final en = RegExp(r'[A-Za-z]').allMatches(t).length;
    return ar >= en ? 'ar' : 'en';
  }

  /// يفتح نافذة التعرّف على الكلام ويعيد النص، أو null عند الإلغاء.
  Future<String?> listen() async {
    try {
      return await _ch.invokeMethod<String>('listen', {
        'lang': L.en ? 'en-US' : 'ar-EG',
        'prompt': L.t('تحدّث الآن', 'Speak now'),
      });
    } on PlatformException {
      throw VoiceError(L.t('خدمة التعرّف على الصوت غير متوفرة. ثبّت أو فعّل تطبيق Google.',
          'Speech recognition is not available. Install or enable the Google app.'));
    } on MissingPluginException {
      throw VoiceError(L.t('الميزة غير متوفرة في هذه النسخة.', 'Not available in this build.'));
    }
  }

  /// يقرأ النص بصوت الجهاز. يعيد رسالة خطأ أو null عند النجاح.
  Future<String?> speak(Object key, String text) async {
    final t = clean(text);
    if (t.isEmpty) return null;
    speaking = key;
    notifyListeners();
    String? err;
    try {
      final r = await _ch.invokeMethod<String>('speak', {'text': t, 'lang': _lang(t)});
      if (r != 'ok') {
        err = r == 'nolang'
            ? L.t('لا يتوفر صوت لهذه اللغة. ثبّت بياناتها من إعدادات "تحويل النص إلى كلام" في الهاتف.',
                'No voice for this language. Install its data in the phone\'s Text-to-speech settings.')
            : L.t('تعذّرت القراءة الصوتية.', 'Text-to-speech failed.');
      }
    } catch (_) {
      err = L.t('تعذّرت القراءة الصوتية.', 'Text-to-speech failed.');
    }
    if (err != null) {
      speaking = null;
      notifyListeners();
    }
    return err;
  }

  Future<void> stop() async {
    speaking = null;
    notifyListeners();
    try {
      await _ch.invokeMethod('stop');
    } catch (_) {}
  }
}
