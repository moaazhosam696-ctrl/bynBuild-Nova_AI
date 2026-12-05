import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'agent_page.dart';
import 'data.dart';
import 'pdf_maker.dart';
import 'settings_page.dart';
import 'update.dart';

class ChatPage extends StatefulWidget {
  final AppState st;
  const ChatPage(this.st, {super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _ctl = TextEditingController();
  final _scroll = ScrollController();
  final _picker = ImagePicker();
  final List<Att> _pending = [];
  StreamSubscription<String>? _sub;
  Chat? _chat;
  Msg? _reply;
  bool _busy = false;
  bool _web = false;
  String? _error;
  final Set<Msg> _genBusy = {};

  AppState get st => widget.st;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        final u = await checkUpdate();
        if (u != null && mounted) await showUpdateDialog(context, u);
      } catch (_) {}
    });
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ctl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _openSettings() {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => SettingsPage(st)));
  }

  void _send([String? preset]) {
    final text = (preset ?? _ctl.text).trim();
    if ((text.isEmpty && _pending.isEmpty) || _busy) return;
    if (!st.cfg.ready) {
      _openSettings();
      return;
    }
    if (_web) {
      if (_pending.isNotEmpty) {
        _snack('المرفقات غير مدعومة في وضع الويب. أزلها أو أوقف وضع الويب.');
        return;
      }
      _runAgent(text);
      return;
    }
    final chat = st.current;
    final atts = List<Att>.from(_pending);
    _pending.clear();
    chat.msgs.add(Msg('user', text, atts: atts));
    if (chat.msgs.length == 1) {
      final t = text.isNotEmpty ? text : atts.first.name;
      chat.title = t.length > 30 ? '${t.substring(0, 30)}…' : t;
    }
    final reply = Msg('assistant', '');
    chat.msgs.add(reply);
    _chat = chat;
    _reply = reply;
    _ctl.clear();
    setState(() {
      _busy = true;
      _error = null;
    });
    _scrollDown();
    final history = chat.msgs.sublist(0, chat.msgs.length - 1);
    _sub = chatStream(st.cfg, history, onNotice: _snack, withPdf: true).listen(
      (d) {
        reply.content += d;
        if (mounted) setState(() {});
        _scrollDown();
      },
      onError: (Object e) => _finish(e.toString()),
      onDone: () => _finish(),
      cancelOnError: true,
    );
  }

  Future<void> _runAgent(String text) async {
    final chat = st.current;
    final prev = chat.msgs.where((m) => m.content.trim().isNotEmpty).toList();
    final tail = prev.length > 6 ? prev.sublist(prev.length - 6) : prev;
    final ctx = tail
        .map((m) =>
            '${m.role == 'user' ? 'المستخدم' : 'المساعد'}: ${m.content.length > 400 ? m.content.substring(0, 400) : m.content}')
        .join('\n');
    chat.msgs.add(Msg('user', text));
    if (chat.msgs.length == 1) {
      chat.title = text.length > 30 ? '${text.substring(0, 30)}…' : text;
    }
    _ctl.clear();
    setState(() {
      _busy = true;
      _error = null;
    });
    _scrollDown();
    final r = await Navigator.of(context).push<AgentResult>(
      MaterialPageRoute(builder: (_) => AgentPage(st, text, context: ctx)),
    );
    chat.msgs.add(Msg('assistant', r?.text ?? 'أُوقفت المهمة قبل اكتمالها.'));
    if (mounted) setState(() => _busy = false);
    st.save();
    _scrollDown();
  }

  void _finish([String? err]) {
    _sub = null;
    final chat = _chat, reply = _reply;
    if (chat != null && reply != null && reply.content.isEmpty) {
      chat.msgs.remove(reply);
    }
    _chat = null;
    _reply = null;
    if (mounted) {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
    st.save();
    if (err == null && reply != null && reply.content.isNotEmpty) {
      unawaited(_autoPdf(reply));
    }
  }

  void _putGen(Msg m, int k, Att a) {
    while (m.atts.length <= k) {
      m.atts.add(Att('genpdf', '', ''));
    }
    m.atts[k] = a;
  }

  /// بعد اكتمال الرد: ينشئ كل ملفات PDF المطلوبة ويحمّلها تلقائيًا.
  Future<void> _autoPdf(Msg m) async {
    final segs = splitPdf(m.content, finalMode: true).where((s) => s.isPdf).toList();
    if (segs.isEmpty) return;
    if (mounted) setState(() => _genBusy.add(m));
    var saved = 0;
    for (var k = 0; k < segs.length; k++) {
      try {
        final a = await generatePdfAtt(segs[k]);
        _putGen(m, k, a);
        if ((a.text ?? '').isNotEmpty) saved++;
      } catch (e) {
        _putGen(m, k, Att('genpdf', '', ''));
        _snack('تعذّر إنشاء ملف PDF: $e');
      }
    }
    _genBusy.remove(m);
    if (mounted) setState(() {});
    st.save();
    if (saved > 0) {
      _snack(saved == 1
          ? 'تم إنشاء الملف وحفظه في التنزيلات'
          : 'تم إنشاء $saved ملفات وحفظها في التنزيلات');
    }
  }

  /// إنشاء ملف واحد يدويًا (إعادة المحاولة).
  Future<void> _genAt(Msg m, int k, PdfSeg s) async {
    if (_genBusy.contains(m)) return;
    setState(() => _genBusy.add(m));
    try {
      _putGen(m, k, await generatePdfAtt(s));
      st.save();
    } catch (e) {
      _snack('تعذّر إنشاء الملف: $e');
    }
    _genBusy.remove(m);
    if (mounted) setState(() {});
  }

  Widget _mdView(String data, ColorScheme cs) {
    return SizedBox(
      width: double.infinity,
      child: Directionality(
        textDirection: dirOf(data),
        child: MarkdownBody(
          data: data,
          selectable: true,
          styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
            p: const TextStyle(fontSize: 16, height: 1.6),
            code: TextStyle(
              fontFamily: 'monospace',
              fontSize: 14,
              backgroundColor: cs.surfaceContainerHighest,
            ),
            codeblockPadding: const EdgeInsets.all(12),
            codeblockDecoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            blockquotePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            blockquoteDecoration: BoxDecoration(
              color: cs.surfaceContainerHighest.withAlpha(120),
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _assistantBody(Msg m, bool streaming, ColorScheme cs) {
    final segs = splitPdf(m.content, finalMode: !streaming);
    final gens = m.atts.where((a) => a.kind == 'genpdf').toList();
    final out = <Widget>[];
    var k = 0;
    for (final s in segs) {
      if (!s.isPdf) {
        out.add(_mdView(s.text, cs));
        continue;
      }
      final idx = k++;
      final att = idx < gens.length ? gens[idx] : null;
      out.add(PdfCard(
        title: pdfTitle(s),
        att: att,
        busy: att == null && (streaming || _genBusy.contains(m)),
        onGenerate: () => _genAt(m, idx, s),
      ));
    }
    return out;
  }

  void _stop() {
    if (!_busy) return;
    _sub?.cancel();
    _finish();
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _attach(String kind) async {
    if (_pending.length >= 6) {
      _snack('الحد الأقصى 6 مرفقات في الرسالة.');
      return;
    }
    try {
      String? path;
      var name = '';
      if (kind == 'camera' || kind == 'gallery') {
        final x = await _picker.pickImage(
          source: kind == 'camera' ? ImageSource.camera : ImageSource.gallery,
          maxWidth: 1600,
          imageQuality: 85,
        );
        if (x == null) return;
        path = x.path;
        name = x.name;
      } else {
        final r = await FilePicker.platform.pickFiles(
          type: kind == 'audio' ? FileType.audio : FileType.custom,
          allowedExtensions: kind == 'audio'
              ? null
              : (kind == 'doc' ? ['pdf', 'zip', 'rar'] : textExts),
        );
        if (r == null || r.files.isEmpty || r.files.first.path == null) return;
        path = r.files.first.path;
        name = r.files.first.name;
      }
      final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
      if (kind == 'audio' &&
          st.cfg.sttModel.trim().isEmpty &&
          ext != 'mp3' &&
          ext != 'wav') {
        _snack('هذه الصيغة تحتاج "نموذج تفريغ الصوت" في الإعدادات (مثل whisper-1)، أو اختر ملف mp3 / wav.');
        return;
      }
      if (kind == 'doc' && ext == 'rar') {
        _snack('ملفات RAR لا يمكن قراءتها داخل التطبيق. حوّلها إلى ZIP ثم أرفقها.');
        return;
      }
      final k = switch (kind) {
        'audio' => 'audio',
        'text' => 'text',
        'doc' => ext == 'pdf' ? 'pdf' : 'zip',
        _ => 'image',
      };
      final att = await saveAtt(k, path!, name);
      if (mounted) setState(() => _pending.add(att));
    } on ApiError catch (e) {
      _snack(e.msg);
    } catch (_) {
      _snack('تعذّر إرفاق الملف.');
    }
  }

  void _attachSheet() {
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in const [
              ['camera', 'التقاط صورة', Icons.photo_camera_outlined],
              ['gallery', 'صورة من المعرض', Icons.image_outlined],
              ['text', 'ملف نصي أو برمجي', Icons.description_outlined],
              ['doc', 'PDF أو ZIP أو RAR', Icons.folder_zip_outlined],
              ['audio', 'ملف صوتي', Icons.audiotrack_outlined],
            ])
              ListTile(
                leading: Icon(o[2] as IconData),
                title: Text(o[1] as String),
                onTap: () {
                  Navigator.pop(c);
                  _attach(o[0] as String);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _viewImage(String path) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
        body: Center(child: InteractiveViewer(child: Image.file(File(path)))),
      ),
    ));
  }

  Widget _attView(Att a, {bool big = false}) {
    final cs = Theme.of(context).colorScheme;
    if (a.kind == 'image') {
      return GestureDetector(
        onTap: () => _viewImage(a.path),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.file(
            File(a.path),
            height: big ? 160 : 56,
            width: big ? null : 56,
            fit: BoxFit.cover,
            cacheWidth: 600,
            errorBuilder: (_, __, ___) => Container(
              height: big ? 80 : 56,
              width: big ? 80 : 56,
              color: cs.surfaceContainerHighest,
              child: const Icon(Icons.broken_image_outlined),
            ),
          ),
        ),
      );
    }
    return Container(
      height: big ? null : 56,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
              switch (a.kind) {
                'audio' => Icons.audiotrack_rounded,
                'pdf' => Icons.picture_as_pdf_outlined,
                'zip' => Icons.folder_zip_outlined,
                _ => Icons.description_outlined,
              },
              size: 18),
          const SizedBox(width: 6),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 120),
            child: Text(a.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.ltr),
          ),
        ],
      ),
    );
  }

  Widget _pendingBar() {
    final cs = Theme.of(context).colorScheme;
    return SizedBox(
      height: 70,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        itemCount: _pending.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final a = _pending[i];
          return Stack(
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(top: 10, end: 6),
                child: _attView(a),
              ),
              PositionedDirectional(
                top: 0,
                end: 0,
                child: InkWell(
                  onTap: () {
                    deleteAtt(a);
                    setState(() => _pending.removeAt(i));
                  },
                  child: CircleAvatar(
                    radius: 10,
                    backgroundColor: cs.inverseSurface,
                    child: Icon(Icons.close, size: 12, color: cs.onInverseSurface),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final chat = st.current;
        final cs = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(chat.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium),
                if (st.cfg.ready)
                  Text(st.cfg.isLocal ? st.cfg.local : st.cfg.model,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context)
                          .textTheme
                          .labelSmall
                          ?.copyWith(color: cs.onSurfaceVariant)),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'محادثة جديدة',
                icon: const Icon(Icons.add_comment_outlined),
                onPressed: () {
                  _stop();
                  st.newChat();
                },
              ),
              IconButton(
                tooltip: 'الإعدادات',
                icon: const Icon(Icons.tune_rounded),
                onPressed: _openSettings,
              ),
            ],
          ),
          drawer: _drawer(),
          body: Column(
            children: [
              Expanded(
                child: chat.msgs.isEmpty
                    ? _empty()
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        itemCount: chat.msgs.length,
                        itemBuilder: (_, i) =>
                            _msg(chat.msgs[i], _busy && i == chat.msgs.length - 1),
                      ),
              ),
              if (_error != null) _errorBar(),
              _input(),
            ],
          ),
        );
      },
    );
  }

  Widget _errorBar() {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
      decoration: BoxDecoration(
        color: cs.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(_error!, style: TextStyle(color: cs.onErrorContainer)),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.close, size: 18, color: cs.onErrorContainer),
            onPressed: () => setState(() => _error = null),
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    final cs = Theme.of(context).colorScheme;
    const prompts = [
      ['اشرح لي مفهومًا علميًا بشكل مبسّط', Icons.lightbulb_outline_rounded],
      ['ساعدني في كتابة بريد رسمي', Icons.mail_outline_rounded],
      ['اكتب لي دالة بلغة Python', Icons.code_rounded],
    ];
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.auto_awesome_rounded,
                    size: 34, color: cs.onPrimaryContainer),
              ),
              const SizedBox(height: 20),
              Text('كيف أساعدك اليوم؟',
                  style: Theme.of(context)
                      .textTheme
                      .headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: 24),
              if (!st.cfg.ready) ...[
                Text('حدّد عنوان الخادم واسم النموذج من الإعدادات للبدء.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: cs.onSurfaceVariant)),
                const SizedBox(height: 16),
                FilledButton.tonal(
                  onPressed: _openSettings,
                  child: const Text('فتح الإعدادات'),
                ),
              ] else
                for (final p in prompts)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: cs.surfaceContainerHighest.withAlpha(140),
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () => _send(p[0] as String),
                        child: Padding(
                          padding:
                              const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                          child: Row(
                            children: [
                              Icon(p[1] as IconData, size: 22, color: cs.primary),
                              const SizedBox(width: 12),
                              Expanded(child: Text(p[0] as String)),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _msg(Msg m, bool streaming) {
    final cs = Theme.of(context).colorScheme;
    final dir = dirOf(m.content);
    if (m.role == 'user') {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * .85),
          child: Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (m.atts.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [for (final a in m.atts) _attView(a, big: true)],
                  ),
                if (m.atts.isNotEmpty && m.content.isNotEmpty)
                  const SizedBox(height: 8),
                if (m.content.isNotEmpty)
                  SelectableText(
                    m.content,
                    textDirection: dir,
                    style: TextStyle(height: 1.5, color: cs.onPrimaryContainer),
                  ),
              ],
            ),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (m.content.isEmpty)
            const Padding(
              padding: EdgeInsets.all(6),
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.2),
              ),
            )
          else
            ..._assistantBody(m, streaming, cs),
          if (!streaming && m.content.isNotEmpty)
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              color: cs.onSurfaceVariant,
              tooltip: 'نسخ',
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: m.content));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('تم النسخ'),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _input() {
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_pending.isNotEmpty) _pendingBar(),
          Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SizedBox(
              height: 48,
              child: IconButton(
                tooltip: 'وضع الويب (تنفيذ مهام على المواقع)',
                isSelected: _web,
                icon: const Icon(Icons.public),
                selectedIcon: Icon(Icons.public, color: cs.primary),
                style: _web
                    ? IconButton.styleFrom(backgroundColor: cs.primaryContainer)
                    : null,
                onPressed: _busy ? null : () => setState(() => _web = !_web),
              ),
            ),
            SizedBox(
              height: 48,
              child: IconButton(
                tooltip: 'إرفاق',
                icon: const Icon(Icons.attach_file_rounded),
                onPressed: _busy ? null : _attachSheet,
              ),
            ),
            Expanded(
              child: TextField(
                controller: _ctl,
                minLines: 1,
                maxLines: 6,
                keyboardType: TextInputType.multiline,
                decoration: InputDecoration(
                  hintText: _web ? 'المهمة التي تريد تنفيذها على الويب...' : 'اكتب رسالتك...',
                  filled: true,
                  fillColor: cs.surfaceContainerHighest,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(color: cs.primary.withAlpha(110), width: 1.2),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filled(
              style: IconButton.styleFrom(
                fixedSize: const Size(48, 48),
                shape: const CircleBorder(),
              ),
              onPressed: () => _busy ? _stop() : _send(),
              icon: Icon(_busy ? Icons.stop_rounded : Icons.arrow_upward_rounded),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }

  Widget _drawer() {
    return Drawer(
      child: SafeArea(
        child: Column(
          children: [
            ListTile(
              title: Text('المحادثات', style: Theme.of(context).textTheme.titleLarge),
              trailing: IconButton(
                icon: const Icon(Icons.add),
                onPressed: () {
                  _stop();
                  st.newChat();
                  Navigator.pop(context);
                },
              ),
            ),
            if (st.acc != null)
              ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 16,
                  backgroundImage:
                      st.acc!.photo != null ? NetworkImage(st.acc!.photo!) : null,
                  child: st.acc!.photo == null ? const Icon(Icons.person, size: 18) : null,
                ),
                title: Text(st.acc!.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                subtitle: Text(st.acc!.email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: TextDirection.ltr),
              ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                itemCount: st.chats.length,
                itemBuilder: (_, i) {
                  final ch = st.chats[i];
                  return ListTile(
                    selected: i == st.cur,
                    selectedTileColor:
                        Theme.of(context).colorScheme.secondaryContainer.withAlpha(150),
                    contentPadding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                    title: Text(ch.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      _stop();
                      st.select(i);
                      Navigator.pop(context);
                    },
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () {
                        _stop();
                        st.remove(i);
                      },
                    ),
                  );
                },
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('الإعدادات'),
              onTap: () {
                Navigator.pop(context);
                _openSettings();
              },
            ),
          ],
        ),
      ),
    );
  }
}
