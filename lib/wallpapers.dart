import 'dart:math' as math;
import 'package:flutter/material.dart';

typedef ScenePaint = void Function(Canvas c, Size s);

/// خلفية جاهزة مرسومة بالكود (بدون ملفات صور خارجية).
class WallDef {
  final String id, cat, ar, en;
  final ScenePaint paint;
  const WallDef(this.id, this.cat, this.ar, this.en, this.paint);
}

class WallCat {
  final String id, ar, en;
  const WallCat(this.id, this.ar, this.en);
}

const kWallCats = <WallCat>[
  WallCat('nature', 'طبيعة', 'Nature'),
  WallCat('cars', 'سيارات', 'Cars'),
  WallCat('anime', 'أنمي', 'Anime'),
];

const kWalls = <WallDef>[
  WallDef('n_lake', 'nature', 'بحيرة الغروب', 'Sunset lake', sceneLake),
  WallDef('n_forest', 'nature', 'غابة ضبابية', 'Misty forest', sceneForest),
  WallDef('n_aurora', 'nature', 'شفق قطبي', 'Aurora', sceneAurora),
  WallDef('n_desert', 'nature', 'كثبان صحراوية', 'Desert dunes', sceneDesert),
  WallDef('c_neon', 'cars', 'طريق النيون', 'Neon road', sceneNeonCar),
  WallDef('c_city', 'cars', 'غروب المدينة', 'City sunset', sceneCityCar),
  WallDef('c_speed', 'cars', 'سرعة', 'Speed', sceneSpeedCar),
  WallDef('a_sakura', 'anime', 'ساكورا وقمر', 'Sakura moon', sceneSakura),
  WallDef('a_tokyo', 'anime', 'ليل طوكيو', 'Tokyo night', sceneTokyo),
  WallDef('a_sky', 'anime', 'سماء وسحب', 'Sky & clouds', sceneSky),
  WallDef('a_stars', 'anime', 'ليلة النجوم', 'Starry night', sceneStarry),
];

WallDef? wallById(String id) {
  for (final w in kWalls) {
    if (w.id == id) return w;
  }
  return null;
}

class WallPainter extends CustomPainter {
  final ScenePaint f;
  const WallPainter(this.f);
  @override
  void paint(Canvas c, Size s) {
    c.save();
    c.clipRect(Offset.zero & s);
    f(c, s);
    c.restore();
  }

  @override
  bool shouldRepaint(covariant WallPainter old) => old.f != f;
}

// ───────────── أدوات رسم مشتركة ─────────────

Paint _fill(Color c) => Paint()..color = c;

Paint _lg(Rect r, List<Color> cols, [List<double>? st]) => Paint()
  ..shader = LinearGradient(
          begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cols, stops: st)
      .createShader(r);

void _sky(Canvas c, Size s, List<Color> cols, [List<double>? st, double? to]) {
  final r = Rect.fromLTRB(0, 0, s.width, to ?? s.height);
  c.drawRect(r, _lg(r, cols, st));
}

void _glowCircle(Canvas c, Offset o, double r, Color col, {double glow = 2.2}) {
  c.drawCircle(
      o,
      r * glow,
      Paint()
        ..shader = RadialGradient(colors: [col.withAlpha(130), col.withAlpha(0)])
            .createShader(Rect.fromCircle(center: o, radius: r * glow)));
  c.drawCircle(o, r, _fill(col));
}

void _stars(Canvas c, Size s, int n, int seed, {double maxY = 0.7}) {
  final r = math.Random(seed);
  for (var i = 0; i < n; i++) {
    c.drawCircle(
        Offset(r.nextDouble() * s.width, r.nextDouble() * s.height * maxY),
        r.nextDouble() * 1.3 + 0.3,
        _fill(Colors.white.withAlpha(70 + r.nextInt(185))));
  }
}

