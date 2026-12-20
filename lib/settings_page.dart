import 'package:flutter/material.dart';
import 'auth.dart';
import 'data.dart';
import 'local.dart';
import 'device.dart';
import 'plugins.dart';
import 'update.dart';
import 'voice.dart';
import 'legal.dart';
import 'backend.dart';
import 'wa_section.dart';
import 'l10n.dart';
import 'glass.dart';

class SettingsPage extends StatefulWidget {
  final AppState st;
  const SettingsPage(this.st, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _url, _key, _kname, _model, _sys, _stt;
  late double _temp;
  List<String> _keys = [];
  List<String> _names = [];
  int _active = 0;
  String _local = '';
  int _eco = 0;
  bool _signing = false;
  bool _hide = true;
  bool _loading = false;
  bool _checking = false;
  String _ver = '';
  String? _urlErr, _modelErr;

  @override
  void initState() {
    super.initState();
    final c = widget.st.cfg;
    _url = TextEditingController(text: c.baseUrl)..addListener(() => setState(() {}));
    _key = TextEditingController();
    _kname = TextEditingController();
    _model = TextEditingController(text: c.model);
    _sys = TextEditingController(text: c.system);
    _stt = TextEditingController(text: c.sttModel);
    _temp = c.temp;
    _keys = List<String>.from(c.keys);
    _names = [for (var i = 0; i < c.keys.length; i++) c.nameOf(i)];
    _active = c.keyIdx;
    _local = c.local;
    _eco = c.eco;
    currentVersion().then((v) {
      if (mounted) setState(() => _ver = v);
    });
  }

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    _kname.dispose();
    _model.dispose();
    _sys.dispose();
    _stt.dispose();
    super.dispose();
  }

  Cfg _cfg() {
    final ks = List<String>.from(_keys);
    final pending = _key.text.trim();
    final ns = List<String>.from(_names);
    if (pending.isNotEmpty && !ks.contains(pending)) {
      ks.add(pending);
      ns.add(_kname.text.trim().isNotEmpty ? _kname.text.trim() : detectProvider(_url.text, pending));
    }
    return Cfg(
      baseUrl: _url.text.trim(),
      keys: ks,
      keyNames: ns,
      keyIdx: ks.isEmpty ? 0 : _active.clamp(0, ks.length - 1),
      model: _model.text.trim(),
      system: _sys.text.trim(),
      sttModel: _stt.text.trim(),
      local: _local,
      eco: _eco,
      temp: _temp,
    );
  }

  bool _colabBusy = false;

  Future<void> _connectColab() async {
    if (widget.st.acc == null) {
      _snack(L.t('سجّل الدخول بحساب Google أولًا (نفس حساب Colab).',
          'Sign in with Google first (the same account used in Colab).'));
      return;
    }
    setState(() => _colabBusy = true);
    try {
      final info = await colabConnect(t: L.t);
      if (!mounted) return;
      setState(() {
        _url.text = info.url;
        if (info.model.isNotEmpty) _model.text = info.model;
        _local = '';
      });
      _snack(L.t('تم الربط مع Colab. اضغط حفظ لاعتماده.', 'Connected to Colab. Press Save to apply.'));
    } catch (e) {
      _snack(L.t('فشل ربط Colab: $e', 'Colab connection failed: $e'));
    } finally {
      if (mounted) setState(() => _colabBusy = false);
    }
  }

  void _addKey() {
    final k = _key.text.trim();
    if (k.isEmpty) return;
    if (_keys.contains(k)) {
      _snack(L.t('هذا المفتاح مضاف مسبقًا.', 'This key was already added.'));
      return;
    }
    setState(() {
      _keys.add(k);
      _names.add(_kname.text.trim().isNotEmpty ? _kname.text.trim() : detectProvider(_url.text, k));
      _key.clear();
      _kname.clear();
    });
  }

