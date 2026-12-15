import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'l10n.dart';

String get _welcome => L.en ? 'Hello Boss' : 'مرحبا بك سيدي في مساعدك الشخصي';

/// مقدمة التطبيق: روبوت متحرك يلوّح بيديه للترحيب على خلفية بيضاء، مع جملة صوتية.
class IntroPage extends StatefulWidget {
  final VoidCallback onDone;
  const IntroPage({super.key, required this.onDone});
  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> with TickerProviderStateMixin {
  // حركة مستمرة (تلويح + طفو + رمشة)
  late final AnimationController _loop =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
        ..repeat();
  // دخول الروبوت والنص
  late final AnimationController _enter =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900))
        ..forward();
  Timer? _t;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _t = Timer(const Duration(milliseconds: 6000), _finish);
    _speak();
  }

  /// أولًا صوت رجالي يقول "hello boss" ثم نطق الجملة العربية بصوت الجهاز.
  Future<void> _speak() async {
    const ch = MethodChannel('wa');
    try {
      final data = await rootBundle.load('assets/sounds/hello_boss.wav');
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/hello_boss.wav');
      await f.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await ch.invokeMethod('playSound', {'path': f.path});
    } catch (_) {
      // الصوت اختياري: أي فشل لا يؤثر على التطبيق
    }
    // بالإنجليزية: ملف الصوت نفسه يقول "hello boss" فلا حاجة لنطق إضافي.
    if (L.en) return;
    await Future.delayed(const Duration(milliseconds: 1500));
    if (!mounted || _done) return;
    try {
      await ch.invokeMethod('speak', {'text': _welcome});
    } catch (_) {}
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _t?.cancel();
    _loop.dispose();
    _enter.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pop = CurvedAnimation(parent: _enter, curve: Curves.easeOutBack);
    final fade = CurvedAnimation(parent: _enter, curve: Curves.easeOut);
    return Scaffold(
      backgroundColor: Colors.white,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: SizedBox.expand(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ScaleTransition(
                  scale: pop,
                  child: AnimatedBuilder(
                    animation: _loop,
                    builder: (_, __) => CustomPaint(
                      size: const Size(300, 300),
                      painter: _RobotPainter(_loop.value),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                FadeTransition(
                  opacity: fade,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28),
                    child: Text(
                      _welcome,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Color(0xFF00433E),
                          fontSize: 26,
                          height: 1.5,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// يرسم الروبوت: t من 0 إلى 1 يمثل دورة واحدة من الحركة.
class _RobotPainter extends CustomPainter {
  final double t;
  _RobotPainter(this.t);

  static const _body = Color(0xFF0D5C56);
  static const _dark = Color(0xFF00433E);
  static const _accent = Color(0xFFA23E18);
  static const _light = Color(0xFFE3F1EF);

  @override
  void paint(Canvas c, Size s) {
    final w = s.width;
    final phase = t * 2 * math.pi;
    final bob = math.sin(phase) * 5; // طفو خفيف
    final cx = w / 2;

    // ظل على الأرض
    final shadowScale = 1 - (bob / 5) * 0.06;
    c.drawOval(
      Rect.fromCenter(center: Offset(cx, s.height - 8), width: 130 * shadowScale, height: 14),
      Paint()..color = const Color(0x22000000),
    );

    c.save();
    c.translate(0, bob);

    final fill = Paint()..color = _body;
    final dark = Paint()..color = _dark;
    final light = Paint()..color = _light;

    // الساقان
    for (final dx in [-26.0, 26.0]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(cx + dx, 262), width: 26, height: 30),
              const Radius.circular(8)),
          dark);
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(cx + dx, 278), width: 38, height: 14),
              const Radius.circular(7)),
          dark);
    }

    // الذراعان: اليمنى تلوّح، واليسرى ترحّب بحركة معاكسة
    _arm(c, Offset(cx + 56, 168), math.sin(phase) * 0.35 - 0.75, 1, fill, dark, light);
    _arm(c, Offset(cx - 56, 168), math.sin(phase + math.pi) * 0.35 - 0.75, -1, fill, dark,
        light);

    // الجسم
    final bodyR = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, 190), width: 120, height: 120),
        const Radius.circular(34));
    c.drawRRect(bodyR, fill);
    // لوحة الصدر
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, 196), width: 70, height: 56),
            const Radius.circular(16)),
        light);
    // قلب نابض
    final beat = 1 + math.sin(phase * 2) * 0.12;
    c.drawCircle(Offset(cx, 196), 11 * beat, Paint()..color = _accent);

    // العنق
    c.drawRect(Rect.fromCenter(center: Offset(cx, 124), width: 22, height: 14), dark);

    // الهوائي
    c.drawLine(Offset(cx, 62), Offset(cx, 40), Paint()
      ..color = _dark
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round);
    c.drawCircle(Offset(cx, 36), 8 + math.sin(phase * 2) * 1.5, Paint()..color = _accent);

    // الرأس
    final head = RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(cx, 92), width: 128, height: 100),
        const Radius.circular(36));
    c.save();
    c.translate(cx, 92);
    c.rotate(math.sin(phase) * 0.04);
    c.translate(-cx, -92);
    c.drawRRect(head, fill);
    // الوجه
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, 94), width: 104, height: 70),
            const Radius.circular(28)),
        Paint()..color = Colors.white);
    // الأذنان
    for (final dx in [-70.0, 70.0]) {
      c.drawRRect(
          RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset(cx + dx, 92), width: 12, height: 34),
              const Radius.circular(6)),
          dark);
    }
    // العينان مع رمشة قصيرة في نهاية كل دورة
    final double blink =
        (t > 0.9) ? (1 - ((t - 0.9) / 0.05 - 1).abs().clamp(0.0, 1.0)) : 0.0;
    final double eyeH = 20 * (1 - blink * 0.9);
    for (final dx in [-20.0, 20.0]) {
      c.drawOval(Rect.fromCenter(center: Offset(cx + dx, 90), width: 18, height: eyeH), dark);
    }
    // الابتسامة
    final smile = Path()
      ..moveTo(cx - 17, 108)
      ..quadraticBezierTo(cx, 124, cx + 17, 108);
    c.drawPath(
        smile,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.5
          ..strokeCap = StrokeCap.round
          ..color = _accent);
    // الخدّان
    for (final dx in [-34.0, 34.0]) {
      c.drawCircle(Offset(cx + dx, 106), 6, Paint()..color = const Color(0x33A23E18));
    }
    c.restore();

    c.restore();
  }

  /// ذراع من مفصل الكتف: angle بالراديان من الاتجاه الأفقي للخارج، side=+1 يمين/-1 يسار.
  void _arm(Canvas c, Offset shoulder, double angle, int side, Paint fill, Paint dark,
      Paint light) {
    c.save();
    c.translate(shoulder.dx, shoulder.dy);
    c.scale(side.toDouble(), 1);
    c.rotate(angle);
    // العضد + الساعد كقطعة واحدة مستديرة
    final arm = RRect.fromRectAndRadius(
        const Rect.fromLTWH(-8, -9, 66, 18), const Radius.circular(9));
    c.drawRRect(arm, fill);
    // اليد (كف مفتوح)
    c.drawCircle(const Offset(66, 0), 15, light);
    c.drawCircle(const Offset(66, 0), 15, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = _dark);
    for (var i = -1; i <= 1; i++) {
      c.drawCircle(Offset(80 + (i == 0 ? 2 : 0), i * 8.0), 4.5, light);
    }
    c.restore();
  }

  @override
  bool shouldRepaint(covariant _RobotPainter old) => old.t != t;
}