void _hills(Canvas c, Size s, double baseY, double amp, double freq, double ph, Color col) {
  final p = Path()
    ..moveTo(0, s.height)
    ..lineTo(0, baseY);
  for (double x = 0; x <= s.width + 6; x += 6) {
    final t = x / s.width * 2 * math.pi * freq;
    p.lineTo(x, baseY - amp * (math.sin(t + ph) * 0.6 + math.sin(t * 2.3 + ph * 1.7) * 0.4));
  }
  p
    ..lineTo(s.width, s.height)
    ..close();
  c.drawPath(p, _fill(col));
}

void _ridge(Canvas c, Size s, double baseY, double amp, int seed, Color col, {int n = 12}) {
  final r = math.Random(seed);
  final p = Path()
    ..moveTo(0, s.height)
    ..lineTo(0, baseY);
  for (var i = 1; i <= n; i++) {
    final y = baseY - (i.isOdd ? amp * (0.5 + 0.5 * r.nextDouble()) : amp * 0.25 * r.nextDouble());
    p.lineTo(s.width * i / n, y);
  }
  p
    ..lineTo(s.width, s.height)
    ..close();
  c.drawPath(p, _fill(col));
}

void _pines(Canvas c, Size s, double baseY, double h, int n, int seed, Color col) {
  final r = math.Random(seed);
  final p = _fill(col);
  c.drawRect(Rect.fromLTRB(0, baseY, s.width, s.height), p);
  for (var i = 0; i < n; i++) {
    final x = s.width * (i + r.nextDouble() * 0.8) / n;
    final hh = h * (0.7 + r.nextDouble() * 0.6);
    final w = hh * 0.38;
    for (var t = 0; t < 3; t++) {
      final top = baseY - hh + t * hh * 0.28;
      final bw = w * (0.55 + t * 0.3);
      c.drawPath(
          Path()
            ..moveTo(x, top)
            ..lineTo(x - bw, top + hh * 0.42)
            ..lineTo(x + bw, top + hh * 0.42)
            ..close(),
          p);
    }
    c.drawRect(Rect.fromLTWH(x - 2, baseY - hh * 0.08, 4, hh * 0.1), p);
  }
}

void _mist(Canvas c, double y, double h, double w) {
  final r = Rect.fromLTWH(0, y, w, h);
  c.drawRect(
      r,
      _lg(r, [
        Colors.white.withAlpha(0),
        Colors.white.withAlpha(110),
        Colors.white.withAlpha(0),
      ]));
}

void _blurPath(Canvas c, Path p, Color col, double sigma) => c.drawPath(
    p,
    Paint()
      ..color = col
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, sigma));

