import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'linux.dart';

const _mark = '__CWD__';
final _ansi = RegExp(r'\x1B\[[0-9;?]*[A-Za-z]');
final _cwdRe = RegExp('$_mark([^\\n]*)');

/// طرفية لينكس (Alpine عبر proot) يمكن للمستخدم استخدامها مباشرة.
class LinuxPage extends StatefulWidget {
  const LinuxPage({super.key});
  @override
  State<LinuxPage> createState() => _LinuxPageState();
}

enum _S { checking, unavailable, missing, installing, ready }

class _LinuxPageState extends State<LinuxPage> {
  _S _s = _S.checking;
  String _err = '';
  String _before = '';
  String _cur = '';
  String _cwd = '/root';
  bool _busy = false;
  Process? _proc;
  final _ctl = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  final List<String> _hist = [];
  int _hi = 0;
  Timer? _tick;

  static const _chips = [
    'ls -la',
    'uname -a',
    'cat /etc/os-release',
    'apk update',
    'apk add python3',
    'apk add nodejs npm',
    'apk add git curl',
  ];

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _proc?.kill();
    _ctl.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    if (!await LinuxEnv.available()) {
      if (mounted) setState(() => _s = _S.unavailable);
      return;
    }
    final ok = await LinuxEnv.installed();
    if (!mounted) return;
    setState(() => _s = ok ? _S.ready : _S.missing);
    if (ok) _banner();
  }

  void _banner() {
    _before = 'Alpine Linux (aarch64) — يعمل داخل التطبيق عبر proot\n'
        'مثال: apk add python3   ثم   python3 --version\n'
        'ملاحظة: الأوامر التي تنتظر إدخالًا من لوحة المفاتيح غير مدعومة.\n';
  }

  Future<void> _install() async {
    setState(() {
      _s = _S.installing;
      _err = '';
      _before = '';
    });
    try {
      await LinuxEnv.install((m) {
        if (!mounted) return;
        setState(() => _before += '$m\n');
      });
      if (!mounted) return;
      setState(() {
        _s = _S.ready;
        _banner();
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _s = _S.missing;
        _err = '$e';
      });
    }
  }

  String get _prompt => 'root@alpine:${_cwd == '/root' ? '~' : _cwd}#';

  String _clean(String raw) {
    var t = raw.replaceAll(_ansi, '').replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    t = t.replaceAll(_cwdRe, '');
    for (var k = _mark.length - 1; k >= 1; k--) {
      if (t.endsWith(_mark.substring(0, k))) {
        t = t.substring(0, t.length - k);
        break;
      }
    }
    return t;
  }

  void _refresh() {
    if (_tick?.isActive ?? false) return;
    _tick = Timer(const Duration(milliseconds: 80), () {
      if (!mounted) return;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    });
  }

  Future<void> _run([String? text]) async {
    final cmd = (text ?? _ctl.text).trim();
    if (cmd.isEmpty || _busy) return;
    _ctl.clear();
    if (_hist.isEmpty || _hist.last != cmd) _hist.add(cmd);
    _hi = _hist.length;
    if (cmd == 'clear') {
      setState(() => _before = '');
      _focus.requestFocus();
      return;
    }
    _before += '$_prompt $cmd\n';
    _cur = '';
    setState(() => _busy = true);
    _focus.requestFocus();
    final q = _cwd.replaceAll("'", "'\\''");
    final script = "cd '$q' 2>/dev/null || cd /root\n$cmd\n__rc=\$?\necho \"$_mark\$(pwd)\"\nexit \$__rc";
    var timedOut = false;
    var code = -1;
    try {
      final p = await LinuxEnv.spawn(script, cwd: '/root');
      _proc = p;
      try {
        await p.stdin.close();
      } catch (_) {}
      void sink(String d) {
        _cur += d;
        if (_cur.length > 150000) _cur = _cur.substring(_cur.length - 100000);
        _refresh();
      }

      final s1 = const Utf8Decoder(allowMalformed: true).bind(p.stdout).listen(sink, onError: (_) {});
      final s2 = const Utf8Decoder(allowMalformed: true).bind(p.stderr).listen(sink, onError: (_) {});
      try {
        code = await p.exitCode.timeout(const Duration(seconds: 600));
      } on TimeoutException {
        timedOut = true;
        p.kill();
        await Future<void>.delayed(const Duration(seconds: 1));
        p.kill(ProcessSignal.sigkill);
      }
      await Future<void>.delayed(const Duration(milliseconds: 150));
      await s1.cancel();
      await s2.cancel();
    } catch (e) {
      _cur += '\nتعذّر تشغيل الأمر: $e';
    }
    final m = _cwdRe.allMatches(_cur.replaceAll('\r', '\n')).toList();
    if (m.isNotEmpty) {
      final c = m.last.group(1)?.trim() ?? '';
      if (c.startsWith('/')) _cwd = c;
    }
    var out = _clean(_cur).trimRight();
    if (out.isNotEmpty) out += '\n';
    if (timedOut) {
      out += '[انتهت المهلة (10 دقائق) وأُوقف الأمر]\n';
    } else if (code != 0) {
      out += '[رمز الخروج: $code]\n';
    }
    _before += out;
    if (_before.length > 60000) _before = _before.substring(_before.length - 50000);
    _cur = '';
    _proc = null;
    if (!mounted) return;
    setState(() => _busy = false);
    _refresh();
    _focus.requestFocus();
  }

  void _history(int d) {
    if (_hist.isEmpty) return;
    _hi = (_hi + d).clamp(0, _hist.length);
    _ctl.text = _hi >= _hist.length ? '' : _hist[_hi];
    _ctl.selection = TextSelection.collapsed(offset: _ctl.text.length);
  }

  Future<void> _reset() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف نظام لينكس؟'),
        content: const Text('سيُحذف النظام وكل ما ثُبّت أو حُفظ فيه، ويمكنك تثبيته من جديد بعدها.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('حذف')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await LinuxEnv.remove();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('تعذّر الحذف: $e')));
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _s = _S.missing;
      _before = '';
      _cwd = '/root';
      _err = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('لينكس'),
        actions: [
          if (_s == _S.ready) ...[
            IconButton(
              tooltip: 'مسح الشاشة',
              icon: const Icon(Icons.cleaning_services_outlined),
              onPressed: _busy ? null : () => setState(() => _before = ''),
            ),
            IconButton(
              tooltip: 'نسخ المخرجات',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: '$_before${_clean(_cur)}'));
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('تم النسخ')));
              },
            ),
            PopupMenuButton<String>(
              onSelected: (v) {
                if (v == 'reset' && !_busy) _reset();
              },
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'reset', child: Text('حذف وإعادة تثبيت النظام')),
              ],
            ),
          ],
        ],
      ),
      body: SafeArea(child: _body(cs)),
    );
  }

  Widget _body(ColorScheme cs) {
    switch (_s) {
      case _S.checking:
        return const Center(child: CircularProgressIndicator());
      case _S.unavailable:
        return _msg(cs, Icons.block_rounded,
            'بيئة لينكس غير متوفرة في هذا الإصدار.\nلم تُضمَّن ملفات proot أثناء البناء، أو أن الجهاز ليس arm64. أعد تشغيل الـ workflow وتأكد من نجاح خطوة جلب proot.');
      case _S.missing:
        return _msg(
          cs,
          Icons.terminal_rounded,
          'نظام Alpine Linux غير مثبّت بعد.\nسيُنزَّل حوالي 3 MB من الإنترنت ويُثبَّت داخل التطبيق، وهو نفسه الذي يستخدمه الوكيل.',
          extra: [
            if (_err.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(_err, textAlign: TextAlign.center, style: TextStyle(color: cs.error)),
              ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _install,
              icon: const Icon(Icons.download_rounded),
              label: const Text('تنزيل وتثبيت'),
            ),
          ],
        );
      case _S.installing:
        return Column(children: [
          const LinearProgressIndicator(),
          Expanded(child: _terminal(cs)),
        ]);
      case _S.ready:
        return Column(children: [
          Expanded(child: _terminal(cs)),
          SizedBox(
            height: 44,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              itemCount: _chips.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => ActionChip(
                label: Text(_chips[i],
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                onPressed: _busy
                    ? null
                    : () {
                        _ctl.text = _chips[i];
                        _ctl.selection = TextSelection.collapsed(offset: _ctl.text.length);
                        _focus.requestFocus();
                      },
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _ctl,
                  focusNode: _focus,
                  enabled: true,
                  readOnly: _busy,
                  textDirection: TextDirection.ltr,
                  autocorrect: false,
                  enableSuggestions: false,
                  textInputAction: TextInputAction.send,
                  keyboardType: TextInputType.visiblePassword,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
                  decoration: InputDecoration(
                    isDense: true,
                    prefixText: '\$ ',
                    hintText: _busy ? 'يعمل الأمر…' : 'اكتب أمرًا',
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  ),
                  onSubmitted: (_) => _run(),
                ),
              ),
              IconButton(
                tooltip: 'الأمر السابق',
                icon: const Icon(Icons.keyboard_arrow_up_rounded),
                onPressed: _busy ? null : () => _history(-1),
              ),
              IconButton(
                tooltip: 'الأمر التالي',
                icon: const Icon(Icons.keyboard_arrow_down_rounded),
                onPressed: _busy ? null : () => _history(1),
              ),
              _busy
                  ? IconButton.filledTonal(
                      tooltip: 'إيقاف',
                      icon: const Icon(Icons.stop_rounded),
                      onPressed: () => _proc?.kill(),
                    )
                  : IconButton.filled(
                      tooltip: 'تنفيذ',
                      icon: const Icon(Icons.play_arrow_rounded),
                      onPressed: _run,
                    ),
            ]),
          ),
        ]);
    }
  }

  Widget _terminal(ColorScheme cs) {
    final text = '$_before${_busy ? _clean(_cur) : ''}';
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: SingleChildScrollView(
        controller: _scroll,
        padding: const EdgeInsets.all(12),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: SelectableText(
            text,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 12.5,
              height: 1.35,
              color: cs.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _msg(ColorScheme cs, IconData icon, String text, {List<Widget> extra = const []}) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 44, color: cs.onSurfaceVariant),
          const SizedBox(height: 14),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
          ...extra,
        ]),
      ),
    );
  }
}