  Future<void> _renameKey(int i) async {
    final c = TextEditingController(text: _names[i]);
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(L.t('اسم مزوّد المفتاح', 'Key provider name')),
        content: TextField(
          controller: c,
          autofocus: true,
          decoration: InputDecoration(hintText: detectProvider(_url.text, _keys[i])),
          onSubmitted: (x) => Navigator.pop(ctx, x),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(L.t('إلغاء', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(L.t('حفظ', 'Save'))),
        ],
      ),
    );
    c.dispose();
    if (v != null && mounted) {
      setState(() => _names[i] = v.trim().isNotEmpty ? v.trim() : detectProvider(_url.text, _keys[i]));
    }
  }

  void _removeKey(int i) {
    setState(() {
      _keys.removeAt(i);
      if (i < _names.length) _names.removeAt(i);
      if (_keys.isEmpty) {
        _active = 0;
      } else if (i < _active) {
        _active--;
      } else if (_active >= _keys.length) {
        _active = _keys.length - 1;
      }
    });
  }

  String _mask(String k) {
    if (!_hide) return k;
    return k.length <= 8 ? '••••••••' : '••••••••${k.substring(k.length - 4)}';
  }

  void _syncFromState() {
    final c = widget.st.cfg;
    setState(() {
      _url.text = c.baseUrl;
      _model.text = c.model;
      _sys.text = c.system;
      _stt.text = c.sttModel;
      _temp = c.temp;
      _keys = List<String>.from(c.keys);
      _names = [for (var i = 0; i < c.keys.length; i++) c.nameOf(i)];
      _active = c.keyIdx;
      _local = c.local;
      _eco = c.eco;
      _key.clear();
    });
  }

  Future<void> _signIn() async {
    setState(() => _signing = true);
    try {
      final a = await googleSignIn();
      if (a == null) return;
      await widget.st.setAccount(a);
      _syncFromState();
      _snack(L.t('تم تسجيل الدخول: ${a.email}', 'Signed in: ${a.email}'));
    } catch (e) {
      final m = '$e';
      _snack(m.contains('ApiException: 10') || m.contains('sign_in_failed')
          ? L.t('فشل تسجيل الدخول: تأكد من إعداد OAuth في Google Cloud (اسم الحزمة وبصمة SHA-1).', 'Sign-in failed: check the OAuth setup in Google Cloud (package name and SHA-1 fingerprint).')
          : L.t('فشل تسجيل الدخول: $m', 'Sign-in failed: $m'));
    } finally {
      if (mounted) setState(() => _signing = false);
    }
  }

  Future<void> _signOut() async {
    await googleSignOut();
    await widget.st.setAccount(null);
    _syncFromState();
    _snack(L.t('تم تسجيل الخروج.', 'Signed out.'));
  }

  Widget _accountCard() {
    final a = widget.st.acc;
    if (a == null) {
      return OutlinedButton.icon(
        onPressed: _signing ? null : _signIn,
        icon: _signing
            ? const SizedBox(
                width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.account_circle_outlined),
        label: Text(L.t('تسجيل الدخول بحساب Google', 'Sign in with Google')),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        leading: CircleAvatar(
          backgroundImage: a.photo != null ? NetworkImage(a.photo!) : null,
          child: a.photo == null ? const Icon(Icons.person) : null,
        ),
        title: Text(a.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(a.email, textDirection: TextDirection.ltr),
        trailing: TextButton(onPressed: _signOut, child: Text(L.t('خروج', 'Sign out'))),
      ),
    );
  }

  Widget _keysSection() {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(L.t('مفاتيح API (${_keys.length})', 'API keys (${_keys.length})'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 4),
        Text(
          L.t('اختر المفتاح النشط. عند انتهاء الحد أو الرصيد أو رفض المفتاح يتبدّل التطبيق تلقائيًا إلى التالي.', 'Choose the active key. When the limit or credit runs out, or a key is rejected, the app switches to the next one automatically.'),
          style: Theme.of(context)
              .textTheme
              .bodySmall
              ?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        for (var i = 0; i < _keys.length; i++)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(
              i == _active ? Icons.check_circle : Icons.radio_button_unchecked,
              color: i == _active ? cs.primary : null,
            ),
            title: Text('${i + 1}.  ${i < _names.length && _names[i].isNotEmpty ? _names[i] : '—'}',
                style: const TextStyle(fontWeight: FontWeight.w600), overflow: TextOverflow.ellipsis),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_mask(_keys[i]), textDirection: TextDirection.ltr, overflow: TextOverflow.ellipsis),
                if (i == _active) Text(L.t('النشط الآن', 'Active now')),
              ],
            ),
            onTap: () => setState(() => _active = i),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: L.t('تعديل اسم المزوّد', 'Edit provider name'),
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _renameKey(i),
                ),
                IconButton(
                  tooltip: L.t('حذف', 'Delete'),
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _removeKey(i),
                ),
              ],
            ),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _kname,
          decoration: InputDecoration(
            labelText: L.t('اسم المزوّد (اختياري)', 'Provider name (optional)'),
            hintText: detectProvider(_url.text, _key.text),
            helperText: L.t('إن تركته فارغًا يُستنتج تلقائيًا من المفتاح والرابط.', 'If empty, it is detected from the key and URL.'),
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.label_outline),
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _key,
          onChanged: (_) => setState(() {}),
          obscureText: _hide,
          textDirection: TextDirection.ltr,
          autocorrect: false,
          enableSuggestions: false,
          onSubmitted: (_) => _addKey(),
          decoration: InputDecoration(
            labelText: L.t('إضافة مفتاح API (اختياري للخوادم المحلية)', 'Add an API key (optional for local servers)'),
            border: const OutlineInputBorder(),
            prefixIcon: IconButton(
              tooltip: L.t('إضافة', 'Add'),
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _addKey,
            ),
            suffixIcon: IconButton(
              icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              onPressed: () => setState(() => _hide = !_hide),
            ),
          ),
        ),
      ],
    );
  }

  bool _validUrl(String s) {
    final u = Uri.tryParse(s);
    return u != null && (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty;
  }

  void _save() {
    final c = _cfg();
    if (c.isLocal) {
      widget.st.cfg = c;
      widget.st.save();
      Navigator.pop(context);
      return;
    }
    setState(() {
      _urlErr = _validUrl(c.baseUrl) ? null : L.t('أدخل عنوانًا صحيحًا يبدأ بـ http أو https', 'Enter a valid address starting with http or https');
      _modelErr = c.model.isEmpty ? L.t('أدخل اسم النموذج', 'Enter the model name') : null;
    });
    if (_urlErr != null || _modelErr != null) return;
    LocalRt.stop();
    widget.st.cfg = c;
    widget.st.save();
    Navigator.pop(context);
  }

  String _providerNote() {
    if (_local.isNotEmpty) return L.t('🆓 مجاني بالكامل: النموذج يعمل على جهازك بلا إنترنت.', '🆓 Completely free: the model runs on your device without internet.');
    final u = _url.text.trim();
    for (final e in presets.entries) {
      if (e.value == u) {
        final i = presetInfo[e.key];
        if (i != null) return '${i[0]} ${i[1]}';
      }
    }
    return L.t('مزوّد مخصّص: راجع أسعاره بنفسك.', 'Custom provider: check its pricing yourself.');
  }

  Future<void> _openLocal() async {
    final r = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => LocalPage(_local)));
    if (r != null && mounted) setState(() => _local = r);
  }

  Widget _ecoSection() {
    final info = [
      L.t('أداء كامل: سياق 4096، أعلى استهلاك للذاكرة.', 'Full performance: 4096 context, highest memory use.'),
      L.t('توفير: سياق 2048 وضغط ذاكرة السياق (Q8)، يوفّر ذاكرة بجودة شبه ثابتة.', 'Economy: 2048 context and context-cache compression (Q8); saves memory with nearly the same quality.'),
      L.t('أقصى توفير: سياق 1024 وضغط ذاكرة السياق (Q4) ودفعات صغيرة، لتشغيل نماذج أكبر على أجهزة ضعيفة (أبطأ وذاكرة محادثة أقصر).', 'Maximum saving: 1024 context, context-cache compression (Q4) and small batches, to run larger models on weak devices (slower, shorter chat memory).'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(L.t('وضع الذاكرة', 'Memory mode'), style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<int>(
            segments: [
              ButtonSegment(value: 0, label: Text(L.t('عادي', 'Normal'))),
              ButtonSegment(value: 1, label: Text(L.t('توفير', 'Economy'))),
              ButtonSegment(value: 2, label: Text(L.t('أقصى', 'Max'))),
            ],
            selected: {_eco},
            onSelectionChanged: (s) => setState(() => _eco = s.first),
          ),
        ),
        const SizedBox(height: 8),
        Text(info[_eco], style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ],
    );
  }

  Widget _localCard() => Card(
        child: ListTile(
          leading: const Icon(Icons.phone_android_rounded),
          title: Text(_local, textDirection: TextDirection.ltr),
          subtitle: Text(L.t('نموذج محلي يعمل على جهازك بدون إنترنت', 'A local model that runs on your device without internet')),
          trailing: TextButton(onPressed: _openLocal, child: Text(L.t('إدارة', 'Manage'))),
        ),
      );

  Future<void> _pickModel() async {
    if (!_validUrl(_url.text.trim())) {
      setState(() => _urlErr = L.t('أدخل عنوانًا صحيحًا يبدأ بـ http أو https', 'Enter a valid address starting with http or https'));
      return;
    }
    setState(() {
      _loading = true;
      _urlErr = null;
    });
    try {
      final list = await fetchModels(_cfg());
      if (!mounted) return;
      if (list.isEmpty) {
        _snack(L.t('لا توجد نماذج متاحة.', 'No models available.'));
        return;
      }
      final hasFree = list.any((e) => e.endsWith(':free'));
      var freeOnly = hasFree && _url.text.contains('openrouter');
      final picked = await glassSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (_) => StatefulBuilder(
          builder: (ctx, set) {
            final shown = freeOnly ? list.where((e) => e.endsWith(':free')).toList() : list;
            return SizedBox(
              height: MediaQuery.of(context).size.height * .6,
              child: Column(
                children: [
                  if (hasFree)
                    SwitchListTile(
                      title: Text(L.t('🆓 المجانية فقط (:free)', '🆓 Free only (:free)')),
                      value: freeOnly,
                      onChanged: (v) => set(() => freeOnly = v),
                    ),
                  Expanded(
                    child: ListView.builder(
                      itemCount: shown.length,
                      itemBuilder: (_, i) => ListTile(
                        title: Text(shown[i], textDirection: TextDirection.ltr),
                        onTap: () => Navigator.pop(context, shown[i]),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
      if (picked != null) setState(() => _model.text = picked);
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _checkUpdate() async {
    setState(() => _checking = true);
    try {
      final u = await checkUpdate();
      if (!mounted) return;
      if (u == null) {
        _snack(L.t('أنت تستخدم أحدث إصدار.', 'You are on the latest version.'));
      } else {
        await showUpdateDialog(context, u);
      }
    } catch (e) {
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  void _snack(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(s)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(L.t('الإعدادات', 'Settings'))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(L.t('اللغة', 'Language'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'ar', label: Text('العربية')),
              ButtonSegment(value: 'en', label: Text('English')),
            ],
            selected: {L.i.code},
            onSelectionChanged: (v) async {
              await L.i.set(v.first);
              if (mounted) setState(() {});
            },
          ),
          const SizedBox(height: 20),
          _accountCard(),
          const SizedBox(height: 20),
          Text(L.t('المزوّد', 'Provider'), style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in presets.entries)
                ChoiceChip(
                  label: Text('${presetInfo[e.key]?[0] ?? ''} ${e.key}'.trim()),
                  selected: _local.isEmpty && _url.text.trim() == e.value,
                  onSelected: (_) => setState(() {
                    _url.text = e.value;
                    _local = '';
                  }),
                ),
              ChoiceChip(
                avatar: const Icon(Icons.phone_android_rounded, size: 18),
                label: Text(L.t('🆓 محلي', '🆓 Local')),
                selected: _local.isNotEmpty,
                onSelected: (_) => _openLocal(),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(_providerNote(),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          if (_local.isEmpty) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _colabBusy ? null : _connectColab,
            icon: _colabBusy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.cloud_sync_outlined),
            label: Text(L.t('ربط نموذج Google Colab', 'Connect Google Colab model')),
          ),
          Text(
            L.t('شغّل دفتر Colab بنفس حساب Google المسجّل هنا، ثم اضغط الربط ليُملأ العنوان والنموذج تلقائيًا.',
                'Run the Colab notebook with the same Google account signed in here, then tap Connect to fill the address and model automatically.'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _url,
            keyboardType: TextInputType.url,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(
              labelText: L.t('عنوان الخادم (Base URL)', 'Server address (Base URL)'),
              border: const OutlineInputBorder(),
              errorText: _urlErr,
            ),
          ),
          const SizedBox(height: 16),
          _keysSection(),
          const SizedBox(height: 16),
          TextField(
            controller: _model,
            textDirection: TextDirection.ltr,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: L.t('النموذج', 'Model'),
              border: const OutlineInputBorder(),
              errorText: _modelErr,
              suffixIcon: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : IconButton(
                      tooltip: L.t('جلب قائمة النماذج', 'Fetch model list'),
                      icon: const Icon(Icons.list_rounded),
                      onPressed: _pickModel,
                    ),
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _stt,
            textDirection: TextDirection.ltr,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: L.t('نموذج تفريغ الصوت (اختياري)', 'Transcription model (optional)'),
              helperText:
                  L.t('مثل whisper-1 (OpenAI) أو whisper-large-v3 (Groq). إن تُرك فارغًا يُرسل الصوت كما هو (mp3 / wav) للنماذج التي تدعمه.', 'E.g. whisper-1 (OpenAI) or whisper-large-v3 (Groq). If left empty, audio is sent as-is (mp3 / wav) to models that support it.'),
              helperMaxLines: 3,
              border: OutlineInputBorder(),
            ),
          ),
          ] else ...[
            const SizedBox(height: 16),
            _localCard(),
            const SizedBox(height: 12),
            _ecoSection(),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _sys,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              labelText: L.t('تعليمات النظام (اختياري)', 'System instructions (optional)'),
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          Text(L.t('درجة الإبداع: ${_temp.toStringAsFixed(1)}', 'Creativity: ${_temp.toStringAsFixed(1)}'),
              style: Theme.of(context).textTheme.labelLarge),
          Slider(
            value: _temp,
            min: 0,
            max: 2,
            divisions: 20,
            label: _temp.toStringAsFixed(1),
            onChanged: (v) => setState(() => _temp = v),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: Text(L.t('حفظ', 'Save'))),
          const SizedBox(height: 24),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.extension_rounded),
            title: Text(L.t('الإضافات (Plugins)', 'Plugins')),
            subtitle: Text(L.t('ربط GitHub والاستضافات ليستخدمها الوكيل', 'Connect GitHub and hosting services for the agent to use')),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PluginsPage())),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.smartphone_rounded),
            title: Text(L.t('التحكم في الهاتف', 'Phone control')),
            subtitle: Text(L.t('السماح للمساعد بتعديل الملفات وفتح التطبيقات (بموافقتك)', 'Let the assistant edit files and open apps (with your approval)')),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const DevicePage())),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(L.t('قراءة الردود تلقائيًا', 'Read replies aloud automatically')),
            subtitle: Text(L.t('بصوت الجهاز بعد اكتمال كل رد. وزر الصوت تحت كل رد يعمل دائمًا.',
                'With the device voice after each reply. The speaker button under each reply always works.')),
            value: Voice.i.auto,
            onChanged: (v) async {
              await Voice.i.setAuto(v);
              if (mounted) setState(() {});
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(L.t('تحديث تلقائي في الخلفية', 'Auto-update in background')),
            subtitle: Text(L.t('يفحص وينزّل التحديث بصمت، ثم تضغط "تثبيت" فقط.',
                'Checks and downloads updates silently, then you just tap Install.')),
            value: AutoUpdater.i.enabled,
            onChanged: (v) async {
              await AutoUpdater.i.setEnabled(v);
              if (mounted) setState(() {});
            },
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(L.t('التحديثات', 'Updates')),
            subtitle: Text(L.t('الإصدار الحالي: $_ver', 'Current version: $_ver'), textDirection: TextDirection.ltr),
            trailing: _checking
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : OutlinedButton(onPressed: _checkUpdate, child: Text(L.t('تحقق', 'Check'))),
          ),
          const WaSection(),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.cloud_done_outlined),
            title: Text(L.t('قاعدة المستخدمين', 'Users database')),
            subtitle: Text(backendStatus.isEmpty
                ? (backendUrl.isEmpty
                    ? L.t('غير مفعّلة: BACKEND_URL فارغ في هذا البناء', 'Disabled: BACKEND_URL is empty in this build')
                    : L.t('لم تُسجَّل بعد. سجّل الدخول بحساب Google ثم اضغط تحديث.', 'Not registered yet. Sign in with Google then tap refresh.'))
                : backendStatus),
            trailing: IconButton(
              tooltip: L.t('تحديث', 'Refresh'),
              icon: const Icon(Icons.refresh),
              onPressed: () async {
                await registerUserSilently();
                if (mounted) setState(() {});
              },
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(L.t('سياسة الخصوصية', 'Privacy Policy')),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => openLegal(context, privacy: true),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.gavel_rounded),
            title: Text(L.t('شروط الاستخدام', 'Terms of Use')),
            trailing: const Icon(Icons.chevron_left_rounded),
            onTap: () => openLegal(context, privacy: false),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(copyrightLine,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