/// سيارة رياضية جانبية. (x, y) = أسفل-يسار السيارة على الأرض، W = العرض.
void _car(Canvas c, double x, double y, double W, Color body, Color glow, {bool beam = true}) {
  final u = W / 100;
  Offset pt(double a, double b) => Offset(x + a * u, y - b * u);
  final p = Path()
    ..moveTo(pt(2, 9).dx, pt(2, 9).dy)
    ..lineTo(pt(2, 17).dx, pt(2, 17).dy)
    ..lineTo(pt(10, 20).dx, pt(10, 20).dy)
    ..lineTo(pt(28, 22).dx, pt(28, 22).dy)
    ..cubicTo(pt(33, 28).dx, pt(33, 28).dy, pt(38, 33).dx, pt(38, 33).dy, pt(48, 34).dx,
        pt(48, 34).dy)
    ..lineTo(pt(60, 33.5).dx, pt(60, 33.5).dy)
    ..cubicTo(pt(67, 31).dx, pt(67, 31).dy, pt(72, 25).dx, pt(72, 25).dy, pt(78, 22).dx,
        pt(78, 22).dy)
    ..lineTo(pt(94, 19).dx, pt(94, 19).dy)
    ..cubicTo(pt(98, 17.5).dx, pt(98, 17.5).dy, pt(99, 14).dx, pt(99, 14).dy, pt(98, 10).dx,
        pt(98, 10).dy)
    ..lineTo(pt(96, 9).dx, pt(96, 9).dy)
    ..close();

  // وهج سفلي + وهج حول الجسم
  c.drawOval(Rect.fromCenter(center: pt(50, 1), width: 96 * u, height: 6 * u),
      Paint()
        ..color = glow.withAlpha(170)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 8 * u));
  _blurPath(c, p, glow.withAlpha(120), 7 * u);

  // الأضواء الأمامية
  if (beam) {
    final b = Path()
      ..moveTo(pt(98, 15).dx, pt(98, 15).dy)
      ..lineTo(pt(175, 28).dx, pt(175, 28).dy)
      ..lineTo(pt(175, 0).dx, pt(175, 0).dy)
      ..close();
    final bRect = Rect.fromPoints(pt(98, 28), pt(175, 0));
    c.drawPath(
        b,
        Paint()
          ..shader = LinearGradient(colors: [
            const Color(0xFFFFF3C4).withAlpha(150),
            const Color(0xFFFFF3C4).withAlpha(0),
          ]).createShader(bRect));
  }

  // الجسم
  final rect = Rect.fromLTRB(x, y - 35 * u, x + 100 * u, y - 9 * u);
  c.drawPath(
      p,
      _lg(rect, [
        Color.lerp(body, Colors.white, .28)!,
        body,
        Color.lerp(body, Colors.black, .4)!,
      ], const [0, .45, 1]));

  // فتحات العجلات
  c.save();
  c.clipPath(p);
  for (final cx in [22.0, 78.0]) {
    c.drawCircle(pt(cx, 9), 10.8 * u, _fill(const Color(0xFF05050A)));
  }
  c.restore();

  // النافذة
  final win = Path()
    ..moveTo(pt(31, 23.5).dx, pt(31, 23.5).dy)
    ..lineTo(pt(39, 30).dx, pt(39, 30).dy)
    ..lineTo(pt(58, 31).dx, pt(58, 31).dy)
    ..lineTo(pt(68, 25.5).dx, pt(68, 25.5).dy)
    ..close();
  c.drawPath(win, _fill(const Color(0xFF0E1630).withAlpha(235)));
  c.drawLine(pt(42, 29), pt(52, 24.5), Paint()
    ..color = Colors.white.withAlpha(60)
    ..strokeWidth = 1.4 * u
    ..strokeCap = StrokeCap.round);

  // جناح خلفي
  c.drawLine(pt(3, 19.5), pt(11, 23.5), Paint()
    ..color = Color.lerp(body, Colors.black, .5)!
    ..strokeWidth = 2 * u
    ..strokeCap = StrokeCap.round);

  // العجلات
  for (final cx in [22.0, 78.0]) {
    c.drawCircle(pt(cx, 9), 9 * u, _fill(const Color(0xFF0A0A0F)));
    c.drawCircle(pt(cx, 9), 5.4 * u, _fill(const Color(0xFF9AA3B5)));
    c.drawCircle(pt(cx, 9), 4 * u, _fill(const Color(0xFF3B4254)));
    c.drawCircle(pt(cx, 9), 1.5 * u, _fill(const Color(0xFF9AA3B5)));
  }

  // المصباح الأمامي والخلفي
  c.drawOval(Rect.fromCenter(center: pt(96.5, 14.5), width: 4.2 * u, height: 2.2 * u),
      _fill(const Color(0xFFFFF8DC)));
  c.drawCircle(
      pt(2.4, 15.5),
      2.6 * u,
      Paint()
        ..color = const Color(0xFFFF2B2B).withAlpha(200)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 * u));
  c.drawCircle(pt(2.4, 15.5), 1 * u, _fill(const Color(0xFFFF6B6B)));
}

// ───────────── طبيعة ─────────────

