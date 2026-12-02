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
  final _names = TextEditingController();
  bool _on = false;
  bool _access = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _names.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _on = p.getBool('wa_on') ?? false;
    _names.text = p.getString('wa_allowed') ?? '';
    await _refresh();
  }

  Future<void> _refresh() async {
    var v = false;
    try {
      v = await _ch.invokeMethod<bool>('enabled') ?? false;
    } catch (_) {}
    if (mounted) setState(() => _access = v);
  }

  Future<void> _openAccess() async {
    try {
      await _ch.invokeMethod('settings');
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر فتح الإعدادات. افتحها يدويًا: الإشعارات ← وصول الإشعارات.')),
        );
      }
    }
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
          title: const Text('الرد التلقائي على رسائل واتساب'),
          subtitle: const Text('يرد النموذج على الدردشات المحددة أدناه فقط'),
          value: _on,
          onChanged: (v) async {
            setState(() => _on = v);
            final p = await SharedPreferences.getInstance();
            await p.setBool('wa_on', v);
          },
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _names,
          onChanged: (v) async {
            final p = await SharedPreferences.getInstance();
            await p.setString('wa_allowed', v);
          },
          decoration: const InputDecoration(
            labelText: 'أسماء الدردشات المسموحة (مفصولة بفاصلة)',
            helperText: 'يجب أن تطابق الاسم الظاهر في إشعار واتساب (جهة اتصال أو مجموعة).',
            helperMaxLines: 2,
            border: OutlineInputBorder(),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('صلاحية الوصول للإشعارات'),
          subtitle: Text(_access ? 'مفعّلة' : 'غير مفعّلة'),
          trailing: OutlinedButton(onPressed: _openAccess, child: const Text('فتح الإعدادات')),
        ),
        Text(
          'يقرأ التطبيق إشعارات واتساب ويرد من خلالها، ولا يستخدم واجهة واتساب الرسمية. '
          'تُرسل رسائل الدردشات المسموحة فقط إلى مزوّد النموذج. يعمل والهاتف متصل بالإنترنت، '
          'واستثنِ التطبيق من توفير البطارية ليبقى يعمل. إن لم تتمكن من تفعيل الصلاحية في أندرويد 13 فما فوق: '
          'معلومات التطبيق ← ⋮ ← السماح بالإعدادات المقيّدة.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
