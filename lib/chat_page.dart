import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:image_picker/image_picker.dart';
import 'agent_page.dart';
import 'tools.dart';
import 'data.dart';
import 'glass.dart';
import 'themes.dart';
import 'pdf_maker.dart';
import 'settings_page.dart';
import 'update.dart';
import 'auth.dart';
import 'voice.dart';
import 'l10n.dart';

class ChatPage extends StatefulWidget {
  final AppState st;
  const ChatPage(this.st, {super.key});
  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final _ctl = TextEditingController();
  final _scroll = ScrollController();
  final _focus = FocusNode();
  final _picker = ImagePicker();
  final List<Att> _pending = [];
  StreamSubscription<String>? _sub;
  Timer? _tick;
  bool _dirty = false;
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
    AutoUpdater.i.addListener(_onUpd);
    AutoUpdater.i.start();
    if (st.acc != null) unawaited(registerUserSilently());
  }

  int? _promptedUpd;

  void _onUpd() {
    final a = AutoUpdater.i;
    final u = a.ready;
    final path = a.readyPath;
    if (!mounted || !a.enabled || u == null || path == null || _promptedUpd == u.build) return;
    _promptedUpd = u.build;
    showReadyUpdateDialog(context, u, path);
  }

  @override
  void dispose() {
    AutoUpdater.i.removeListener(_onUpd);
    _sub?.cancel();
    _tick?.cancel();
    _ctl.dispose();
    _scroll.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _suggest(String text, {bool attach = false}) {
    _ctl.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    _focus.requestFocus();
    if (attach) _attachSheet();
  }

  Widget _modelChip(ColorScheme cs) {
    final label = st.cfg.ready ? (st.cfg.isLocal ? st.cfg.local : st.cfg.model) : L.t('اختر نموذجًا', 'Choose a model');
    return Material(
      color: cs.surfaceContainerLow,
      shape: StadiumBorder(side: BorderSide(color: cs.outlineVariant)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: _openSettings,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 210),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.auto_awesome_rounded, size: 16, color: cs.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: st.cfg.ready ? TextDirection.ltr : null,
                    style: st.cfg.ready
                        ? TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: cs.primary)
                        : TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w600, color: cs.primary),
                  ),
                ),
                const SizedBox(width: 4),
                Icon(Icons.expand_more_rounded, size: 16, color: cs.primary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmTool(String msg) async {
    if (!mounted) return false;
    final r = await glassDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: Text(L.t('تأكيد إجراء', 'Confirm action')),
        content: SingleChildScrollView(child: Text(msg)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(L.t('رفض', 'Deny'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(L.t('سماح', 'Allow'))),
        ],
      ),
    );
    return r ?? false;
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
        _snack(L.t('المرفقات غير مدعومة في وضع الويب. أزلها أو أوقف وضع الويب.', 'Attachments are not supported in web mode. Remove them or turn off web mode.'));
        return;
      }
      _runAgent(text);
      return;
    }
    Voice.i.stop();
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
    _sub = chatWithTools(st.cfg, history,
            onNotice: _snack, withPdf: true, confirm: _confirmTool)
        .listen(
      (d) {
        reply.content += d;
        _dirty = true;
        // تحديث الواجهة كل ~100ms بدل كل كلمة، لتجنّب تجمّد الشاشة
        _tick ??= Timer(const Duration(milliseconds: 100), () {
          _tick = null;
          if (mounted && _dirty) {
            _dirty = false;
            setState(() {});
            _scrollDown();
          }
        });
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
    chat.msgs.add(Msg('assistant', r?.text ?? L.t('أُوقفت المهمة قبل اكتمالها.', 'The task was stopped before it finished.')));
    if (mounted) setState(() => _busy = false);
    st.save();
    _scrollDown();
  }

  void _finish([String? err]) {
    _sub = null;
    _tick?.cancel();
    _tick = null;
    _dirty = false;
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
      if (Voice.i.auto) unawaited(Voice.i.speak(reply, reply.content));
    }
  }

  bool _listening = false;

  Future<void> _listen() async {
    if (_listening) return;
    Voice.i.stop();
    setState(() => _listening = true);
    try {
      final t = await Voice.i.listen();
      if (t != null && t.trim().isNotEmpty && mounted) {
        final cur = _ctl.text.trimRight();
        final nt = cur.isEmpty ? t.trim() : '$cur ${t.trim()}';
        _ctl.value = TextEditingValue(text: nt, selection: TextSelection.collapsed(offset: nt.length));
        _focus.requestFocus();
      }
    } on VoiceError catch (e) {
      _snack(e.msg);
    } finally {
      if (mounted) setState(() => _listening = false);
    }
  }

  Widget _speakBtn(Msg m, ColorScheme cs) => ListenableBuilder(
        listenable: Voice.i,
        builder: (_, __) {
          final on = identical(Voice.i.speaking, m);
          return IconButton(
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            color: on ? cs.primary : cs.onSurfaceVariant,
            tooltip: on ? L.t('إيقاف القراءة', 'Stop reading') : L.t('قراءة بصوت عالٍ', 'Read aloud'),
            icon: Icon(on ? Icons.stop_circle_outlined : Icons.volume_up_rounded),
            onPressed: () async {
              if (on) {
                await Voice.i.stop();
              } else {
                final e = await Voice.i.speak(m, m.content);
                if (e != null) _snack(e);
              }
            },
          );
        },
      );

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
        _snack(L.t('تعذّر إنشاء ملف PDF: $e', 'Could not create the PDF: $e'));
      }
    }
    _genBusy.remove(m);
    if (mounted) setState(() {});
    st.save();
    if (saved > 0) {
      _snack(saved == 1
          ? L.t('تم إنشاء الملف وحفظه في التنزيلات', 'File created and saved to Downloads')
          : L.t('تم إنشاء $saved ملفات وحفظها في التنزيلات', 'Created $saved files and saved them to Downloads'));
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
      _snack(L.t('تعذّر إنشاء الملف: $e', 'Could not create the file: $e'));
    }
    _genBusy.remove(m);
    if (mounted) setState(() {});
  }

  Widget _mdView(String data, ColorScheme cs, {bool sel = true}) {
    return SizedBox(
      width: double.infinity,
      child: Directionality(
        textDirection: dirOf(data),
        child: MarkdownBody(
          data: data,
          selectable: sel,
          styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
            p: const TextStyle(fontSize: 16, height: 1.6),
            code: TextStyle(
              fontFamily: 'monospace',
              fontSize: 13.5,
              backgroundColor: cs.surfaceContainerHighest,
            ),
            codeblockPadding: const EdgeInsets.all(12),
            codeblockDecoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: cs.outlineVariant),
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
        out.add(_mdView(s.text, cs, sel: !streaming));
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
      _snack(L.t('الحد الأقصى 6 مرفقات في الرسالة.', 'Maximum 6 attachments per message.'));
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
        _snack(L.t('هذه الصيغة تحتاج "نموذج تفريغ الصوت" في الإعدادات (مثل whisper-1)، أو اختر ملف mp3 / wav.', 'This format needs a "transcription model" in Settings (e.g. whisper-1), or pick an mp3 / wav file.'));
        return;
      }
      if (kind == 'doc' && ext == 'rar') {
        _snack(L.t('ملفات RAR لا يمكن قراءتها داخل التطبيق. حوّلها إلى ZIP ثم أرفقها.', 'RAR files can\'t be read inside the app. Convert them to ZIP and attach again.'));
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
      _snack(L.t('تعذّر إرفاق الملف.', 'Could not attach the file.'));
    }
  }

  void _attachSheet() {
    glassSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final o in [
              ['camera', L.t('تصوير سؤال (قراءة وإجابة)', 'Photograph a question (read & answer)'), Icons.photo_camera_outlined],
              ['gallery', L.t('صورة من المعرض (قراءة وإجابة)', 'Image from gallery (read & answer)'), Icons.image_outlined],
              ['text', L.t('ملف نصي أو برمجي', 'Text or code file'), Icons.description_outlined],
              ['doc', L.t('PDF أو ZIP أو RAR', 'PDF, ZIP or RAR'), Icons.folder_zip_outlined],
              ['audio', L.t('ملف صوتي', 'Audio file'), Icons.audiotrack_outlined],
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
            centerTitle: true,
            leadingWidth: 60,
            leading: Builder(
              builder: (ctx) => Center(
                child: IconButton(
                  tooltip: L.t('سجل المحادثات', 'Chat history'),
                  style: IconButton.styleFrom(
                    backgroundColor: cs.surfaceContainerLow,
                    fixedSize: const Size(40, 40),
                  ),
                  icon: const Icon(Icons.menu_rounded, size: 20),
                  onPressed: () => Scaffold.of(ctx).openDrawer(),
                ),
              ),
            ),
            title: _modelChip(cs),
            actions: [
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: IconButton(
                  tooltip: L.t('محادثة جديدة', 'New chat'),
                  style: IconButton.styleFrom(
                    backgroundColor: cs.surfaceContainerLow,
                    fixedSize: const Size(40, 40),
                  ),
                  icon: const Icon(Icons.add_comment_outlined, size: 20),
                  onPressed: () {
                    _stop();
                    st.newChat();
                  },
                ),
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
    final tt = Theme.of(context).textTheme;
    final first = (st.acc?.name ?? '').trim().split(RegExp(r'\s+')).first;
    final greeting = first.isEmpty ? L.t('مرحباً، بمَ نبدأ اليوم؟', 'Hello, what shall we start with today?') : L.t('مرحباً $first، بمَ نبدأ اليوم؟', 'Hello $first, what shall we start with today?');
    final items = <List<Object>>[
      [
        Icons.picture_as_pdf_outlined,
        L.t('لخّص ملف PDF', 'Summarize a PDF'),
        L.t('استخرج أهم النتائج والقرارات من التقارير الطويلة في نقاط واضحة', 'Extract the key findings and decisions from long reports as clear points'),
        L.t('لخّص الملف المرفق في نقاط واضحة مع أبرز النتائج والقرارات.', 'Summarize the attached file as clear points with the main findings and decisions.'),
        true,
      ],
      [
        Icons.campaign_outlined,
        L.t('صياغة خطة إطلاق منتج', 'Draft a product launch plan'),
        L.t('اكتب رسائل تسويقية عربية متماسكة وجدول نشر للعملاء', 'Write coherent marketing messages and a publishing schedule for customers'),
        L.t('اكتب خطة إطلاق منتج تتضمن رسائل تسويقية عربية متماسكة وجدول نشر.', 'Write a product launch plan with coherent marketing messages and a publishing schedule.'),
        false,
      ],
      [
        Icons.checklist_rounded,
        L.t('استخرج المهام من اجتماع', 'Extract tasks from a meeting'),
        L.t('حوّل الملاحظات العشوائية إلى قائمة مهام مرتبة حسب الأولوية', 'Turn messy notes into a task list ordered by priority'),
        L.t('حوّل ملاحظات الاجتماع التالية إلى قائمة مهام مرتبة حسب الأولوية:\n', 'Turn the following meeting notes into a task list ordered by priority:\n'),
        false,
      ],
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: cs.secondaryContainer,
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.waving_hand_rounded, size: 16, color: cs.secondary),
                const SizedBox(width: 4),
                Text(L.t('مساعدك الذكي للمهام والمستندات', 'Your smart assistant for tasks and documents'),
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cs.onSecondaryContainer)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(greeting,
              style: tt.headlineMedium?.copyWith(fontWeight: FontWeight.w600, height: 1.4)),
          const SizedBox(height: 8),
          Text(L.t('اطرح سؤالاً مباشراً أو أرفق مستنداتك لتحليلها وصياغة ملخصات جاهزة.', 'Ask a direct question or attach your documents to analyze them and get ready-made summaries.'),
              style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 24),
          if (!st.cfg.ready) ...[
            Text(L.t('حدّد عنوان الخادم واسم النموذج من الإعدادات للبدء.', 'Set the server address and model name in Settings to get started.'),
                style: TextStyle(color: cs.onSurfaceVariant)),
            const SizedBox(height: 12),
            FilledButton.tonal(
              onPressed: _openSettings,
              child: Text(L.t('فتح الإعدادات', 'Open Settings')),
            ),
          ] else ...[
            Text(L.t('اقتراحات سريعة', 'Quick suggestions'),
                style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: cs.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: cs.outlineVariant),
                  ),
                  child: InkWell(
                    customBorder: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    onTap: () => _suggest(items[i][3] as String,
                        attach: items[i][4] as bool),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(items[i][0] as IconData,
                                  size: 20,
                                  color: i == 0 ? cs.secondary : cs.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(items[i][1] as String,
                                    style: tt.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w700)),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(items[i][2] as String,
                              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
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
              borderRadius: const BorderRadiusDirectional.only(
                topStart: Radius.circular(4),
                topEnd: Radius.circular(20),
                bottomStart: Radius.circular(20),
                bottomEnd: Radius.circular(20),
              ),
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
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(kGlassRadius),
          border: Border.all(color: cs.outlineVariant),
        ),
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
            Row(mainAxisSize: MainAxisSize.min, children: [
              _speakBtn(m, cs),
            IconButton(
              visualDensity: VisualDensity.compact,
              iconSize: 17,
              color: cs.onSurfaceVariant,
              tooltip: L.t('نسخ', 'Copy'),
              icon: const Icon(Icons.copy_rounded),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: m.content));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(L.t('تم النسخ', 'Copied')),
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
            ]),
        ],
      ),
      ),
    );
  }

  Widget _input() {
    final cs = Theme.of(context).colorScheme;
    Widget circle(String tip, IconData icon, VoidCallback? onTap,
        {bool on = false, Color? color}) {
      return IconButton(
        tooltip: tip,
        style: IconButton.styleFrom(
          backgroundColor: on ? cs.secondaryContainer : cs.surfaceContainerLow,
          fixedSize: const Size(40, 40),
        ),
        icon: Icon(icon, size: 20, color: color ?? cs.onSurfaceVariant),
        onPressed: onTap,
      );
    }

    return SafeArea(
      top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_pending.isNotEmpty) _pendingBar(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Glass(
              child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: _ctl,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 6,
                    keyboardType: TextInputType.multiline,
                    decoration: InputDecoration(
                      hintText: _web
                          ? L.t('المهمة التي تريد تنفيذها على الويب...', 'The task you want done on the web...')
                          : L.t('اكتب رسالتك أو أرفق مستنداً...', 'Type your message or attach a document...'),
                      isDense: true,
                      filled: false,
                      contentPadding:
                          const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      circle(L.t('إرفاق', 'Attach'), Icons.attach_file_rounded,
                          _busy ? null : _attachSheet),
                      const SizedBox(width: 4),
                      circle(
                        L.t('وضع الويب (تنفيذ مهام على المواقع)', 'Web mode (run tasks on websites)'),
                        Icons.public,
                        _busy ? null : () => setState(() => _web = !_web),
                        on: _web,
                        color: _web ? cs.secondary : null,
                      ),
                      const SizedBox(width: 4),
                      circle(
                        L.t('إدخال صوتي', 'Voice input'),
                        _listening ? Icons.mic_rounded : Icons.mic_none_rounded,
                        _busy ? null : _listen,
                        on: _listening,
                        color: _listening ? cs.secondary : null,
                      ),
                      const Spacer(),
                      IconButton.filled(
                        style: IconButton.styleFrom(
                          fixedSize: const Size(40, 40),
                          shape: const CircleBorder(),
                        ),
                        onPressed: () => _busy ? _stop() : _send(),
                        icon: Icon(
                            _busy ? Icons.stop_rounded : Icons.arrow_upward_rounded,
                            size: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            ),
            ),
          ],
        ),
    );
  }

  Widget _drawer() {
    return Drawer(
      child: Glass(
        radius: const BorderRadiusDirectional.horizontal(end: Radius.circular(kGlassRadius)),
        child: SafeArea(
        child: Column(
          children: [
            ListTile(
              title: Text(L.t('سجل المحادثات', 'Chat history'), style: Theme.of(context).textTheme.titleLarge),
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
                    title: Text(ch.title == 'محادثة جديدة' ? L.t('محادثة جديدة', 'New chat') : ch.title,
                        maxLines: 1, overflow: TextOverflow.ellipsis),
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
              leading: const Icon(Icons.palette_outlined),
              title: Text(L.t('الثيمات', 'Themes')),
              subtitle: Text(L.t('ألوان التطبيق ووضع العرض', 'App colors and display mode')),
              onTap: () {
                Navigator.pop(context);
                Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const ThemesPage()));
              },
            ),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: Text(L.t('الإعدادات', 'Settings')),
              onTap: () {
                Navigator.pop(context);
                _openSettings();
              },
            ),
          ],
        ),
      ),
      ),
    );
  }
}