void sceneLake(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF2B1B4F), Color(0xFFB24A6B), Color(0xFFFF9A5A), Color(0xFFFFD08A)],
      const [0, .35, .58, .72]);
  _stars(c, s, 50, 1, maxY: .3);
  _glowCircle(c, Offset(w * .5, h * .56), w * .13, const Color(0xFFFFE9B0), glow: 3);
  _ridge(c, s, h * .66, h * .14, 7, const Color(0xFF6A3A6E), n: 9);
  _ridge(c, s, h * .68, h * .10, 11, const Color(0xFF3B2159), n: 11);
  final lake = Rect.fromLTRB(0, h * .68, w, h);
  c.drawRect(lake, _lg(lake, const [Color(0xFF8A4A72), Color(0xFF1E1240)]));
  for (var i = 0; i < 9; i++) {
    c.drawRRect(
        RRect.fromRectAndRadius(
            Rect.fromCenter(
                center: Offset(w * .5, h * .69 + i * h * .022),
                width: w * .26 * (1 - i * .07),
                height: 3),
            const Radius.circular(2)),
        _fill(const Color(0xFFFFD9A0).withAlpha(200 - i * 18)));
  }
}

void sceneForest(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFFF4EBC8), Color(0xFFBFDDB8), Color(0xFF6FA37E)], const [0, .45, 1]);
  _glowCircle(c, Offset(w * .72, h * .2), w * .08, const Color(0xFFFFF6D6), glow: 3.2);
  _hills(c, s, h * .5, h * .06, 1.2, 1, const Color(0xFF9CC7A4));
  _pines(c, s, h * .58, h * .16, 9, 3, const Color(0xFF7DB08B));
  _mist(c, h * .5, h * .14, w);
  _pines(c, s, h * .7, h * .22, 8, 5, const Color(0xFF4E8C66));
  _mist(c, h * .62, h * .14, w);
  _pines(c, s, h * .84, h * .3, 6, 9, const Color(0xFF2B5E45));
  _pines(c, s, h * .98, h * .4, 4, 13, const Color(0xFF123A2B));
}

void sceneAurora(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF040716), Color(0xFF0A2540), Color(0xFF0E4B5A)], const [0, .6, 1]);
  _stars(c, s, 120, 2, maxY: .7);
  const cols = [Color(0xFF3DFFA2), Color(0xFF38C6FF), Color(0xFF9B6BFF)];
  for (var k = 0; k < 3; k++) {
    final base = h * (.22 + k * .08);
    final p = Path()..moveTo(0, base);
    for (double x = 0; x <= w + 8; x += 8) {
      p.lineTo(x, base + math.sin(x / w * math.pi * (2 + k) + k * 1.3) * h * .04);
    }
    p
      ..lineTo(w, base + h * .3)
      ..lineTo(0, base + h * .3)
      ..close();
    c.drawPath(
        p,
        Paint()
          ..shader = LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [cols[k].withAlpha(170), cols[k].withAlpha(0)])
              .createShader(Rect.fromLTRB(0, base - h * .05, w, base + h * .3))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
  }
  _ridge(c, s, h * .78, h * .16, 21, const Color(0xFF0B1B2B), n: 8);
  _ridge(c, s, h * .86, h * .10, 25, const Color(0xFF050B14), n: 10);
  _pines(c, s, h * .96, h * .12, 10, 3, const Color(0xFF02060C));
}

void sceneDesert(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF3B2A6B), Color(0xFFE5688A), Color(0xFFFFB46B), Color(0xFFFFE2A6)],
      const [0, .3, .55, .7]);
  _glowCircle(c, Offset(w * .3, h * .5), w * .12, const Color(0xFFFFF0C2), glow: 3);
  _hills(c, s, h * .62, h * .05, 1.1, .4, const Color(0xFFD98A5C));
  _hills(c, s, h * .7, h * .08, .9, 2, const Color(0xFFC06A45));
  _hills(c, s, h * .8, h * .09, 1.3, 4, const Color(0xFF9E4A33));
  _hills(c, s, h * .92, h * .08, .8, 1, const Color(0xFF6E2F2B));
}

