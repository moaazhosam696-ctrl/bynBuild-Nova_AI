import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const textExts = [
  'txt', 'md', 'json', 'csv', 'xml', 'html', 'css', 'js', 'ts', 'py', 'dart',
  'kt', 'java', 'c', 'cpp', 'h', 'cs', 'go', 'rs', 'php', 'rb', 'sh', 'sql',
  'yaml', 'yml', 'toml', 'ini', 'log', 'tex',
];

class Att {
  String kind; // image | audio | text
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

/// مزوّد واحد: اسم + عنوان + مفتاح + نموذج
class Provider {
  String name;
  String baseUrl;
  String apiKey;
  String model;
  String sttModel;
  Provider({
    this.name = '',
    this.baseUrl = '',
    this.apiKey = '',
    this.model = '',
    this.sttModel = '',
  });
  bool get ready => baseUrl.trim().isNotEmpty && model.trim().isNotEmpty;
  Map<String, dynamic> toJson() => {
        'name': name,
        'baseUrl': baseUrl,
        'apiKey': apiKey,
        'model': model,
        'sttModel': sttModel,
      };
  factory Provider.fromJson(Map<String, dynamic> j) => Provider(
        name: (j['name'] as String?) ?? '',
        baseUrl: (j['baseUrl'] as String?) ?? '',
        apiKey: (j['apiKey'] as String?) ?? '',
        model: (j['model'] as String?) ?? '',
        sttModel: (j['sttModel'] as String?) ?? '',
      );
  Provider copy() => Provider(
        name: name,
        baseUrl: baseUrl,
        apiKey: apiKey,
        model: model,
        sttModel: sttModel,
      );
}

class Cfg {
  String system;
  double temp;
  List<Provider> providers;
  int activeProvider;
  Cfg({
    this.system = '',
    this.temp = 0.7,
    List<Provider>? providers,
    this.activeProvider = 0,
  }) : providers = providers ??
            [
              Provider(
                name: 'OpenRouter',
                baseUrl: 'https://openrouter.ai/api/v1',
              ),
            ];

  Provider get provider {
    if (providers.isEmpty) {
      providers.add(Provider(name: 'مزوّد جديد'));
    }
    if (activeProvider < 0 || activeProvider >= providers.length) {
      activeProvider = 0;
    }
    return providers[activeProvider];
  }

  bool get ready => provider.ready;

  Map<String, dynamic> toJson() => {
        'system': system,
        'temp': temp,
        'providers': providers.map((e) => e.toJson()).toList(),
        'activeProvider': activeProvider,
      };

  factory Cfg.fromJson(Map<String, dynamic> j) {
    final list = ((j['providers'] as List?) ?? [])
        .map((e) => Provider.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    // ترحيل الإعدادات القديمة (baseUrl/apiKey/model/sttModel كحقول مباشرة)
    if (list.isEmpty) {
      final oldUrl = (j['baseUrl'] as String?) ?? '';
      final oldKey = (j['apiKey'] as String?) ?? '';
      final oldModel = (j['model'] as String?) ?? '';
      final oldStt = (j['sttModel'] as String?) ?? '';
      list.add(Provider(
        name: oldUrl.isNotEmpty ? 'مزوّد مخصص' : 'OpenRouter',
        baseUrl: oldUrl.isNotEmpty ? oldUrl : 'https://openrouter.ai/api/v1',
        apiKey: oldKey,
        model: oldModel,
        sttModel: oldStt,
      ));
    }
    return Cfg(
      system: (j['system'] as String?) ?? '',
      temp: (j['temp'] as num?)?.toDouble() ?? 0.7,
      providers: list,
      activeProvider: (j['activeProvider'] as num?)?.toInt() ?? 0,
    );
  }
}

const presets = <String, String>{
  'OpenRouter': 'https://openrouter.ai/api/v1',
  'OpenAI': 'https://api.openai.com/v1',
  'Groq': 'https://api.groq.com/openai/v1',
  'Gemini': 'https://generativelanguage.googleapis.com/v1beta/openai',
  'DeepSeek': 'https://api.deepseek.com/v1',
  'Mistral': 'https://api.mistral.ai/v1',
  'Ollama': 'http://localhost:11434/v1',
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
        'حجم الملف كبير جدًا (الحد ${kind == 'text' ? '500 كيلوبايت' : '20 ميجابايت'}).');
  }
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/att');
  await dir.create(recursive: true);
  final id = DateTime.now().microsecondsSinceEpoch.toString();
  final dst = await src.copy('${dir.path}/$id${ext.isEmpty ? '' : '.$ext'}');
  return Att(kind, name, dst.path);
}

class AppState extends ChangeNotifier {
  Cfg cfg = Cfg();
  List<Chat> chats = [];
  int cur = 0;
  Chat get current => chats[cur];

