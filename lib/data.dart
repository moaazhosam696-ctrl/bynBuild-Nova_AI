import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart' as ar;
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'local.dart';
import 'pdf_maker.dart';
import 'l10n.dart';

const textExts = [
  'txt', 'md', 'json', 'csv', 'xml', 'html', 'css', 'js', 'ts', 'py', 'dart',
  'kt', 'java', 'c', 'cpp', 'h', 'cs', 'go', 'rs', 'php', 'rb', 'sh', 'sql',
  'yaml', 'yml', 'toml', 'ini', 'log', 'tex',
];

class Att {
  String kind; // image | audio | text | pdf | zip
  String name;
  String path;
  String? text; // audio transcript cache
  Att(this.kind, this.name, this.path, {this.text});
  String get ext => name.contains('.') ? name.split('.').last.toLowerCase() : '';
  Map<String, dynamic> toJson() =>
      {'kind': kind, 'name': name, 'path': path, 'text': text};
  factory Att.fromJson(Map<String, dynamic> j) => Att(
        j['kind'] as String,
        j['name'] as String,
        j['path'] as String,
        text: j['text'] as String?,
      );
}

class Msg {
  String role;
  String content;
  final List<Att> atts;
  Msg(this.role, this.content, {List<Att>? atts}) : atts = atts ?? [];
  Map<String, dynamic> toJson() => {
        'role': role,
        'content': content,
        if (atts.isNotEmpty) 'atts': atts.map((a) => a.toJson()).toList(),
      };
  factory Msg.fromJson(Map<String, dynamic> j) => Msg(
        j['role'] as String,
        j['content'] as String,
        atts: ((j['atts'] as List?) ?? [])
            .map((e) => Att.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class Chat {
  String id;
  String title;
  final List<Msg> msgs;
  Chat(this.id, {this.title = 'محادثة جديدة', List<Msg>? msgs})
      : msgs = msgs ?? [];
  Map<String, dynamic> toJson() =>
      {'id': id, 'title': title, 'msgs': msgs.map((e) => e.toJson()).toList()};
  factory Chat.fromJson(Map<String, dynamic> j) => Chat(
        j['id'] as String,
        title: j['title'] as String,
        msgs: (j['msgs'] as List)
            .map((e) => Msg.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class Cfg {
  String baseUrl, model, system, sttModel, local, vision;
  int eco;
  double temp;
  List<String> keys;
  List<String> keyNames; // اسم مزوّد كل مفتاح (بنفس ترتيب keys)
  int keyIdx;
  Cfg({
    this.baseUrl = 'https://openrouter.ai/api/v1',
    this.model = '',
    this.system = '',
    this.sttModel = '',
    this.local = '',
    this.vision = '',
    this.eco = 0,
    this.temp = 0.7,
    List<String>? keys,
    List<String>? keyNames,
    this.keyIdx = 0,
  })  : keys = keys ?? [],
        keyNames = keyNames ?? [];

  /// اسم مزوّد المفتاح رقم i: المحفوظ، وإلا يُستنتج من المفتاح والرابط.
  String nameOf(int i) {
    if (i < 0 || i >= keys.length) return '';
    final n = i < keyNames.length ? keyNames[i].trim() : '';
    return n.isNotEmpty ? n : detectProvider(baseUrl, keys[i]);
  }

  /// المفتاح النشط حاليًا (فارغ إن لم يُضف أي مفتاح).
  String get apiKey {
    if (keys.isEmpty) return '';
    return keys[keyIdx.clamp(0, keys.length - 1)].trim();
  }

  /// الانتقال للمفتاح التالي. يرجع false إن لم يوجد أكثر من مفتاح.
  bool rotate() {
    if (keys.length < 2) return false;
    keyIdx = (keyIdx + 1) % keys.length;
    return true;
  }

  bool get isLocal => local.trim().isNotEmpty;
  bool get ready => isLocal || (baseUrl.trim().isNotEmpty && model.trim().isNotEmpty);
  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'keys': keys,
        'keyNames': [for (var i = 0; i < keys.length; i++) nameOf(i)],
        'keyIdx': keyIdx,
        'model': model,
        'system': system,
        'sttModel': sttModel,
        'local': local,
        'vision': vision,
        'eco': eco,
        'temp': temp,
      };
  factory Cfg.fromJson(Map<String, dynamic> j) {
    final rawKeys = (j['keys'] as List?) ?? const [];
    final rawNames = (j['keyNames'] as List?) ?? const [];
    final ks = <String>[], ns = <String>[];
    for (var i = 0; i < rawKeys.length; i++) {
      final k = '${rawKeys[i]}'.trim();
      if (k.isEmpty) continue;
      ks.add(k);
      ns.add(i < rawNames.length ? '${rawNames[i]}'.trim() : '');
    }
    // ترحيل المفتاح الواحد القديم
    final old = ((j['apiKey'] as String?) ?? '').trim();
    if (ks.isEmpty && old.isNotEmpty) {
      ks.add(old);
      ns.add('');
    }
    return Cfg(
      baseUrl: (j['baseUrl'] as String?) ?? '',
      model: (j['model'] as String?) ?? '',
      system: (j['system'] as String?) ?? '',
      sttModel: (j['sttModel'] as String?) ?? '',
      local: (j['local'] as String?) ?? '',
      vision: (j['vision'] as String?) ?? '',
      eco: ((j['eco'] as int?) ?? 0).clamp(0, 2),
      temp: (j['temp'] as num?)?.toDouble() ?? 0.7,
      keys: ks,
      keyNames: ns,
      keyIdx: (j['keyIdx'] as int?) ?? 0,
    );
  }
}

/// يستنتج اسم المزوّد من شكل المفتاح، وإلا من رابط الخادم.
String detectProvider(String url, String key) {
  final k = key.trim();
  if (k.startsWith('sk-or-')) return 'OpenRouter';
  if (k.startsWith('gsk_')) return 'Groq';
  if (k.startsWith('AIza')) return 'Gemini';
  if (k.startsWith('csk-')) return 'Cerebras';
  if (k.startsWith('sk-ant-')) return 'Anthropic';
  if (k.startsWith('xai-')) return 'xAI';
  if (k.startsWith('nvapi-')) return 'NVIDIA';
  String norm(String x) => x.trim().toLowerCase().replaceAll(RegExp(r'/+$'), '');
  final u = norm(url);
  for (final e in presets.entries) {
    if (norm(e.value) == u) return e.key;
  }
  final host = Uri.tryParse(u)?.host ?? '';
  if (host.isNotEmpty) return host.replaceFirst(RegExp(r'^(api|www)\.'), '');
  return k.startsWith('sk-') ? 'OpenAI' : '';
}

const presets = <String, String>{
  'OpenRouter': 'https://openrouter.ai/api/v1',
  'OpenAI': 'https://api.openai.com/v1',
  'Groq': 'https://api.groq.com/openai/v1',
  'Gemini': 'https://generativelanguage.googleapis.com/v1beta/openai',
  'Cerebras': 'https://api.cerebras.ai/v1',
  'Numes': 'https://api.numes.ai/api/v1',
  'Arena': 'https://api.arena.ai/v1',
  'Ollama': 'http://localhost:11434/v1',
};

/// وسم كل مزوّد: مجاني / مدفوع، مع ملاحظة قصيرة.
Map<String, List<String>> get presetInfo => <String, List<String>>{
  'OpenRouter': ['🆓', L.t('مجاني مع النماذج المنتهية بـ :free (بحدود يومية). من زر القائمة اختر "المجانية فقط".', 'Free with models ending in :free (daily limits). From the menu button choose "Free only".')],
  'OpenAI': ['💲', L.t('مدفوع: يلزم رصيد في حسابك.', 'Paid: requires credit in your account.')],
  'Groq': ['🆓', L.t('طبقة مجانية بحدود طلبات. المفتاح مجاني من console.groq.com.', 'Free tier with request limits. Free key from console.groq.com.')],
  'Gemini': ['🆓', L.t('طبقة مجانية بحدود طلبات. المفتاح من Google AI Studio.', 'Free tier with request limits. Key from Google AI Studio.')],
  'Cerebras': ['🆓', L.t('طبقة مجانية بحدود يومية. المفتاح من cloud.cerebras.ai.', 'Free tier with daily limits. Key from cloud.cerebras.ai.')],
  'Numes': ['❔', L.t('غير معروف: راجع أسعار الخدمة قبل الاستخدام.', 'Unknown: check the service pricing before use.')],
  'Arena': ['❔', L.t('مفتاح من platform.arena.ai/dashboard/keys. يوفّر نماذج كثيرة بأسعارها بلا هامش ربح؛ راجع الأسعار والرصيد قبل الاستخدام.', 'Key from platform.arena.ai/dashboard/keys. Many models at provider prices with no markup; check pricing and credit before use.')],
  'Ollama': ['🆓', L.t('مجاني بالكامل: يعمل على جهازك أو شبكتك المحلية.', 'Completely free: runs on your device or local network.')],
};

TextDirection dirOf(String s) {
  for (final r in s.runes) {
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) {
      return TextDirection.ltr;
    }
    if ((r >= 0x0590 && r <= 0x08FF) ||
        (r >= 0xFB1D && r <= 0xFDFF) ||
        (r >= 0xFE70 && r <= 0xFEFF)) {
      return TextDirection.rtl;
    }
  }
  return TextDirection.rtl;
}

void deleteAtt(Att a) {
  try {
    File(a.path).deleteSync();
  } catch (_) {}
}

Future<Att> saveAtt(String kind, String srcPath, String name) async {
  final src = File(srcPath);
  final len = await src.length();
  final limit = kind == 'text' ? 500 * 1024 : 20 * 1024 * 1024;
  if (len > limit) {
    throw ApiError(
        L.t('حجم الملف كبير جدًا (الحد ${kind == 'text' ? '500 كيلوبايت' : '20 ميجابايت'}).',
            'The file is too large (limit ${kind == 'text' ? '500 KB' : '20 MB'}).'));
  }
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/att');
  await dir.create(recursive: true);
  final id = DateTime.now().microsecondsSinceEpoch.toString();
  final dst = await src.copy('${dir.path}/$id${ext.isEmpty ? '' : '.$ext'}');
  return Att(kind, name, dst.path);
}

class Account {
  final String id, email, name;
  final String? photo;
  Account(this.id, this.email, this.name, this.photo);
  Map<String, dynamic> toJson() =>
      {'id': id, 'email': email, 'name': name, 'photo': photo};
  factory Account.fromJson(Map<String, dynamic> j) => Account(
        '${j['id']}',
        '${j['email']}',
        '${j['name'] ?? ''}',
        j['photo'] as String?,
      );
}

class AppState extends ChangeNotifier {
  Cfg cfg = Cfg();
  List<Chat> chats = [];
  int cur = 0;
  Account? acc;
  bool skipped = false;
  Chat get current => chats[cur];

  Chat _new() => Chat(DateTime.now().microsecondsSinceEpoch.toString());

  // بيانات كل حساب (محادثات وإعدادات ومفاتيح) تُحفظ بمعزل عن غيره.
  String get _pfx => acc == null ? '' : '${acc!.id}:';

  void _read(SharedPreferences p) {
    cfg = Cfg();
    chats = [];
    try {
      final s = p.getString('${_pfx}cfg');
      if (s != null) cfg = Cfg.fromJson(jsonDecode(s) as Map<String, dynamic>);
      final c = p.getString('${_pfx}chats');
      if (c != null) {
        chats = (jsonDecode(c) as List)
            .map((e) => Chat.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {
      chats = [];
    }
    if (chats.isEmpty) chats.add(_new());
    cur = (p.getInt('${_pfx}cur') ?? 0).clamp(0, chats.length - 1);
  }

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final a = p.getString('acc');
      if (a != null) acc = Account.fromJson(jsonDecode(a) as Map<String, dynamic>);
    } catch (_) {
      acc = null;
    }
    skipped = p.getBool('skip') ?? false;
    _read(p);
  }

  Future<void> skipLogin() async {
    skipped = true;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setBool('skip', true);
    } catch (_) {}
  }

  Future<void> _persist(SharedPreferences p) async {
    await p.setString('${_pfx}cfg', jsonEncode(cfg.toJson()));
    await p.setString('${_pfx}chats', jsonEncode(chats.map((e) => e.toJson()).toList()));
    await p.setInt('${_pfx}cur', cur);
  }

  Future<void> save() async {
    notifyListeners();
    try {
      await _persist(await SharedPreferences.getInstance());
    } catch (_) {}
  }

  /// تسجيل الدخول (a != null) أو الخروج (a == null).
  Future<void> setAccount(Account? a) async {
    final p = await SharedPreferences.getInstance();
    await _persist(p); // احفظ بيانات الوضع الحالي أولًا
    acc = a;
    if (a == null) {
      await p.remove('acc');
      await p.setBool('skip', false);
      skipped = false;
      _read(p);
    } else {
      await p.setString('acc', jsonEncode(a.toJson()));
      if (p.getString('${_pfx}cfg') == null) {
        await _persist(p); // أول دخول: يتبنّى الحساب البيانات الحالية
      } else {
        _read(p);
      }
    }
    notifyListeners();
  }

  void newChat() {
    if (current.msgs.isEmpty) return;
    chats.insert(0, _new());
    cur = 0;
    save();
  }

  void select(int i) {
    cur = i;
    save();
  }

  void remove(int i) {
    final removed = chats.removeAt(i);
    for (final m in removed.msgs) {
      for (final a in m.atts) {
        deleteAtt(a);
      }
    }
    if (chats.isEmpty) {
      chats.add(_new());
      cur = 0;
    } else if (i < cur) {
      cur--;
    } else if (cur >= chats.length) {
      cur = chats.length - 1;
    }
    save();
  }
}

class ApiError implements Exception {
  final String msg;
  final int? code;
  ApiError(this.msg, {this.code});
  @override
  String toString() => msg;
}

String _base(Cfg c) {
  if (c.isLocal) return localBase;
  var b = c.baseUrl.trim();
  while (b.endsWith('/')) {
    b = b.substring(0, b.length - 1);
  }
  return b;
}

Map<String, String> _headers(Cfg c) => {
      'Content-Type': 'application/json',
      if (c.apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${c.apiKey.trim()}',
    };

ApiError _wrap(Object e) {
  if (e is ApiError) return e;
  if (e is SocketException || e is http.ClientException) {
    return ApiError(L.t('تعذّر الاتصال. تحقق من الإنترنت أو من عنوان الخادم.', 'Could not connect. Check your internet or the server address.'));
  }
  if (e is TimeoutException) return ApiError(L.t('انتهت مهلة الاتصال بالخادم.', 'The connection to the server timed out.'));
  if (e is FormatException || e is ArgumentError) {
    return ApiError(L.t('عنوان الخادم غير صالح أو الاستجابة غير مفهومة.', 'The server address is invalid or the response was not understood.'));
  }
  return ApiError(L.t('خطأ: $e', 'Error: $e'));
}

String _httpErr(int code, String body) {
  var detail = '';
  try {
    final j = jsonDecode(body);
    if (j is Map) {
      final e = j['error'];
      detail = e is Map ? '${e['message'] ?? ''}' : (e != null ? '$e' : '${j['message'] ?? ''}');
    }
  } catch (_) {}
  final base = switch (code) {
    401 || 403 => L.t('مفتاح API غير صحيح أو لا يملك صلاحية.', 'The API key is incorrect or lacks permission.'),
    402 => L.t('انتهى الرصيد.', 'Credit has run out.'),
    404 => L.t('العنوان أو اسم النموذج غير صحيح.', 'The address or model name is incorrect.'),
    429 => L.t('تم تجاوز حد الطلبات أو انتهى الرصيد.', 'Request limit exceeded or credit has run out.'),
    _ => L.t('خطأ من الخادم ($code).', 'Server error ($code).'),
  };
  return detail.isEmpty ? base : '$base\n$detail';
}

Future<String> _transcribe(Cfg c, Att a) async {
  final req = http.MultipartRequest('POST', Uri.parse('${_base(c)}/audio/transcriptions'))
    ..fields['model'] = c.sttModel.trim();
  if (c.apiKey.trim().isNotEmpty) {
    req.headers['Authorization'] = 'Bearer ${c.apiKey.trim()}';
  }
  req.files.add(await http.MultipartFile.fromPath('file', a.path, filename: a.name));
  final res = await req.send().timeout(const Duration(seconds: 120));
  final body = await res.stream.bytesToString();
  if (res.statusCode != 200) throw ApiError(_httpErr(res.statusCode, body), code: res.statusCode);
  final j = jsonDecode(body);
  final t = j is Map ? '${j['text'] ?? ''}'.trim() : '';
  if (t.isEmpty) throw ApiError(L.t('لم يُستخرج أي نص من الملف الصوتي.', 'No text was extracted from the audio file.'));
  return t;
}

const _maxPdfChars = 60000;
const _maxZipChars = 100000;

String _pdfText(Uint8List bytes) {
  final doc = sf.PdfDocument(inputBytes: bytes);
  try {
    final t = sf.PdfTextExtractor(doc).extractText().trim();
    return t.length > _maxPdfChars
        ? '${t.substring(0, _maxPdfChars)}\n[... تم اقتطاع باقي المحتوى]'
        : t;
  } finally {
    doc.dispose();
  }
}

String _zipText(Uint8List bytes) {
  final archive = ar.ZipDecoder().decodeBytes(bytes);
  final files = archive.files.where((f) => f.isFile).toList();
  final sb = StringBuffer('محتويات الأرشيف (${files.length} ملف):\n');
  for (final f in files.take(100)) {
    sb.writeln('- ${f.name}');
  }
  if (files.length > 100) sb.writeln('- ...');
  var used = 0;
  var n = 0;
  for (final f in files) {
    final ext = f.name.contains('.') ? f.name.split('.').last.toLowerCase() : '';
    if (!textExts.contains(ext) || f.size > 100 * 1024) continue;
    if (used >= _maxZipChars || n >= 40) break;
    final t = utf8.decode(f.content as List<int>, allowMalformed: true);
    sb.writeln('\n--- ${f.name} ---\n$t');
    used += t.length;
    n++;
  }
  final out = sb.toString();
  return out.length > _maxZipChars + 5000 ? out.substring(0, _maxZipChars + 5000) : out;
}

Future<List<Map<String, dynamic>>> _build(Cfg c, List<Msg> history,
    {bool withPdf = false}) async {
  final hasImg = _hasImage(history);
  final sys = [
    if (c.system.trim().isNotEmpty) c.system.trim(),
    if (withPdf) pdfHint,
    if (hasImg) imageHint,
    if (L.en)
      'The app language is English: reply in English unless the user writes in another language.',
  ].join('\n\n');
  final out = <Map<String, dynamic>>[
    if (sys.isNotEmpty) {'role': 'system', 'content': sys},
  ];
  for (final m in history) {
    // مرفقات المساعد (ملفات PDF المُنشأة) لا تُرسل للنموذج.
    if (m.atts.isEmpty || m.role == 'assistant') {
      out.add({'role': m.role, 'content': m.content});
      continue;
    }
    final parts = <Map<String, dynamic>>[];
    var text = m.content;
    if (text.trim().isEmpty && m.atts.any((a) => a.kind == 'image')) {
      text = 'اقرأ الصورة وأجب عن الأسئلة الموجودة فيها.';
    }
    for (final a in m.atts) {
      final f = File(a.path);
      if (!await f.exists()) {
        text += '\n[مرفق غير متاح: ${a.name}]';
        continue;
      }
      if (c.isLocal && (a.kind == 'image' || a.kind == 'audio')) {
        throw ApiError(a.kind == 'image'
            ? L.t('النماذج المحلية نصية فقط. لقراءة الصور حدّد "نموذج قراءة الصور" في الإعدادات (مثل gemini-2.0-flash).', 'Local models are text-only. To read images, set an "image reading model" in Settings (e.g. gemini-2.0-flash).')
            : L.t('النماذج المحلية نصية فقط، لا تدعم الصوت.', 'Local models are text-only and do not support audio.'));
      }
      if (a.kind == 'image') {
        final mime = switch (a.ext) {
          'png' => 'image/png',
          'webp' => 'image/webp',
          'gif' => 'image/gif',
          _ => 'image/jpeg',
        };
        parts.add({
          'type': 'image_url',
          'image_url': {'url': 'data:$mime;base64,${base64Encode(await f.readAsBytes())}'},
        });
      } else if (a.kind == 'audio') {
        if (c.sttModel.trim().isNotEmpty) {
          a.text ??= await _transcribe(c, a);
          text += '\n\n[تفريغ صوتي: ${a.name}]\n${a.text}';
        } else if (a.ext == 'mp3' || a.ext == 'wav') {
          parts.add({
            'type': 'input_audio',
            'input_audio': {'data': base64Encode(await f.readAsBytes()), 'format': a.ext},
          });
        } else {
          throw ApiError(L.t('صيغة الصوت غير مدعومة. استخدم mp3 أو wav، أو حدّد نموذج تفريغ في الإعدادات.', 'Unsupported audio format. Use mp3 or wav, or set a transcription model in Settings.'));
        }
      } else if (a.kind == 'pdf' || a.kind == 'zip') {
        try {
          a.text ??= await compute(
              a.kind == 'pdf' ? _pdfText : _zipText, await f.readAsBytes());
        } catch (_) {
          throw ApiError(L.t('تعذّر قراءة الملف "${a.name}" (قد يكون تالفًا أو مشفّرًا).', 'Could not read the file "${a.name}" (it may be corrupted or encrypted).'));
        }
        final t = a.text!;
        final label = a.kind == 'pdf' ? 'ملف PDF' : 'ملف ZIP';
        text += '\n\n[$label: ${a.name}]\n' +
            (t.isEmpty
                ? '[لم يُستخرج نص من الملف، قد يكون صورًا ممسوحة ضوئيًا]'
                : '```\n$t\n```');
      } else {
        final s = utf8.decode(await f.readAsBytes(), allowMalformed: true);
        text += '\n\n[ملف: ${a.name}]\n```\n$s\n```';
      }
    }
    text = text.trim();
    if (parts.isEmpty) {
      out.add({'role': m.role, 'content': text});
    } else {
      out.add({
        'role': m.role,
        'content': [
          if (text.isNotEmpty) {'type': 'text', 'text': text},
          ...parts,
        ],
      });
    }
  }
  return out;
}

// أخطاء تعني أن المفتاح الحالي منتهٍ أو مرفوض، فيُجرَّب المفتاح التالي.
bool _rotatable(int? code) =>
    code == 429 || code == 402 || code == 401 || code == 403;

const imageHint =
    'عند وجود صور: اقرأ كل نصوصها بدقة (بما فيها العربية والمعادلات والجداول والأرقام)، ثم أجب عن كل الأسئلة الموجودة فيها بالترتيب مع شرح مختصر لكل إجابة. '
    'في أسئلة الاختيار من متعدد اذكر الخيار الصحيح ثم سبب اختياره. إن كان جزء من الصورة غير واضح فاذكر ذلك صراحةً بدل التخمين. '
    'إن لم تكن في الصورة أسئلة فلخّص محتواها ثم أجب عن سؤال المستخدم إن وُجد.';

bool _hasImage(List<Msg> h) =>
    h.any((m) => m.role != 'assistant' && m.atts.any((a) => a.kind == 'image'));

/// عند وجود صور: يُستخدم "نموذج قراءة الصور" (إن حُدِّد) حتى لو كان النموذج الأساسي نصيًا أو محليًا.
Stream<String> chatStream(
  Cfg c,
  List<Msg> history, {
  void Function(String)? onNotice,
  bool withPdf = false,
}) async* {
  if (c.vision.trim().isNotEmpty && c.baseUrl.trim().isNotEmpty && _hasImage(history)) {
    final v = Cfg(
      baseUrl: c.baseUrl,
      model: c.vision.trim(),
      system: c.system,
      sttModel: c.sttModel,
      temp: c.temp,
      keys: c.keys,
      keyNames: c.keyNames,
      keyIdx: c.keyIdx,
    );
    try {
      yield* _chatStreamRaw(v, history, onNotice: onNotice, withPdf: withPdf);
    } finally {
      c.keyIdx = v.keyIdx;
    }
    return;
  }
  yield* _chatStreamRaw(c, history, onNotice: onNotice, withPdf: withPdf);
}

Stream<String> _chatStreamRaw(
  Cfg c,
  List<Msg> history, {
  void Function(String)? onNotice,
  bool withPdf = false,
}) async* {
  final client = http.Client();
  try {
    final msgs = await _build(c, history, withPdf: withPdf);
    if (c.isLocal) {
      if (!LocalRt.isRunning(c.local, c.eco)) {
        onNotice?.call(L.t('جارٍ تحميل النموذج في الذاكرة… قد يستغرق ذلك دقيقة.', 'Loading the model into memory… this may take a minute.'));
      }
      await LocalRt.ensure(c.local, c.eco);
    }
    final wait = c.isLocal ? const Duration(minutes: 10) : const Duration(seconds: 90);
    final tried = <int>{};
    while (true) {
      tried.add(c.keyIdx);
      var started = false;
      try {
        final req = http.Request('POST', Uri.parse('${_base(c)}/chat/completions'))
          ..headers.addAll(_headers(c))
          ..body = jsonEncode({
            'model': c.isLocal ? c.local : c.model.trim(),
            'messages': msgs,
            'temperature': c.isLocal ? (c.temp > 0.7 ? 0.7 : c.temp) : c.temp,
            'stream': true,
            // النماذج المحلية الصغيرة قد تدخل في تكرار لا ينتهي فتجمّد الواجهة
            if (c.isLocal) 'max_tokens': 1024,
            if (c.isLocal) 'repeat_penalty': 1.15,
            if (c.isLocal) 'top_k': c.eco > 0 ? 20 : 40,
            if (c.isLocal) 'top_p': 0.9,
          });
        final res = await client.send(req).timeout(wait);
        if (res.statusCode != 200) {
          throw ApiError(
            _httpErr(res.statusCode, await res.stream.bytesToString()),
            code: res.statusCode,
          );
        }
        final lines = res.stream
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .timeout(wait);
        await for (final line in lines) {
          if (!line.startsWith('data:')) continue;
          final d = line.substring(5).trim();
          if (d.isEmpty) continue;
          if (d == '[DONE]') return;
          try {
            final j = jsonDecode(d);
            final ch = j is Map ? j['choices'] : null;
            if (ch is List && ch.isNotEmpty) {
              final delta = ch[0]['delta'];
              final t = delta is Map ? delta['content'] : null;
              if (t is String && t.isNotEmpty) {
                started = true;
                yield t;
              }
            }
          } on FormatException {
            continue;
          }
        }
        return;
      } on ApiError catch (e) {
        if (started || !_rotatable(e.code) || c.keys.length < 2) rethrow;
        c.rotate();
        if (tried.contains(c.keyIdx)) {
          throw ApiError(L.t('جُرّبت كل المفاتيح (${c.keys.length}) ولم ينجح أي منها.\n${e.msg}', 'All keys (${c.keys.length}) were tried and none worked.\n${e.msg}'),
              code: e.code);
        }
        onNotice?.call(
            L.t('تعذّر المفتاح السابق، تم التبديل إلى المفتاح ${c.keyIdx + 1} من ${c.keys.length} (${c.nameOf(c.keyIdx)}).', 'The previous key failed; switched to key ${c.keyIdx + 1} of ${c.keys.length} (${c.nameOf(c.keyIdx)}).'));
      }
    }
  } catch (e) {
    throw _wrap(e);
  } finally {
    client.close();
  }
}

Future<List<String>> fetchModels(Cfg c) async {
  try {
    final r = await http
        .get(Uri.parse('${_base(c)}/models'), headers: _headers(c))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw ApiError(_httpErr(r.statusCode, r.body), code: r.statusCode);
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final list = j is Map ? j['data'] : j;
    if (list is! List) throw ApiError(L.t('تعذّر قراءة قائمة النماذج.', 'Could not read the model list.'));
    final ids = list
        .map((e) => e is Map ? '${e['id'] ?? e['name'] ?? ''}' : '$e')
        .where((s) => s.isNotEmpty)
        .toList()
      ..sort();
    return ids;
  } catch (e) {
    throw _wrap(e);
  }
}