// ───────────── سيارات ─────────────

void _blocks(Canvas c, Size s, double baseY, double minH, double maxH, int seed, Color col,
    {bool windows = false}) {
  final r = math.Random(seed);
  var x = -6.0;
  while (x < s.width) {
    final bw = s.width * (0.07 + r.nextDouble() * 0.08);
    final bh = minH + r.nextDouble() * (maxH - minH);
    c.drawRect(Rect.fromLTWH(x, baseY - bh, bw, bh + 2), _fill(col));
    if (windows) {
      for (double wy = baseY - bh + 8; wy < baseY - 6; wy += 11) {
        for (double wx = x + 5; wx < x + bw - 6; wx += 9) {
          if (r.nextDouble() < .35) {
            final cc = const [Color(0xFFFFE08A), Color(0xFF7DF9FF), Color(0xFFFF7BD5)][r.nextInt(3)];
            c.drawRect(Rect.fromLTWH(wx, wy, 4, 5), _fill(cc.withAlpha(200)));
          }
        }
      }
    }
    x += bw + 2;
  }
}

void sceneNeonCar(Canvas c, Size s) {
  final w = s.width, h = s.height, hz = h * .58;
  _sky(c, s, const [Color(0xFF0B0622), Color(0xFF3A0F5C), Color(0xFFFF2E88)], const [0, .5, 1], hz);
  // الشمس بخطوط
  final sunC = Offset(w * .5, hz - w * .02);
  final sr = w * .24;
  c.saveLayer(Rect.fromLTRB(0, 0, w, hz), Paint());
  c.drawCircle(
      sunC,
      sr,
      Paint()
        ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: const [Color(0xFFFFE86B), Color(0xFFFF3D8B)])
            .createShader(Rect.fromCircle(center: sunC, radius: sr)));
  for (var i = 0; i < 6; i++) {
    final y = sunC.dy - sr * .05 + i * sr * .17;
    c.drawRect(Rect.fromLTRB(0, y, w, y + 2.0 + i * 1.6), Paint()..blendMode = BlendMode.clear);
  }
  c.restore();
  _blocks(c, s, hz, h * .03, h * .09, 31, const Color(0xFF1A0833));
  // الأرضية والشبكة
  final g = Rect.fromLTRB(0, hz, w, h);
  c.drawRect(g, _lg(g, const [Color(0xFF14062B), Color(0xFF05020C)]));
  final line = Paint()
    ..strokeWidth = 1
    ..color = const Color(0xFFFF2E88).withAlpha(120);
  for (var i = 0; i <= 10; i++) {
    final y = hz + (h - hz) * math.pow(i / 10, 2);
    c.drawLine(Offset(0, y), Offset(w, y), line);
  }
  for (var i = -8; i <= 8; i++) {
    c.drawLine(Offset(w / 2, hz), Offset(w / 2 + i * w * .22, h), line);
  }
  // الطريق
  final roadTop = h * .75, roadBot = h * .91;
  c.drawRect(Rect.fromLTRB(0, roadTop, w, roadBot), _fill(const Color(0xFF0A0614)));
  c.drawRect(Rect.fromLTWH(0, roadTop - 1.5, w, 3), _fill(const Color(0xFF38E8FF).withAlpha(220)));
  c.drawRect(Rect.fromLTWH(0, roadBot - 1.5, w, 3), _fill(const Color(0xFFFF2E88).withAlpha(220)));
  for (double x = 10; x < w; x += 46) {
    c.drawRect(Rect.fromLTWH(x, (roadTop + roadBot) / 2 + 12, 24, 3), _fill(Colors.white.withAlpha(150)));
  }
  _car(c, w * .08, h * .87, w * .84, const Color(0xFF2A1B5E), const Color(0xFF38E8FF));
}

