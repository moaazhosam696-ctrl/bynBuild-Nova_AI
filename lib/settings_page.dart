import 'package:flutter/material.dart';
import 'data.dart';
import 'update.dart';

class SettingsPage extends StatefulWidget {
  final AppState st;
  const SettingsPage(this.st, {super.key});
  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late Cfg _cfg;
  late TextEditingController _sys;
  late double _temp;
  bool _hideKey = true;
  bool _loading = false;
  bool _checking = false;
  String _ver = '';
  int _selectedProvider = 0;

  // Controllers للمزود المحدد
  late TextEditingController _name, _url, _key, _model, _stt;
  String? _urlErr, _modelErr;

  @override
  void initState() {
    super.initState();
    _cfg = widget.st.cfg;
    _sys = TextEditingController(text: _cfg.system);
    _temp = _cfg.temp;
    _selectedProvider = _cfg.activeProvider.clamp(0, _cfg.providers.length - 1);
    _initProviderControllers();
    currentVersion().then((v) {
      if (mounted) setState(() => _ver = v);
    });
  }

  void _initProviderControllers() {
    final p = _cfg.providers[_selectedProvider];
    _name = TextEditingController(text: p.name);
    _url = TextEditingController(text: p.baseUrl);
    _key = TextEditingController(text: p.apiKey);
    _model = TextEditingController(text: p.model);
    _stt = TextEditingController(text: p.sttModel);
    _urlErr = null;
    _modelErr = null;
  }

  void _disposeProviderControllers() {
    _name.dispose();
    _url.dispose();
    _key.dispose();
    _model.dispose();
    _stt.dispose();
  }

  @override
  void dispose() {
    _disposeProviderControllers();
    _sys.dispose();
    super.dispose();
  }

  void _selectProvider(int i) {
    // حفظ التعديلات الحالية قبل التبديل
    _saveCurrentProvider();
    setState(() {
      _selectedProvider = i;
      _cfg.activeProvider = i;
      _disposeProviderControllers();
      _initProviderControllers();
    });
  }

  void _saveCurrentProvider() {
    final p = _cfg.providers[_selectedProvider];
    p.name = _name.text.trim();
    p.baseUrl = _url.text.trim();
    p.apiKey = _key.text.trim();
    p.model = _model.text.trim();
    p.sttModel = _stt.text.trim();
  }

  void _addProvider() {
    _saveCurrentProvider();
    setState(() {
      _cfg.providers.add(Provider(name: 'مزوّد ${_cfg.providers.length + 1}'));
      _selectedProvider = _cfg.providers.length - 1;
      _cfg.activeProvider = _selectedProvider;
      _disposeProviderControllers();
      _initProviderControllers();
    });
  }

  void _removeProvider(int i) {
    if (_cfg.providers.length <= 1) {
      _snack('يجب أن يبقى مزوّد واحد على الأقل.');
      return;
    }
    setState(() {
      _cfg.providers.removeAt(i);
      if (_selectedProvider >= _cfg.providers.length) {
        _selectedProvider = _cfg.providers.length - 1;
      }
      _cfg.activeProvider = _selectedProvider.clamp(0, _cfg.providers.length - 1);
      _disposeProviderControllers();
      _initProviderControllers();
    });
  }

  bool _validUrl(String s) {
    final u = Uri.tryParse(s);
    return u != null && (u.scheme == 'http' || u.scheme == 'https') && u.host.isNotEmpty;
  }

  void _save() {
    _saveCurrentProvider();
    final p = _cfg.providers[_selectedProvider];
    setState(() {
      _urlErr = _validUrl(p.baseUrl) ? null : 'أدخل عنوانًا صحيحًا يبدأ بـ http أو https';
      _modelErr = p.model.isEmpty ? 'أدخل اسم النموذج' : null;
    });
    if (_urlErr != null || _modelErr != null) return;
    _cfg.system = _sys.text.trim();
    _cfg.temp = _temp;
    widget.st.cfg = _cfg;
    widget.st.save();
    Navigator.pop(context);
  }

