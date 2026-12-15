import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';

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
        Text(L.t('واتساب', 'WhatsApp'), style: Theme.of(context).textTheme.titleMedium),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(L.t('الرد التلقائي في الخلفية', 'Automatic background reply')),
          subtitle: Text(L.t('يرد النموذج نيابةً عنك على الرسائل الواردة', 'The model replies on your behalf to incoming messages')),
          value: _on,
          onChanged: (v) async {
            setState(() => _on = v);
            final p = await SharedPreferences.getInstance();
            await p.setBool('wa_on', v);
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(L.t('الرد على جميع من يراسلني', 'Reply to everyone who messages me')),
          subtitle: Text(L.t('كل المحادثات الفردية، دون المجموعات', 'All individual chats, no groups')),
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
            decoration: InputDecoration(
              labelText: L.t('الرد على هذه الأرقام فقط', 'Reply to these numbers only'),
              hintText: '+966501234567',
              helperText: L.t('بالصيغة الدولية، افصل بين الأرقام بفاصلة أو سطر جديد.', 'In international format; separate numbers with a comma or a new line.'),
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
            decoration: InputDecoration(
              labelText: L.t('أرقام مستثناة (لا يُرد عليها)', 'Excluded numbers (no reply)'),
              hintText: '+966501234567',
              helperText: L.t('اختياري. افصل بين الأرقام بفاصلة أو سطر جديد.', 'Optional. Separate numbers with a comma or a new line.'),
              helperMaxLines: 2,
              border: OutlineInputBorder(),
            ),
          ),
        const SizedBox(height: 8),
        _row(L.t('وصول الإشعارات (مطلوب)', 'Notification access (required)'), _access ? L.t('مفعّل', 'Enabled') : L.t('غير مفعّل', 'Not enabled'), L.t('فتح الإعدادات', 'Open Settings'),
            () => _call('settings')),
        _row(L.t('إذن جهات الاتصال', 'Contacts permission'), _contacts ? L.t('ممنوح', 'Granted') : L.t('غير ممنوح', 'Not granted'), L.t('منح', 'Grant'),
            _requestContacts),
        _row(L.t('الاستثناء من توفير البطارية', 'Battery optimization exemption'), L.t('لضمان استمرار العمل في الخلفية', 'To keep it working in the background'), L.t('فتح', 'Open'),
            () => _call('battery')),
        Text(
          L.t(
              'لا حاجة لإدخال رقمك: التطبيق يعمل على واتساب المثبّت في هذا الهاتف. '
              'إذا كان الرقم محفوظًا في جهات الاتصال باسم، امنح إذن جهات الاتصال ليتعرّف التطبيق على الاسم '
              'الظاهر في إشعار واتساب. يرد التطبيق عبر إشعارات واتساب ولا يستخدم واجهته الرسمية، '
              'ويرد على المحادثات الفردية فقط، بحد أقصى 6 ردود لكل محادثة كل 10 دقائق. تُرسل نصوص الرسائل التي يُرد عليها إلى مزوّد النموذج. '
              'إن لم تتمكن من تفعيل الوصول في أندرويد 13 فما فوق: معلومات التطبيق ← ⋮ ← السماح بالإعدادات المقيّدة.',
              'No need to enter your number: the app works with the WhatsApp installed on this phone. '
              'If the number is saved in your contacts under a name, grant the contacts permission so the app can recognize the name '
              'shown in the WhatsApp notification. The app replies through WhatsApp notifications and does not use its official interface, '
              'replies to individual chats only, with at most 6 replies per chat every 10 minutes. The text of messages that get a reply is sent to the model provider. '
              'If you cannot enable access on Android 13 or later: App info ← ⋮ ← Allow restricted settings.'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