void sceneCityCar(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF5B2A86), Color(0xFFFF7E5F), Color(0xFFFEB47B), Color(0xFFFFE3B3)],
      const [0, .3, .5, .66]);
  _glowCircle(c, Offset(w * .6, h * .5), w * .14, const Color(0xFFFFF2C9), glow: 3);
  _blocks(c, s, h * .72, h * .08, h * .3, 5, const Color(0xFF6B3A7A));
  _blocks(c, s, h * .72, h * .05, h * .2, 9, const Color(0xFF2D1B3D), windows: true);
  final road = Rect.fromLTRB(0, h * .72, w, h);
  c.drawRect(road, _lg(road, const [Color(0xFF2A1830), Color(0xFF0E0814)]));
  c.drawRect(Rect.fromLTWH(0, h * .72, w, 4), _fill(const Color(0xFFFFB27A).withAlpha(200)));
  for (double x = 8; x < w; x += 54) {
    c.drawRect(Rect.fromLTWH(x, h * .92, 28, 4), _fill(Colors.white.withAlpha(140)));
  }
  _car(c, w * .08, h * .87, w * .84, const Color(0xFFD62828), const Color(0xFFFF7E5F));
}

void sceneSpeedCar(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF0C0C12), Color(0xFF23252F), Color(0xFF0A0A0E)], const [0, .55, 1]);
  // أشرطة قطرية حمراء
  final stripe = Paint()..color = const Color(0xFFE63946).withAlpha(210);
  c.drawPath(
      Path()
        ..moveTo(0, h * .72)
        ..lineTo(w, h * .52)
        ..lineTo(w, h * .56)
        ..lineTo(0, h * .76)
        ..close(),
      stripe);
  c.drawPath(
      Path()
        ..moveTo(0, h * .79)
        ..lineTo(w, h * .59)
        ..lineTo(w, h * .6)
        ..lineTo(0, h * .8)
        ..close(),
      _fill(Colors.white.withAlpha(180)));
  // خطوط السرعة
  final r = math.Random(8);
  for (var i = 0; i < 46; i++) {
    final y = r.nextDouble() * h;
    final x = r.nextDouble() * w;
    final len = w * (.15 + r.nextDouble() * .5);
    c.drawLine(
        Offset(x, y),
        Offset(x + len, y),
        Paint()
          ..color = Colors.white.withAlpha(20 + r.nextInt(60))
          ..strokeWidth = 0.8 + r.nextDouble() * 1.6
          ..strokeCap = StrokeCap.round);
  }
  final f = Rect.fromLTRB(0, h * .66, w, h);
  c.drawRect(f, _lg(f, const [Color(0xFF15161C), Color(0xFF050507)]));
  _car(c, w * .06, h * .64, w * .88, const Color(0xFFC9D1D9), const Color(0xFF2D9CFF), beam: false);
}

// ───────────── أنمي ─────────────

void _torii(Canvas c, double x, double y0, double ww, Color col) {
  final p = _fill(col);
  final hh = ww * .85;
  for (final d in [-.38, .38]) {
    c.drawRect(Rect.fromLTWH(x + d * ww - ww * .035, y0 - hh, ww * .07, hh), p);
  }
  c.drawRRect(
      RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset(x, y0 - hh - ww * .02), width: ww * 1.25, height: ww * .1),
          Radius.circular(ww * .05)),
      p);
  c.drawRect(Rect.fromCenter(center: Offset(x, y0 - hh * .8), width: ww * .85, height: ww * .06), p);
}

