import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n.dart';
import 'wallpapers.dart';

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
  bool glass = true; // الوضع الزجاجي (اختياري)
  String wall = 'none'; // none | custom | معرّف خلفية جاهزة
  double dim = 0.35; // تعتيم/تفتيح الخلفية لتبقى الكتابة مقروءة
  String? customPath;

  WallDef? get wallDef => wallById(wall);

  AppThemeDef get def => kThemes.firstWhere((t) => t.id == id, orElse: () => kThemes.first);

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      id = p.getString('theme_id') ?? 'default';
      final m = p.getString('theme_mode') ?? 'system';
      mode = ThemeMode.values.firstWhere((e) => e.name == m, orElse: () => ThemeMode.system);
      glass = p.getBool('glass_on') ?? true;
      wall = p.getString('wall_id') ?? 'none';
      dim = (p.getDouble('wall_dim') ?? 0.35).clamp(0.0, 0.8);
      customPath = p.getString('wall_custom');
      if (wall == 'custom' && (customPath == null || !File(customPath!).existsSync())) wall = 'none';
      if (wall != 'none' && wall != 'custom' && wallDef == null) wall = 'none';
    } catch (_) {}
  }

  Future<void> setGlass(bool v) async {
    glass = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setBool('glass_on', v);
    } catch (_) {}
  }

  Future<void> setWall(String v) async {
    wall = v;
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setString('wall_id', v);
    } catch (_) {}
  }

  Future<void> setDim(double v) async {
    dim = v.clamp(0.0, 0.8);
    notifyListeners();
    try {
      (await SharedPreferences.getInstance()).setDouble('wall_dim', dim);
    } catch (_) {}
  }

  /// يختار صورة من المعرض ويجعلها خلفية. يعيد نص الخطأ إن فشل، أو null عند النجاح/الإلغاء.
  Future<String?> pickCustom() async {
    try {
      final x = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 1920, maxHeight: 1920, imageQuality: 88);
      if (x == null) return null;
      final dir = await getApplicationDocumentsDirectory();
      final dest = '${dir.path}/wall_${DateTime.now().millisecondsSinceEpoch}.jpg';
      await File(x.path).copy(dest);
      final old = customPath;
      customPath = dest;
      try {
        if (old != null && old != dest) await File(old).delete();
      } catch (_) {}
      (await SharedPreferences.getInstance()).setString('wall_custom', dest);
      await setWall('custom');
      return null;
    } catch (e) {
      return L.t('تعذّر تحميل الصورة.', 'Could not load the image.');
    }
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
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(L.t('الوضع الزجاجي', 'Glass mode')),
                subtitle: Text(L.t('أسطح شفافة بتمويه. أوقفه للحصول على أسطح عادية.',
                    'Blurred translucent surfaces. Turn off for plain surfaces.')),
                value: tc.glass,
                onChanged: tc.setGlass,
              ),
              const SizedBox(height: 12),
              Text(L.t('الخلفية', 'Wallpaper'), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 10),
              const _WallSection(),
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

/// قسم الخلفيات: تصنيفات + معاينات + صورتي من المعرض + شفافية التعتيم.
class _WallSection extends StatefulWidget {
  const _WallSection();
  @override
  State<_WallSection> createState() => _WallSectionState();
}

class _WallSectionState extends State<_WallSection> {
  String _cat = 'nature';

  @override
  void initState() {
    super.initState();
    final w = ThemeController.i.wallDef;
    if (w != null) _cat = w.cat;
    if (ThemeController.i.wall == 'custom') _cat = 'custom';
  }

  Future<void> _pick() async {
    final err = await ThemeController.i.pickCustom();
    if (!mounted) return;
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final tc = ThemeController.i;
    final cs = Theme.of(context).colorScheme;
    final items = kWalls.where((w) => w.cat == _cat).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 8, runSpacing: 4, children: [
        ChoiceChip(
          label: Text(L.t('بدون', 'None')),
          selected: tc.wall == 'none',
          onSelected: (_) => tc.setWall('none'),
        ),
        for (final c in kWallCats)
          ChoiceChip(
            label: Text(L.en ? c.en : c.ar),
            selected: _cat == c.id,
            onSelected: (_) => setState(() => _cat = c.id),
          ),
        ChoiceChip(
          label: Text(L.t('صورتي', 'My photo')),
          selected: _cat == 'custom',
          onSelected: (_) => setState(() => _cat = 'custom'),
        ),
      ]),
      const SizedBox(height: 12),
      if (_cat == 'custom')
        Row(children: [
          if (tc.customPath != null && File(tc.customPath!).existsSync())
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: _WallTile(
                selected: tc.wall == 'custom',
                onTap: () => tc.setWall('custom'),
                child: Image.file(File(tc.customPath!), fit: BoxFit.cover, cacheWidth: 300),
              ),
            ),
          OutlinedButton.icon(
            onPressed: _pick,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            label: Text(L.t('اختيار صورة من المعرض', 'Choose from gallery')),
          ),
        ])
      else
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.58,
          children: [
            for (final w in items)
              Column(children: [
                Expanded(
                  child: _WallTile(
                    selected: tc.wall == w.id,
                    onTap: () => tc.setWall(w.id),
                    child: CustomPaint(painter: WallPainter(w.paint), size: Size.infinite),
                  ),
                ),
                const SizedBox(height: 4),
                Text(L.en ? w.en : w.ar,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
              ]),
          ],
        ),
      if (tc.wall != 'none') ...[
        const SizedBox(height: 12),
        Row(children: [
          Icon(Icons.contrast_rounded, size: 20, color: cs.onSurfaceVariant),
          const SizedBox(width: 8),
          Text(L.t('وضوح الكتابة', 'Text clarity')),
          Expanded(
            child: Slider(value: tc.dim, min: 0, max: 0.8, onChanged: tc.setDim),
          ),
        ]),
      ],
    ]);
  }
}

class _WallTile extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;
  const _WallTile({required this.selected, required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: AspectRatio(
        aspectRatio: 0.58,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? cs.primary : Colors.transparent, width: 2.5),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(11),
            child: Stack(fit: StackFit.expand, children: [
              child,
              if (selected)
                Align(
                  alignment: AlignmentDirectional.topEnd,
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Icon(Icons.check_circle_rounded, color: cs.primary, size: 22),
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}
