import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'data.dart';
import 'l10n.dart';
import 'glass.dart';

const localPort = 8187;
const localBase = 'http://127.0.0.1:$localPort/v1';
const _ch = MethodChannel('wa');

class CatModel {
  final String nameAr, file, repo, size;
  final String? nameEn;
  const CatModel(this.nameAr, this.file, this.repo, this.size, [this.nameEn]);
  String get name => L.en ? (nameEn ?? nameAr) : nameAr;
  String get url => 'https://huggingface.co/$repo/resolve/main/$file';
}

const catalog = <CatModel>[
  CatModel('Qwen2.5 0.5B (سريع جدًا)', 'qwen2.5-0.5b-instruct-q4_k_m.gguf',
      'Qwen/Qwen2.5-0.5B-Instruct-GGUF', '≈ 0.4 GB', 'Qwen2.5 0.5B (very fast)'),
  CatModel('Qwen2.5 1.5B (متوازن)', 'qwen2.5-1.5b-instruct-q4_k_m.gguf',
      'Qwen/Qwen2.5-1.5B-Instruct-GGUF', '≈ 1.1 GB', 'Qwen2.5 1.5B (balanced)'),
  CatModel('Qwen2.5 3B (أذكى)', 'qwen2.5-3b-instruct-q4_k_m.gguf',
      'Qwen/Qwen2.5-3B-Instruct-GGUF', '≈ 2.1 GB', 'Qwen2.5 3B (smarter)'),
  CatModel('Llama 3.2 1B', 'Llama-3.2-1B-Instruct-Q4_K_M.gguf',
      'bartowski/Llama-3.2-1B-Instruct-GGUF', '≈ 0.8 GB'),
  CatModel('Llama 3.2 3B', 'Llama-3.2-3B-Instruct-Q4_K_M.gguf',
      'bartowski/Llama-3.2-3B-Instruct-GGUF', '≈ 2.0 GB'),
];

String fmtSize(int b) {
  if (b >= 1 << 30) return '${(b / (1 << 30)).toStringAsFixed(2)} GB';
  if (b >= 1 << 20) return '${(b / (1 << 20)).toStringAsFixed(0)} MB';
  return '${(b / 1024).toStringAsFixed(0)} KB';
}

/// تشغيل نموذج GGUF على الجهاز عبر llama-server (يُبنى داخل الـ workflow).
class LocalRt {
  static Process? _p;
  static String? _loaded;
  static int _loadedEco = 0;
  static String _log = '';
  static Future<void>? _starting;