void sceneSakura(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF241657), Color(0xFF8E5BB5), Color(0xFFFFB6C9)], const [0, .55, 1]);
  _stars(c, s, 60, 4, maxY: .4);
  _glowCircle(c, Offset(w * .68, h * .24), w * .17, const Color(0xFFFFF4E0), glow: 2.4);
  _hills(c, s, h * .72, h * .07, .9, 1, const Color(0xFF3A2468));
  _torii(c, w * .3, h * .745, w * .24, const Color(0xFF1B0D38));
  _hills(c, s, h * .84, h * .06, 1.2, 3, const Color(0xFF1A0F3A));
  // الغصن
  final br = Path()
    ..moveTo(-10, h * .07)
    ..cubicTo(w * .2, h * .03, w * .35, h * .16, w * .62, h * .12);
  c.drawPath(
      br,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = const Color(0xFF3A1F2E));
  final m = br.computeMetrics().first;
  final r = math.Random(12);
  for (var i = 0; i < 70; i++) {
    final pos = m.getTangentForOffset(m.length * r.nextDouble())!.position;
    final o = pos + Offset((r.nextDouble() - .5) * 46, (r.nextDouble() - .3) * 40);
    c.drawCircle(o, 3 + r.nextDouble() * 5,
        _fill(Color.lerp(const Color(0xFFFFC2D6), const Color(0xFFFF8FB5), r.nextDouble())!.withAlpha(215)));
  }
  // بتلات متساقطة
  for (var i = 0; i < 38; i++) {
    c.save();
    c.translate(r.nextDouble() * w, h * .1 + r.nextDouble() * h * .85);
    c.rotate(r.nextDouble() * math.pi);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: 7, height: 3.6),
        _fill(const Color(0xFFFFC2D6).withAlpha(170 + r.nextInt(70))));
    c.restore();
  }
}

void sceneTokyo(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF0D0B26), Color(0xFF2A1A4F), Color(0xFF5B2A86)]);
  _stars(c, s, 25, 6, maxY: .3);
  _blocks(c, s, h * .8, h * .14, h * .38, 41, const Color(0xFF1B1440), windows: true);
  _blocks(c, s, h * .8, h * .1, h * .3, 43, const Color(0xFF0A0720), windows: true);
  // لافتات نيون
  final neon = [
    (Rect.fromLTWH(w * .1, h * .48, w * .16, 14), const Color(0xFFFF3D9A)),
    (Rect.fromLTWH(w * .62, h * .56, w * .2, 12), const Color(0xFF38E8FF)),
    (Rect.fromLTWH(w * .36, h * .64, w * .14, 10), const Color(0xFFFFE066)),
  ];
  for (final n in neon) {
    final rr = RRect.fromRectAndRadius(n.$1, const Radius.circular(4));
    c.drawRRect(
        rr,
        Paint()
          ..color = n.$2.withAlpha(190)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9));
    c.drawRRect(rr, _fill(n.$2));
  }
  final g = Rect.fromLTRB(0, h * .8, w, h);
  c.drawRect(g, _lg(g, const [Color(0xFF3B1160), Color(0xFF0B0620)]));
  final r = math.Random(14);
  for (var i = 0; i < 8; i++) {
    c.drawRect(Rect.fromLTWH(r.nextDouble() * w, h * .81 + r.nextDouble() * h * .15, 24 + r.nextDouble() * 50, 2),
        _fill(const Color(0xFFFF6BC1).withAlpha(60 + r.nextInt(80))));
  }
  final rain = Paint()
    ..strokeWidth = 1
    ..color = Colors.white.withAlpha(60);
  for (var i = 0; i < 110; i++) {
    final x = r.nextDouble() * w, y = r.nextDouble() * h;
    c.drawLine(Offset(x, y), Offset(x - 5, y + 22), rain);
  }
}

void _cloud(Canvas c, double x, double y, double k) {
  const parts = [
    [-1.2, .1, .7],
    [-.5, -.2, .9],
    [.4, -.3, 1.0],
    [1.2, 0.0, .75],
    [0.0, .2, 1.0],
  ];
  for (final p in parts) {
    c.drawCircle(Offset(x + p[0] * k, y + p[1] * k + k * .12), p[2] * k * .7,
        _fill(const Color(0xFFBFD9F2)));
  }
  for (final p in parts) {
    c.drawCircle(Offset(x + p[0] * k, y + p[1] * k), p[2] * k * .7, _fill(Colors.white));
  }
}

