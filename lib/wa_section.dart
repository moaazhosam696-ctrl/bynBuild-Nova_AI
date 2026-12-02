import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class WaSection extends StatefulWidget {
  const WaSection({super.key});
  @override
  State<WaSection> createState() => _WaSectionState();
}

class _WaSectionState extends State<WaSection> with WidgetsBindingObserver {
  static const _ch = MethodChannel('wa');
  final _nums = TextEditingController();
  final _block = TextEditingController();
  bool _on = false;
  bool _all = false;
  bool _access = false;
  bool _contacts = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _nums.dispose();
    _block.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _on = p.getBool('wa_on') ?? false;
    _all = p.getBool('wa_all') ?? false;
    _nums.text = p.getString('wa_allowed') ?? '';
    _block.text = p.getString('wa_block') ?? '';
    await _refresh();
  }

  Future<bool> _call(String m) async {
    try {
      return await _ch.invokeMethod<bool>(m) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _refresh() async {
    final a = await _call('enabled');
    final c = await _call('contacts');
    if (mounted) {
      setState(() {
        _access = a;
        _contacts = c;
      });
    }
  }

  Future<void> _requestContacts() async {
    final ok = await _call('requestContacts');
    if (mounted) setState(() => _contacts = ok);
  }

  Widget _row(String title, String status, String btn, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(status),
      trailing: OutlinedButton(onPressed: onTap, child: Text(btn)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 8),
        const Divider(),
        Text('واتساب', style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('الرد التلقائي في الخلفية'),
          subtitle: const Text('يرد النموذج نيابةً عنك على الرسائل الواردة'),
          value: _on,
          onChanged: (v) async {
            setState(() => _on = v);
            final p = await SharedPreferences.getInstance();
            await p.setBool('wa_on', v);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('الرد على جميع من يراسلني'),
          subtitle: const Text('كل المحادثات الفردية، دون المجموعات'),
          value: _all,
          onChanged: (v) async {
            setState(() => _all = v);
            final p = await SharedPreferences.getInstance();
            await p.setBool('wa_all', v);
          },
        ),
        const SizedBox(height: 8),
        if (!_all)
          TextField(
            controller: _nums,
            keyboardType: TextInputType.multiline,
            minLines: 1,
            maxLines: 4,
            textDirection: TextDirection.ltr,
            onChanged: (v) async {
              final p = await SharedPreferences.getInstance();
              await p.setString('wa_allowed', v);
            },
            decoration: const InputDecoration(
              labelText: 'الرد على هذه الأرقام فقط',
              hintText: '+966501234567',
              helperText: 'بالصيغة الدولية، افصل بين الأرقام بفاصلة أو سطر جديد.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          )
        else
          TextField(
            controller: _block,
            keyboardType: TextInputType.multiline,
            minLines: 1,
            maxLines: 4,
            textDirection: TextDirection.ltr,
            onChanged: (v) async {
              final p = await SharedPreferences.getInstance();
              await p.setString('wa_block', v);
            },
            decoration: const InputDecoration(
              labelText: 'أرقام مستثناة (لا يُرد عليها)',
              hintText: '+966501234567',
              helperText: 'اختياري. افصل بين الأرقام بفاصلة أو سطر جديد.',
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          ),
        const SizedBox(height: 8),
        _row('وصول الإشعارات (مطلوب)', _access ? 'مفعّل' : 'غير مفعّل', 'فتح الإعدادات',
            () => _call('settings')),
        _row('إذن جهات الاتصال', _contacts ? 'ممنوح' : 'غير ممنوح', 'منح',
            _requestContacts),
        _row('الاستثناء من توفير البطارية', 'لضمان استمرار العمل في الخلفية', 'فتح',
            () => _call('battery')),
        Text(
          'لا حاجة لإدخال رقمك: التطبيق يعمل على واتساب المثبّت في هذا الهاتف. '
          'إذا كان الرقم محفوظًا في جهات الاتصال باسم، امنح إذن جهات الاتصال ليتعرّف التطبيق على الاسم '
          'الظاهر في إشعار واتساب. يرد التطبيق عبر إشعارات واتساب ولا يستخدم واجهته الرسمية، '
          'ويرد على المحادثات الفردية فقط، بحد أقصى 6 ردود لكل محادثة كل 10 دقائق. تُرسل نصوص الرسائل التي يُرد عليها إلى مزوّد النموذج. '
          'إن لم تتمكن من تفعيل الوصول في أندرويد 13 فما فوق: معلومات التطبيق ← ⋮ ← السماح بالإعدادات المقيّدة.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