  static Future<Directory> dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/models');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<List<File>> list() async {
    final d = await dir();
    final fs = <File>[
      for (final e in d.listSync())
        if (e is File && e.path.toLowerCase().endsWith('.gguf')) e,
    ];
    fs.sort((a, b) => a.path.compareTo(b.path));
    return fs;
  }

  static String nameOf(File f) => f.path.split('/').last;

  static bool loadedIs(String file) => _p != null && _loaded == file;

  static bool isRunning(String file, int eco) =>
      _p != null && _loaded == file && _loadedEco == eco;

  /// هل يدعم المعالج تعليمات dotprod؟ (وإلا يحدث SIGILL عند أول عملية حسابية)
  static Future<bool> _hasDotprod() async {
    try {
      final t = await File('/proc/cpuinfo').readAsString();
      return RegExp(r'\basimddp\b').hasMatch(t);
    } catch (_) {
      return false;
    }
  }

  static Future<String> _bin() async {
    var d = '';
    try {
      d = await _ch.invokeMethod<String>('nativeDir') ?? '';
    } catch (_) {}
    if (d.isNotEmpty && await _hasDotprod()) {
      final fast = File('$d/libllama_server_dp.so');
      if (await fast.exists()) return fast.path;
    }
    final f = File('$d/libllama_server.so');
    if (d.isEmpty || !await f.exists()) {
      throw ApiError(L.t('محرّك النماذج المحلية غير متوفر على هذا الجهاز (يتطلب معالج ARM 64-bit).', 'The local model engine is not available on this device (requires a 64-bit ARM processor).'));
    }
    return f.path;
  }

  static Future<bool> _healthy() async {
    try {
      final r = await http
          .get(Uri.parse('http://127.0.0.1:$localPort/health'))
          .timeout(const Duration(seconds: 2));
      return r.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  static Future<void> ensure(String file, int eco) {
    final s = _starting;
    if (s != null) return s.then((_) => ensure(file, eco));
    final f = _start(file, eco);
    _starting = f;
    return f.whenComplete(() => _starting = null);
  }

  /// تشغيل المحرّك بأولوية منخفضة (إن توفر nice) حتى لا يجمّد واجهة التطبيق والنظام.
  static Future<Process> _spawn(String bin, List<String> args) async {
    try {
      if (File('/system/bin/nice').existsSync() && File('/system/bin/sh').existsSync()) {
        return await Process.start(
            '/system/bin/sh', ['-c', 'exec nice -n 10 "\$0" "\$@"', bin, ...args]);
      }
    } catch (_) {}
    return Process.start(bin, args);
  }

  static Future<void> _start(String file, int eco) async {
    if (isRunning(file, eco) && await _healthy()) return;
    await stop();
    final path = '${(await dir()).path}/$file';
    if (!File(path).existsSync()) {
      throw ApiError(L.t('ملف النموذج غير موجود. حمّله من الإعدادات > محلي.', 'The model file was not found. Download it from Settings > Local.'));
    }
    final bin = await _bin();
    final threads = (Platform.numberOfProcessors ~/ 2).clamp(2, 4);
    _log = '';
    // وضع التوفير: سياق أصغر، دفعات أصغر، وضغط ذاكرة السياق (KV cache).
    final ecoArgs = switch (eco) {
      1 => ['-c', '2048', '-b', '256', '-ub', '128', '-fa', '-ctk', 'q8_0', '-ctv', 'q8_0', '--no-warmup'],
      2 => ['-c', '1024', '-b', '128', '-ub', '64', '-fa', '-ctk', 'q4_0', '-ctv', 'q4_0', '--no-warmup'],
      _ => ['-c', '4096', '-b', '256', '-ub', '256'],
    };
    final p = await _spawn(bin, [
      '-m', path,
      '--host', '127.0.0.1',
      '--port', '$localPort',
      '-t', '$threads',
      '-np', '1',
      ...ecoArgs,
    ]);
    _p = p;
    _loaded = file;
    _loadedEco = eco;
    var exited = false;
    void sink(List<int> d) {
      _log += const Utf8Decoder(allowMalformed: true).convert(d);
      if (_log.length > 3000) _log = _log.substring(_log.length - 3000);
    }

    p.stdout.listen(sink, onError: (_) {});
    p.stderr.listen(sink, onError: (_) {});
    var code = 0;
    unawaited(p.exitCode.then((c) {
      exited = true;
      code = c;
      if (identical(_p, p)) {
        _p = null;
        _loaded = null;
      }
    }));
    final end = DateTime.now().add(const Duration(minutes: 4));
    while (DateTime.now().isBefore(end)) {
      if (exited) {
        final tail = _log.trim().split('\n').reversed.take(4).toList().reversed.join('\n');
        final why = code == -4 || code == 132
            ? L.t('المعالج لا يدعم تعليمات المحرّك (SIGILL).', 'The processor doesn\'t support the engine\'s instructions (SIGILL).')
            : code == -9 || code == 137
                ? L.t('أُنهيت العملية بسبب نقص الذاكرة.', 'The process was killed because of low memory.')
                : L.t('قد يكون الملف غير صالح.', 'The file may be invalid.');
        throw ApiError(L.t('تعذّر تشغيل النموذج ($why رمز الخروج: $code)\n$tail', 'Could not run the model ($why exit code: $code)\n$tail'));
      }
      if (await _healthy()) return;
      await Future.delayed(const Duration(milliseconds: 600));
    }
    await stop();
    throw ApiError(L.t('انتهت مهلة تحميل النموذج في الذاكرة.', 'Loading the model into memory timed out.'));
  }

  static Future<String> binDir() async {
    try {
      return await _ch.invokeMethod<String>('nativeDir') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> stop() async {
    final p = _p;
    _p = null;
    _loaded = null;
    if (p == null) return;
    p.kill();
    try {
      await p.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      p.kill(ProcessSignal.sigkill);
    }
  }
}

/// مدير التنزيل (يدعم الاستئناف عبر ملف .part).
class Downloader extends ChangeNotifier {
  static final i = Downloader._();
  Downloader._();
  final Map<String, double> prog = {}; // 0..1 ، أو -1 إن كان الحجم مجهولًا
  final Map<String, String> err = {};
  final Map<String, http.Client> _cl = {};
  final Set<String> _cancelled = {};

  bool busy(String f) => _cl.containsKey(f);

  void cancel(String f) {
    _cancelled.add(f);
    _cl[f]?.close();
  }

  Future<void> start(String url, String file) async {
    if (busy(file)) return;
    final c = http.Client();
    _cl[file] = c;
    err.remove(file);
    prog[file] = 0;
    notifyListeners();
    final d = await LocalRt.dir();
    final part = File('${d.path}/$file.part');
    IOSink? out;
    try {
      var have = await part.exists() ? await part.length() : 0;
      final req = http.Request('GET', Uri.parse(url));
      if (have > 0) req.headers['Range'] = 'bytes=$have-';
      final res = await c.send(req).timeout(const Duration(seconds: 30));
      if (res.statusCode == 416) {
        have = -1; // الملف مكتمل مسبقًا
      } else if (res.statusCode == 401 || res.statusCode == 403) {
        throw ApiError(L.t('هذا النموذج يتطلب تسجيل دخول. اختر نموذجًا آخر أو حمّله يدويًا ثم استورده.', 'This model requires sign-in. Choose another model, or download it manually and import it.'));
      } else if (res.statusCode == 404) {
        throw ApiError(L.t('الرابط غير موجود (404).', 'The link was not found (404).'));
      } else if (res.statusCode != 200 && res.statusCode != 206) {
        throw ApiError(L.t('فشل التنزيل (${res.statusCode}).', 'Download failed (${res.statusCode}).'));
      }
      if (have >= 0) {
        final resume = res.statusCode == 206 && have > 0;
        if (!resume) have = 0;
        final total = res.contentLength == null ? -1 : have + res.contentLength!;
        out = part.openWrite(mode: resume ? FileMode.append : FileMode.write);
        var last = DateTime.now();
        await for (final chunk in res.stream) {
          out.add(chunk);
          have += chunk.length;
          if (DateTime.now().difference(last).inMilliseconds > 250) {
            last = DateTime.now();
            prog[file] = total > 0 ? have / total : -1;
            notifyListeners();
          }
        }
        await out.flush();
        await out.close();
        out = null;
      }
      final raf = await part.open();
      final magic = await raf.read(4);
      final size = await raf.length();
      await raf.close();
      if (size < 1 << 20 || String.fromCharCodes(magic) != 'GGUF') {
        await part.delete();
        throw ApiError(L.t('الملف المُنزَّل ليس نموذج GGUF صالحًا.', 'The downloaded file is not a valid GGUF model.'));
      }
      await part.rename('${d.path}/$file');
      prog.remove(file);
    } catch (e) {
      try {
        await out?.close();
      } catch (_) {}
      prog.remove(file);
      if (!_cancelled.remove(file)) {
        err[file] = e is ApiError
            ? e.msg
            : (e is SocketException || e is http.ClientException || e is TimeoutException)
                ? L.t('انقطع الاتصال. أعد المحاولة وسيُستأنف التنزيل.', 'The connection dropped. Try again and the download will resume.')
                : L.t('خطأ: $e', 'Error: $e');
      }
    } finally {
      _cl.remove(file)?.close();
      notifyListeners();
    }
  }
}

/// ضغط نموذج مثبّت إلى تكميم أقل (يوفّر ذاكرة ومساحة على حساب بعض الجودة).
class Compressor extends ChangeNotifier {
  static final i = Compressor._();
  Compressor._();
  String? file; // النموذج قيد الضغط
  double progress = 0;
  String? error;
  Process? _p;
  bool _cancel = false;

  bool get busy => file != null;

  void cancel() {
    _cancel = true;
    _p?.kill();
  }

  /// يرجع اسم الملف الناتج، أو null عند الإلغاء/الفشل (والخطأ في [error]).
  Future<String?> start(String src, String type) async {
    if (busy) return null;
    file = src;
    progress = 0;
    error = null;
    _cancel = false;
    notifyListeners();
    String? result;
    try {
      await LocalRt.stop();
      final d = await LocalRt.dir();
      final nd = await LocalRt.binDir();
      final bin = File('$nd/libllama_quantize.so');
      if (nd.isEmpty || !await bin.exists()) {
        throw ApiError(L.t('أداة الضغط غير متوفرة على هذا الجهاز.', 'The compression tool is not available on this device.'));
      }
      final base = src.replaceAll(RegExp(r'\.gguf$', caseSensitive: false), '');
      final outName = '$base-$type.gguf';
      final out = File('${d.path}/$outName');
      if (await out.exists()) throw ApiError(L.t('يوجد نموذج مضغوط بالاسم نفسه مسبقًا.', 'A compressed model with the same name already exists.'));
      final tmp = File('${out.path}.part');
      if (await tmp.exists()) await tmp.delete();
      final threads = (Platform.numberOfProcessors ~/ 2).clamp(2, 6);
      final p = await Process.start(
          bin.path, ['--allow-requantize', '${d.path}/$src', tmp.path, type, '$threads']);
      _p = p;
      var log = '';
      final re = RegExp(r'\[\s*(\d+)/\s*(\d+)\]');
      void onData(List<int> b) {
        final t = const Utf8Decoder(allowMalformed: true).convert(b);
        log += t;
        if (log.length > 3000) log = log.substring(log.length - 3000);
        final m = re.allMatches(t).lastOrNull;
        if (m != null) {
          final a = int.parse(m.group(1)!), n = int.parse(m.group(2)!);
          if (n > 0) {
            progress = a / n;
            notifyListeners();
          }
        }
      }

      p.stdout.listen(onData, onError: (_) {});
      p.stderr.listen(onData, onError: (_) {});
      final code = await p.exitCode;
      _p = null;
      if (_cancel) {
        if (await tmp.exists()) await tmp.delete();
        return null;
      }
      if (code != 0 || !await tmp.exists() || await tmp.length() < 1 << 20) {
        if (await tmp.exists()) await tmp.delete();
        final tail = log.trim().split('\n').reversed.take(3).toList().reversed.join('\n');
        throw ApiError(L.t('فشل ضغط النموذج (قد تكون المساحة أو الذاكرة غير كافية).\n$tail', 'Model compression failed (storage or memory may be insufficient).\n$tail'));
      }
      await tmp.rename(out.path);
      result = outName;
    } catch (e) {
      error = e is ApiError ? e.msg : L.t('خطأ: $e', 'Error: $e');
    } finally {
      file = null;
      _p = null;
      notifyListeners();
    }
    return result;
  }
}

String _fileFromUrl(String url) {
  final u = Uri.tryParse(url.trim());
  if (u == null || !(u.scheme == 'http' || u.scheme == 'https') || u.pathSegments.isEmpty) {
    return '';
  }
  final n = Uri.decodeComponent(u.pathSegments.last).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
  return n.toLowerCase().endsWith('.gguf') ? n : '';
}

class LocalPage extends StatefulWidget {
  final String selected;
  const LocalPage(this.selected, {super.key});
  @override
  State<LocalPage> createState() => _LocalPageState();
}

class _LocalPageState extends State<LocalPage> {
  final _dl = Downloader.i;
  final _cp = Compressor.i;
  final _url = TextEditingController();
  List<File> _files = [];
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _dl.addListener(_onDl);
    _cp.addListener(_onDl);
    _refresh();
  }

  @override
  void dispose() {
    _dl.removeListener(_onDl);
    _cp.removeListener(_onDl);
    _url.dispose();
    super.dispose();
  }

  void _onDl() {
    if (!mounted) return;
    _refresh();
  }

  Future<void> _refresh() async {
    final f = await LocalRt.list();
    if (mounted) setState(() => _files = f);
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  bool _has(String name) => _files.any((f) => LocalRt.nameOf(f) == name);

  Future<void> _delete(File f) async {
    final n = LocalRt.nameOf(f);
    final ok = await glassDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text(L.t('حذف النموذج', 'Delete model')),
        content: Text(n, textDirection: TextDirection.ltr),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(L.t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(L.t('حذف', 'Delete'))),
        ],
      ),
    );
    if (ok != true) return;
    if (LocalRt.loadedIs(n)) await LocalRt.stop();
    await f.delete();
    if (n == widget.selected && mounted) {
      Navigator.pop(context, '');
      return;
    }
    _refresh();
  }

  Future<void> _compress(File f) async {
    if (_cp.busy) {
      _snack(L.t('هناك عملية ضغط جارية.', 'A compression is already in progress.'));
      return;
    }
    final t = await glassSheet<String>(
      context: context,
      builder: (_) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            title: Text(L.t('ضغط النموذج لتوفير الذاكرة', 'Compress the model to save memory')),
            subtitle: Text(
                L.t('يُنشئ نسخة أصغر بجانب الأصلية. كلما صغر الحجم قلّت الجودة، ويستغرق الضغط عدة دقائق وقد يحتاج مساحة تخزين مساوية للحجم الأصلي.', 'Creates a smaller copy next to the original. The smaller it is, the lower the quality; compression takes several minutes and may need storage equal to the original size.')),
          ),
          ListTile(
            title: Text(L.t('Q3_K_S — أصغر بنحو 25%', 'Q3_K_S — about 25% smaller')),
            subtitle: Text(L.t('جودة مقبولة', 'Acceptable quality')),
            onTap: () => Navigator.pop(context, 'Q3_K_S'),
          ),
          ListTile(
            title: Text(L.t('Q2_K — أصغر بنحو 40%', 'Q2_K — about 40% smaller')),
            subtitle: Text(L.t('جودة أقل بوضوح، للحالات القصوى', 'Clearly lower quality, for extreme cases')),
            onTap: () => Navigator.pop(context, 'Q2_K'),
          ),
        ]),
      ),
    );
    if (t == null) return;
    final r = await _cp.start(LocalRt.nameOf(f), t);
    if (!mounted) return;
    if (r != null) {
      _snack(L.t('تم إنشاء: $r', 'Created: $r'));
    } else if (_cp.error != null) {
      _snack(_cp.error!);
    }
    _refresh();
  }

  void _fromUrl() {
    final f = _fileFromUrl(_url.text);
    if (f.isEmpty) {
      _snack(L.t('أدخل رابطًا مباشرًا ينتهي بـ .gguf', 'Enter a direct link ending in .gguf'));
      return;
    }
    _dl.start(_url.text.trim(), f);
    _url.clear();
  }

  Future<void> _import() async {
    setState(() => _importing = true);
    try {
      final r = await FilePicker.platform.pickFiles(type: FileType.any);
      final p = r?.files.single.path;
      if (p == null) return;
      final name = p.split('/').last.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      if (!name.toLowerCase().endsWith('.gguf')) {
        _snack(L.t('اختر ملفًا بصيغة .gguf', 'Choose a .gguf file'));
        return;
      }
      final d = await LocalRt.dir();
      await File(p).copy('${d.path}/$name');
      try {
        await File(p).delete(); // نسخة file_picker المؤقتة فقط
      } catch (_) {}
      _snack(L.t('تم استيراد النموذج.', 'Model imported.'));
      _refresh();
    } catch (e) {
      _snack(L.t('تعذّر الاستيراد: $e', 'Import failed: $e'));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Widget _dlTrailing(String file, String url) {
    if (_has(file)) return const Icon(Icons.check_circle, color: Colors.green);
    if (_dl.busy(file)) {
      final v = _dl.prog[file] ?? 0;
      return Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
          width: 28,
          height: 28,
          child: CircularProgressIndicator(strokeWidth: 3, value: v >= 0 ? v : null),
        ),
        IconButton(
          tooltip: L.t('إيقاف', 'Stop'),
          icon: const Icon(Icons.close),
          onPressed: () => _dl.cancel(file),
        ),
      ]);
    }
    return IconButton(
      tooltip: L.t('تحميل', 'Download'),
      icon: const Icon(Icons.download_rounded),
      onPressed: () => _dl.start(url, file),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final partial = _dl.prog.keys.where((k) => !_has(k) && !catalog.any((m) => m.file == k)).toList();
    return Scaffold(
      appBar: AppBar(title: Text(L.t('النماذج المحلية', 'Local models'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            L.t('تعمل النماذج على جهازك بدون إنترنت (نصوص فقط). يُنصح بالتحميل عبر Wi-Fi، وبهاتف ذاكرته 4 GB فأكثر للنماذج الصغيرة.', 'Models run on your device without internet (text only). Downloading over Wi-Fi is recommended, with a phone that has 4 GB of memory or more for the small models.'),
            style: TextStyle(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          Text(L.t('نماذجك', 'Your models'), style: Theme.of(context).textTheme.labelLarge),
          if (_files.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(L.t('لا توجد نماذج محمّلة بعد.', 'No models downloaded yet.')),
            ),
          for (final f in _files)
            Card(
              child: ListTile(
                leading: Icon(
                  LocalRt.nameOf(f) == widget.selected
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  color: cs.primary,
                ),
                title: Text(LocalRt.nameOf(f), textDirection: TextDirection.ltr),
                subtitle: Text(fmtSize(f.lengthSync())),
                onTap: () => Navigator.pop(context, LocalRt.nameOf(f)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  IconButton(
                    tooltip: L.t('ضغط', 'Compress'),
                    icon: const Icon(Icons.compress_rounded),
                    onPressed: () => _compress(f),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(f),
                  ),
                ]),
              ),
            ),
          if (_cp.busy)
            Card(
              child: ListTile(
                title: Text(L.t('جارٍ ضغط ${_cp.file}', 'Compressing ${_cp.file}'), textDirection: TextDirection.ltr),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: LinearProgressIndicator(value: _cp.progress > 0 ? _cp.progress : null),
                ),
                trailing: IconButton(
                  tooltip: L.t('إيقاف', 'Stop'),
                  icon: const Icon(Icons.close),
                  onPressed: _cp.cancel,
                ),
              ),
            ),
          const SizedBox(height: 16),
          Text(L.t('تحميل نموذج', 'Download a model'), style: Theme.of(context).textTheme.labelLarge),
          for (final m in catalog)
            Card(
              child: ListTile(
                title: Text(m.name),
                subtitle: _dl.err[m.file] != null
                    ? Text(_dl.err[m.file]!, style: TextStyle(color: cs.error))
                    : Text(_dl.busy(m.file) && (_dl.prog[m.file] ?? 0) > 0
                        ? '${((_dl.prog[m.file] ?? 0) * 100).toStringAsFixed(0)}%'
                        : m.size),
                trailing: _dlTrailing(m.file, m.url),
              ),
            ),
          for (final k in partial)
            Card(
              child: ListTile(
                title: Text(k, textDirection: TextDirection.ltr),
                subtitle: Text(_dl.prog[k]! >= 0 ? '${(_dl.prog[k]! * 100).toStringAsFixed(0)}%' : '...'),
                trailing: _dlTrailing(k, ''),
              ),
            ),
          const SizedBox(height: 16),
          TextField(
            controller: _url,
            textDirection: TextDirection.ltr,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: L.t('رابط نموذج GGUF مباشر', 'Direct GGUF model link'),
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(icon: const Icon(Icons.download_rounded), onPressed: _fromUrl),
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _importing ? null : _import,
            icon: const Icon(Icons.folder_open_rounded),
            label: Text(L.t('استيراد ملف .gguf من الجهاز', 'Import a .gguf file from the device')),
          ),
        ],
      ),
    );
  }
}