  Future<void> _pickModel() async {
    _saveCurrentProvider();
    final p = _cfg.providers[_selectedProvider];
    if (!_validUrl(p.baseUrl)) {
      setState(() => _urlErr = 'أدخل عنوانًا صحيحًا يبدأ بـ http أو https');
      return;
    }
    setState(() {
      _loading = true;
      _urlErr = null;
    });
    try {
      final list = await fetchModels(p);
      if (!mounted) return;
      if (list.isEmpty) {
        _snack('لا توجد نماذج متاحة.');
        return;
      }
      final picked = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (_) => _ModelsSheet(models: list),
      );
      if (picked != null) {
        setState(() => _model.text = picked);
        _saveCurrentProvider();
      }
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
        _snack('أنت تستخدم أحدث إصدار.');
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
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('الإعدادات'),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 20),
              ),
              child: const Text('حفظ'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ─── قسم المزودين ───
          _SectionHeader(
            icon: Icons.dns_rounded,
            title: 'مزودو الخدمة',
            subtitle: 'أضف أكثر من مزود وبدّل بينهم بسهولة',
            color: cs.primary,
          ),
          const SizedBox(height: 12),

          // شريط اختيار المزود
          SizedBox(
            height: 46,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _cfg.providers.length + 1,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                if (i == _cfg.providers.length) {
                  // زر إضافة مزود
                  return ActionChip(
                    avatar: Icon(Icons.add_rounded, size: 18, color: cs.primary),
                    label: const Text('إضافة'),
                    onPressed: _addProvider,
                  );
                }
                final p = _cfg.providers[i];
                final sel = i == _selectedProvider;
                return ChoiceChip(
                  avatar: sel
                      ? Icon(Icons.check_rounded, size: 16, color: cs.onPrimary)
                      : null,
                  label: Text(p.name.isEmpty ? 'مزوّد ${i + 1}' : p.name),
                  selected: sel,
                  onSelected: (_) => _selectProvider(i),
                );
              },
            ),
          ),
          const SizedBox(height: 12),

          // بطاقة تفاصيل المزود المحدد
          Card(
            color: cs.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.tune_rounded, size: 20, color: cs.primary),
                      const SizedBox(width: 8),
                      Text(
                        'تفاصيل المزوّد',
                        style: tt.titleSmall?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      if (_cfg.providers.length > 1)
                        IconButton(
                          tooltip: 'حذف هذا المزوّد',
                          icon: Icon(Icons.delete_outline_rounded,
                              size: 20, color: cs.error),
                          onPressed: () => _removeProvider(_selectedProvider),
                          visualDensity: VisualDensity.compact,
                        ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // اسم المزود
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(
                      labelText: 'اسم المزوّد',
                      prefixIcon: Icon(Icons.label_outline_rounded),
                    ),
                    onChanged: (_) => _saveCurrentProvider(),
                  ),
                  const SizedBox(height: 12),

                  // اختيار سريع من presets
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: presets.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 6),
                      itemBuilder: (_, i) {
                        final e = presets.entries.elementAt(i);
                        return ActionChip(
                          label: Text(e.key, style: const TextStyle(fontSize: 12)),
                          onPressed: () {
                            setState(() => _url.text = e.value);
                            _saveCurrentProvider();
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 12),

                  // عنوان الخادم
                  TextField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'عنوان الخادم (Base URL)',
                      prefixIcon: const Icon(Icons.link_rounded),
                      errorText: _urlErr,
                    ),
                    onChanged: (_) => _saveCurrentProvider(),
                  ),
                  const SizedBox(height: 12),

                  // مفتاح API
                  TextField(
                    controller: _key,
                    obscureText: _hideKey,
                    textDirection: TextDirection.ltr,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      labelText: 'مفتاح API',
                      helperText: 'اختياري للخوادم المحلية',
                      prefixIcon: const Icon(Icons.key_rounded),
                      suffixIcon: IconButton(
                        icon: Icon(_hideKey
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined),
                        onPressed: () => setState(() => _hideKey = !_hideKey),
                      ),
                    ),
                    onChanged: (_) => _saveCurrentProvider(),
                  ),
                  const SizedBox(height: 12),

                  // النموذج
                  TextField(
                    controller: _model,
                    textDirection: TextDirection.ltr,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: 'النموذج',
                      prefixIcon: const Icon(Icons.smart_button_rounded),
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
                              tooltip: 'جلب قائمة النماذج',
                              icon: const Icon(Icons.list_rounded),
                              onPressed: _pickModel,
                            ),
                    ),
                    onChanged: (_) => _saveCurrentProvider(),
                  ),
                  const SizedBox(height: 12),

                  // نموذج تفريغ الصوت
                  TextField(
                    controller: _stt,
                    textDirection: TextDirection.ltr,
                    autocorrect: false,
                    decoration: const InputDecoration(
                      labelText: 'نموذج تفريغ الصوت (اختياري)',
                      helperText:
                          'مثل whisper-1 أو whisper-large-v3. إن تُرك فارغًا يُرسل الصوت كما هو (mp3 / wav).',
                      helperMaxLines: 3,
                      prefixIcon: Icon(Icons.mic_none_rounded),
                    ),
                    onChanged: (_) => _saveCurrentProvider(),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // ─── قسم إعدادات المحادثة ───
          _SectionHeader(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'إعدادات المحادثة',
            color: cs.tertiary,
          ),
          const SizedBox(height: 12),

          Card(
            color: cs.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: _sys,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      labelText: 'تعليمات النظام (اختياري)',
                      prefixIcon: Icon(Icons.psychology_outlined),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Icon(Icons.thermostat_rounded, size: 20, color: cs.tertiary),
                      const SizedBox(width: 8),
                      Text('درجة الإبداع',
                          style: tt.titleSmall?.copyWith(fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: cs.tertiaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          _temp.toStringAsFixed(1),
                          style: tt.labelLarge?.copyWith(
                            color: cs.onTertiaryContainer,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: _temp,
                    min: 0,
                    max: 2,
                    divisions: 20,
                    label: _temp.toStringAsFixed(1),
                    onChanged: (v) => setState(() => _temp = v),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 24),

          // ─── قسم حول التطبيق ───
          _SectionHeader(
            icon: Icons.info_outline_rounded,
            title: 'حول التطبيق',
            color: cs.secondary,
          ),
          const SizedBox(height: 12),

          Card(
            color: cs.surfaceContainerLow,
            child: Column(
              children: [
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor: cs.primaryContainer,
                    child: Icon(Icons.smart_toy_rounded, color: cs.onPrimaryContainer),
                  ),
                  title: const Text('Egyptian AI'),
                  subtitle: Text('الإصدار: $_ver', textDirection: TextDirection.ltr),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(Icons.system_update_alt_rounded, color: cs.secondary),
                  title: const Text('التحديثات'),
                  subtitle: const Text('تحقق من وجود إصدار جديد'),
                  trailing: _checking
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : OutlinedButton(
                          onPressed: _checkUpdate,
                          child: const Text('تحقق'),
                        ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color color;
  const _SectionHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withOpacity(.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 12),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title,
                style: tt.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            if (subtitle != null)
              Text(subtitle!, style: tt.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ],
        ),
      ],
    );
  }
}

class _ModelsSheet extends StatefulWidget {
  final List<String> models;
  const _ModelsSheet({required this.models});

  @override
  State<_ModelsSheet> createState() => _ModelsSheetState();
}

class _ModelsSheetState extends State<_ModelsSheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final filtered = _q.isEmpty
        ? widget.models
        : widget.models
            .where((m) => m.toLowerCase().contains(_q.toLowerCase()))
            .toList();
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(
                hintText: 'بحث في النماذج...',
                prefixIcon: Icon(Icons.search_rounded),
              ),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 8),
            Flexible(
              child: filtered.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('لا توجد نتائج'),
                    )
                  : ListView.builder(
                      shrinkWrap: true,
                      itemCount: filtered.length,
                      itemBuilder: (_, i) => ListTile(
                        dense: true,
                        title: Text(filtered[i],
                            textDirection: TextDirection.ltr),
                        onTap: () => Navigator.pop(context, filtered[i]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
