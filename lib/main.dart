import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'chat_page.dart';
import 'data.dart';
import 'glass.dart';
import 'intro_page.dart';
import 'l10n.dart';
import 'local.dart';
import 'login_page.dart';
import 'themes.dart';
import 'voice.dart';
import 'media.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final st = AppState();
  await st.load();
  await ThemeController.i.load();
  await Voice.i.load();
  await MediaTools.i.load();
  await L.i.load();
  runApp(App(st));
}

// التصميم: model1 (رق دافئ + أخضر غابي + تراكوتا)
const _lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF00433E),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFF0D5C56),
  onPrimaryContainer: Color(0xFFFFFFFF),
  secondary: Color(0xFFA23E18),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFFFDBCF),
  onSecondaryContainer: Color(0xFF5C1900),
  tertiary: Color(0xFF5E2E18),
  onTertiary: Color(0xFFFFFFFF),
  error: Color(0xFFBA1A1A),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFFFDAD6),
  onErrorContainer: Color(0xFF93000A),
  surface: Color(0xFFFBF9F6),
  onSurface: Color(0xFF1B1C1A),
  surfaceDim: Color(0xFFDBDAD7),
  surfaceBright: Color(0xFFFFFFFF),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF5F3F0),
  surfaceContainer: Color(0xFFEFEEEB),
  surfaceContainerHigh: Color(0xFFEAE8E5),
  surfaceContainerHighest: Color(0xFFE4E2DF),
  onSurfaceVariant: Color(0xFF3F4947),
  outline: Color(0xFF6F7977),
  outlineVariant: Color(0xFFBEC9C6),
  inverseSurface: Color(0xFF30312F),
  onInverseSurface: Color(0xFFF2F0ED),
  inversePrimary: Color(0xFF8FD3CB),
  surfaceTint: Colors.transparent,
);

const _darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF8FD3CB),
  onPrimary: Color(0xFF003733),
  primaryContainer: Color(0xFF0D5C56),
  onPrimaryContainer: Color(0xFF8ED2CA),
  secondary: Color(0xFFFFB59C),
  onSecondary: Color(0xFF5C1900),
  secondaryContainer: Color(0xFF852A03),
  onSecondaryContainer: Color(0xFFFFA080),
  tertiary: Color(0xFFFFB597),
  onTertiary: Color(0xFF51230E),
  error: Color(0xFFFFB4AB),
  onError: Color(0xFF690005),
  errorContainer: Color(0xFF93000A),
  onErrorContainer: Color(0xFFFFDAD6),
  surface: Color(0xFF131412),
  onSurface: Color(0xFFE4E2DF),
  surfaceDim: Color(0xFF131412),
  surfaceBright: Color(0xFF393938),
  surfaceContainerLowest: Color(0xFF0E0E0D),
  surfaceContainerLow: Color(0xFF1B1C1A),
  surfaceContainer: Color(0xFF1F201E),
  surfaceContainerHigh: Color(0xFF2A2A28),
  surfaceContainerHighest: Color(0xFF343533),
  onSurfaceVariant: Color(0xFFBEC9C6),
  outline: Color(0xFF899391),
  outlineVariant: Color(0xFF3F4947),
  inverseSurface: Color(0xFFE4E2DF),
  onInverseSurface: Color(0xFF30312F),
  inversePrimary: Color(0xFF216962),
  surfaceTint: Colors.transparent,
);

ThemeData _theme(Brightness b) {
  final tc = ThemeController.i;
  final dark = b == Brightness.dark;
  final base = tc.id == 'default' ? (dark ? _darkScheme : _lightScheme) : tc.seeded(tc.def, b);
  final on = tc.glass;
  final fill = on ? glassFill(b) : base.surfaceContainer;
  final line = on ? glassBorder(b) : base.outlineVariant;
  final cs = !on
      ? base
      : base.copyWith(
          surfaceContainerLowest: fill,
          surfaceContainerLow: fill,
          surfaceContainer: fill,
          surfaceContainerHigh: fill,
          surfaceContainerHighest: fill,
          outlineVariant: line,
          onSurfaceVariant: dark ? const Color(0xFFA8A8A8) : const Color(0xFF7A7A7A),
        );
  // القوائم المنبثقة والنوافذ تحتاج تعتيمًا أعلى لتبقى مقروءة
  final solid = dark ? const Color(0xFF222423) : const Color(0xFFF7F6F4);
  final r24 = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(kGlassRadius),
    side: BorderSide(color: line),
  );
  final r16 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(16));
  OutlineInputBorder ob(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: c, width: w),
      );
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: solid,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {TargetPlatform.android: GlassTransitions()},
    ),
    appBarTheme: AppBarTheme(
      scrolledUnderElevation: 0,
      centerTitle: false,
      backgroundColor: fill,
      surfaceTintColor: Colors.transparent,
      shape: Border(bottom: BorderSide(color: line)),
    ),
    drawerTheme: const DrawerThemeData(
      elevation: 0,
      shape: RoundedRectangleBorder(),
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      scrimColor: Color(0x1F000000),
    ),
    cardTheme: CardTheme(color: fill, elevation: 0, shape: r24),
    dialogTheme: DialogTheme(
      backgroundColor: !on
          ? base.surfaceContainerHigh
          : (dark ? const Color(0xB3202221) : const Color(0x99FFFFFF)),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: r24,
    ),
    popupMenuTheme: PopupMenuThemeData(color: solid),
    menuTheme: MenuThemeData(style: MenuStyle(backgroundColor: WidgetStatePropertyAll(solid))),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      showDragHandle: false,
      elevation: 0,
      modalElevation: 0,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: BorderSide(color: cs.outlineVariant),
    ),
    listTileTheme: ListTileThemeData(shape: r16),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        side: BorderSide(color: cs.outlineVariant),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: ob(cs.outlineVariant),
      enabledBorder: ob(cs.outlineVariant),
      focusedBorder: ob(cs.primary, 1.5),
    ),
  );
}

class App extends StatefulWidget {
  final AppState st;
  const App(this.st, {super.key});
  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  bool _intro = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // عند إغلاق التطبيق لا يبقى محرّك النموذج يستهلك المعالج في الخلفية
    if (state == AppLifecycleState.detached) {
      LocalRt.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    return ListenableBuilder(
      listenable: Listenable.merge([ThemeController.i, L.i]),
      builder: (_, __) => _app(st),
    );
  }

  Widget _app(AppState st) {
    return MaterialApp(
      title: 'AI Chat',
      debugShowCheckedModeBanner: false,
      locale: L.i.locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: _theme(Brightness.light),
      darkTheme: _theme(Brightness.dark),
      themeMode: ThemeController.i.mode,
      home: _intro
          ? IntroPage(onDone: () => setState(() => _intro = false))
          : ListenableBuilder(
              listenable: st,
              builder: (_, __) =>
                  (st.acc == null && !st.skipped) ? LoginPage(st) : ChatPage(st),
            ),
    );
  }
}
