import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';

/// ثيم جاهز: اسم + لون أساسي. الثيم "default" يستخدم الألوان المصمّمة يدويًا في main.dart.
class AppThemeDef {
  final String id;
  final Color seed;
  final String nameAr, nameEn;
  const AppThemeDef(this.id, this.nameAr, this.nameEn, this.seed);
  String get name => L.en ? nameEn : nameAr;
}

const kThemes = <AppThemeDef>[
  AppThemeDef('default', 'غابي (الافتراضي)', 'Forest (default)', Color(0xFF00433E)),
  AppThemeDef('ocean', 'محيط', 'Ocean', Color(0xFF0B6BCB)),
  AppThemeDef('royal', 'بنفسجي ملكي', 'Royal purple', Color(0xFF6A3DB8)),
  AppThemeDef('rose', 'وردي', 'Rose', Color(0xFFC2185B)),
  AppThemeDef('sunset', 'غروب', 'Sunset', Color(0xFFE65100)),
  AppThemeDef('emerald', 'زمردي', 'Emerald', Color(0xFF1B8A5A)),
  AppThemeDef('gold', 'ذهبي', 'Gold', Color(0xFFA67C00)),
  AppThemeDef('graphite', 'رمادي فحمي', 'Charcoal', Color(0xFF455A64)),
];

/// حالة الثيم العامة (تُحفظ على مستوى الجهاز).
class ThemeController extends ChangeNotifier {
  ThemeController._();
  static final ThemeController i = ThemeController._();

  String id = 'default';
  ThemeMode mode = ThemeMode.system;

  AppThemeDef get def => kThemes.firstWhere((t) => t.id == id, orElse: () => kThemes.first);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      id = p.getString('theme_id') ?? 'default';
      final m = p.getString('theme_mode') ?? 'system';
      mode = ThemeMode.values.firstWhere((e) => e.name == m, orElse: () => ThemeMode.system);
    } catch (_) {}
  }

  Future<void> setTheme(String v) async {
    id = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('theme_id', v);
    } catch (_) {}
  }

  Future<void> setMode(ThemeMode v) async {
    mode = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('theme_mode', v.name);
    } catch (_) {}
  }

  /// مخطط ألوان مبني من اللون الأساسي للثيم.
  ColorScheme seeded(AppThemeDef d, Brightness b) =>
      ColorScheme.fromSeed(seedColor: d.seed, brightness: b).copyWith(surfaceTint: Colors.transparent);
}

/// تبويب الثيمات: اختيار الثيم ووضع العرض (فاتح/داكن/تلقائي).
class ThemesPage extends StatelessWidget {
  const ThemesPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tc = ThemeController.i;
    return ListenableBuilder(
      listenable: tc,
      builder: (context, _) {
        final cs = Theme.of(context).colorScheme;
        final dark = Theme.of(context).brightness;
        return Scaffold(
          appBar: AppBar(title: Text(L.t('الثيمات', 'Themes'))),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(L.t('وضع العرض', 'Display mode'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              SegmentedButton<ThemeMode>(
                segments: [
                  ButtonSegment(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_rounded),
                      label: Text(L.t('تلقائي', 'Auto'))),
                  ButtonSegment(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_rounded),
                      label: Text(L.t('فاتح', 'Light'))),
                  ButtonSegment(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_rounded),
                      label: Text(L.t('داكن', 'Dark'))),
                ],
                selected: {tc.mode},
                onSelectionChanged: (s) => tc.setMode(s.first),
              ),
              const SizedBox(height: 24),
              Text(L.t('اختر ثيمًا', 'Choose a theme'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.45,
                children: [
                  for (final d in kThemes)
                    _Card(
                      d: d,
                      selected: d.id == tc.id,
                      scheme: d.id == 'default' ? null : tc.seeded(d, dark),
                      onTap: () => tc.setTheme(d.id),
                      fallback: cs,
                    ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Card extends StatelessWidget {
  final AppThemeDef d;
  final bool selected;
  final ColorScheme? scheme;
  final ColorScheme fallback;
  final VoidCallback onTap;
  const _Card(
      {required this.d,
      required this.selected,
      required this.scheme,
      required this.fallback,
      required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sc = scheme;
    final c1 = sc?.primary ?? d.seed;
    final c2 = sc?.secondary ?? const Color(0xFFA23E18);
    final c3 = sc?.primaryContainer ?? const Color(0xFF0D5C56);
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: cs.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant, width: selected ? 2.5 : 1),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              for (final c in [c1, c2, c3])
                Container(
                  width: 26,
                  height: 26,
                  margin: const EdgeInsetsDirectional.only(end: 6),
                  decoration: BoxDecoration(color: c, shape: BoxShape.circle),
                ),
              const Spacer(),
              if (selected) Icon(Icons.check_circle_rounded, color: cs.primary, size: 22),
            ]),
            const Spacer(),
            Text(d.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
      ),
    );
  }
}