void sceneSky(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF3A8DDE), Color(0xFF8CC8F5), Color(0xFFE6F4FF)], const [0, .55, 1]);
  _cloud(c, w * .3, h * .2, w * .12);
  _cloud(c, w * .78, h * .12, w * .09);
  _cloud(c, w * .55, h * .42, w * .16);
  _cloud(c, w * .12, h * .56, w * .1);
  _hills(c, s, h * .72, h * .05, 1, 1, const Color(0xFF7BD060));
  // شجرة
  c.drawRect(Rect.fromLTWH(w * .7 - 4, h * .7, 8, h * .1), _fill(const Color(0xFF5B3A29)));
  for (final o in [
    [0.0, -.02, .09],
    [-.06, .02, .07],
    [.06, .02, .07],
    [0.0, .04, .08],
  ]) {
    c.drawCircle(Offset(w * (.7 + o[0]), h * (.66 + o[1])), w * o[2], _fill(const Color(0xFF2F8F3E)));
  }
  _hills(c, s, h * .8, h * .05, 1.3, 2, const Color(0xFF4FB04A));
  _hills(c, s, h * .9, h * .04, .9, 4, const Color(0xFF2F8F3E));
  final r = math.Random(3);
  for (var i = 0; i < 40; i++) {
    c.drawCircle(Offset(r.nextDouble() * w, h * (.8 + r.nextDouble() * .2)), 1.6,
        _fill(i.isEven ? Colors.white : const Color(0xFFFFE066)));
  }
}

void sceneStarry(Canvas c, Size s) {
  final w = s.width, h = s.height;
  _sky(c, s, const [Color(0xFF03030F), Color(0xFF1B1B52), Color(0xFF4A2C7A)], const [0, .6, 1]);
  c.save();
  c.translate(w * .5, h * .35);
  c.rotate(-.5);
  final band = Rect.fromCenter(center: Offset.zero, width: w * 1.8, height: h * .16);
  c.drawRect(
      band,
      Paint()
        ..shader = LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.white.withAlpha(0), Colors.white.withAlpha(55), Colors.white.withAlpha(0)])
            .createShader(band)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
  c.restore();
  _stars(c, s, 230, 5, maxY: .8);
  for (final p in [
    [.15, .1, .45, .2],
    [.6, .06, .9, .17],
    [.3, .34, .5, .41],
  ]) {
    final a = Offset(w * p[0], h * p[1]), b = Offset(w * p[2], h * p[3]);
    c.drawLine(
        a,
        b,
        Paint()
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..shader = LinearGradient(colors: [Colors.white.withAlpha(0), Colors.white]).createShader(Rect.fromPoints(a, b)));
  }
  _hills(c, s, h * .8, h * .05, .8, 2, const Color(0xFF0A0A22));
  // شخص جالس يحمل فانوسًا
  final fx = w * .36, fy = h * .79;
  final dark = _fill(const Color(0xFF04040C));
  c.drawPath(
      Path()
        ..moveTo(fx - w * .035, fy + h * .02)
        ..quadraticBezierTo(fx - w * .03, fy - h * .05, fx, fy - h * .055)
        ..quadraticBezierTo(fx + w * .03, fy - h * .05, fx + w * .035, fy + h * .02)
        ..close(),
      dark);
  c.drawCircle(Offset(fx, fy - h * .07), w * .025, dark);
  final lan = Offset(fx + w * .06, fy - h * .02);
  _glowCircle(c, lan, w * .012, const Color(0xFFFFE08A), glow: 6);
  _hills(c, s, h * .86, h * .04, 1.1, 5, const Color(0xFF04040C));
}