  Chat _new() => Chat(DateTime.now().microsecondsSinceEpoch.toString());

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    try {
      final s = p.getString('cfg');
      if (s != null) cfg = Cfg.fromJson(jsonDecode(s) as Map<String, dynamic>);
      final c = p.getString('chats');
      if (c != null) {
        chats = (jsonDecode(c) as List)
            .map((e) => Chat.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {
      chats = [];
    }
    if (chats.isEmpty) chats.add(_new());
    cur = (p.getInt('cur') ?? 0).clamp(0, chats.length - 1);
  }

  Future<void> save() async {
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('cfg', jsonEncode(cfg.toJson()));
      await p.setString('chats', jsonEncode(chats.map((e) => e.toJson()).toList()));
      await p.setInt('cur', cur);
    } catch (_) {}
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
  ApiError(this.msg);
  @override
  String toString() => msg;
}

String _base(Provider c) {
  var b = c.baseUrl.trim();
  while (b.endsWith('/')) {
    b = b.substring(0, b.length - 1);
  }
  return b;
}

Map<String, String> _headers(Provider c) => {
      'Content-Type': 'application/json',
      if (c.apiKey.trim().isNotEmpty) 'Authorization': 'Bearer ${c.apiKey.trim()}',
    };

ApiError _wrap(Object e) {
  if (e is ApiError) return e;
  if (e is SocketException || e is http.ClientException) {
    return ApiError('تعذّر الاتصال. تحقق من الإنترنت أو من عنوان الخادم.');
  }
  if (e is TimeoutException) return ApiError('انتهت مهلة الاتصال بالخادم.');
  if (e is FormatException || e is ArgumentError) {
    return ApiError('عنوان الخادم غير صالح أو الاستجابة غير مفهومة.');
  }
  return ApiError('خطأ: $e');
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
    401 || 403 => 'مفتاح API غير صحيح أو لا يملك صلاحية.',
    404 => 'العنوان أو اسم النموذج غير صحيح.',
    429 => 'تم تجاوز حد الطلبات أو انتهى الرصيد.',
    _ => 'خطأ من الخادم ($code).',
  };
  return detail.isEmpty ? base : '$base\n$detail';
}

Future<String> _transcribe(Provider c, Att a) async {
  final req = http.MultipartRequest('POST', Uri.parse('${_base(c)}/audio/transcriptions'))
    ..fields['model'] = c.sttModel.trim();
  if (c.apiKey.trim().isNotEmpty) {
    req.headers['Authorization'] = 'Bearer ${c.apiKey.trim()}';
  }
  req.files.add(await http.MultipartFile.fromPath('file', a.path, filename: a.name));
  final res = await req.send().timeout(const Duration(seconds: 120));
  final body = await res.stream.bytesToString();
  if (res.statusCode != 200) throw ApiError(_httpErr(res.statusCode, body));
  final j = jsonDecode(body);
  final t = j is Map ? '${j['text'] ?? ''}'.trim() : '';
  if (t.isEmpty) throw ApiError('لم يُستخرج أي نص من الملف الصوتي.');
  return t;
}

Future<List<Map<String, dynamic>>> _build(Cfg c, List<Msg> history) async {
  final p = c.provider;
  final out = <Map<String, dynamic>>[
    if (c.system.trim().isNotEmpty) {'role': 'system', 'content': c.system.trim()},
  ];
  for (final m in history) {
    if (m.atts.isEmpty) {
      out.add({'role': m.role, 'content': m.content});
      continue;
    }
    final parts = <Map<String, dynamic>>[];
    var text = m.content;
    for (final a in m.atts) {
      final f = File(a.path);
      if (!await f.exists()) {
        text += '\n[مرفق غير متاح: ${a.name}]';
        continue;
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
        if (p.sttModel.trim().isNotEmpty) {
          a.text ??= await _transcribe(p, a);
          text += '\n\n[تفريغ صوتي: ${a.name}]\n${a.text}';
        } else if (a.ext == 'mp3' || a.ext == 'wav') {
          parts.add({
            'type': 'input_audio',
            'input_audio': {'data': base64Encode(await f.readAsBytes()), 'format': a.ext},
          });
        } else {
          throw ApiError('صيغة الصوت غير مدعومة. استخدم mp3 أو wav، أو حدّد نموذج تفريغ في الإعدادات.');
        }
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

Stream<String> chatStream(Cfg c, List<Msg> history) async* {
  final client = http.Client();
  final p = c.provider;
  try {
    final msgs = await _build(c, history);
    final req = http.Request('POST', Uri.parse('${_base(p)}/chat/completions'))
      ..headers.addAll(_headers(p))
      ..body = jsonEncode({
        'model': p.model.trim(),
        'messages': msgs,
        'temperature': c.temp,
        'stream': true,
      });
    final res = await client.send(req).timeout(const Duration(seconds: 90));
    if (res.statusCode != 200) {
      throw ApiError(_httpErr(res.statusCode, await res.stream.bytesToString()));
    }
    final lines = res.stream
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .timeout(const Duration(seconds: 90));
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
          if (t is String && t.isNotEmpty) yield t;
        }
      } on FormatException {
        continue;
      }
    }
  } catch (e) {
    throw _wrap(e);
  } finally {
    client.close();
  }
}

Future<List<String>> fetchModels(Provider p) async {
  try {
    final r = await http
        .get(Uri.parse('${_base(p)}/models'), headers: _headers(p))
        .timeout(const Duration(seconds: 20));
    if (r.statusCode != 200) throw ApiError(_httpErr(r.statusCode, r.body));
    final j = jsonDecode(utf8.decode(r.bodyBytes));
    final list = j is Map ? j['data'] : j;
    if (list is! List) throw ApiError('تعذّر قراءة قائمة النماذج.');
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
