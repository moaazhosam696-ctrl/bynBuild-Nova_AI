import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// شاشة بداية قصيرة: جملة بالعربية ثم ما يعادلها بالإنجليزية مع نغمة رقيقة.
class IntroPage extends StatefulWidget {
  final VoidCallback onDone;
  const IntroPage({super.key, required this.onDone});
  @override
  State<IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<IntroPage> with TickerProviderStateMixin {
  late final AnimationController _ar =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  late final AnimationController _en =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));
  Timer? _t1, _t2;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _ar.forward();
    _t1 = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) _en.forward();
    });
    _t2 = Timer(const Duration(milliseconds: 4200), _finish);
    _playSound();
  }

  Future<void> _playSound() async {
    try {
      final data = await rootBundle.load('assets/sounds/intro.wav');
      final dir = await getTemporaryDirectory();
      final f = File('${dir.path}/intro.wav');
      await f.writeAsBytes(
        data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        flush: true,
      );
      await const MethodChannel('wa').invokeMethod('playSound', {'path': f.path});
    } catch (_) {
      // الصوت اختياري: أي فشل لا يؤثر على التطبيق
    }
  }

  void _finish() {
    if (_done || !mounted) return;
    _done = true;
    widget.onDone();
  }

  @override
  void dispose() {
    _t1?.cancel();
    _t2?.cancel();
    _ar.dispose();
    _en.dispose();
    super.dispose();
  }

  Widget _reveal(AnimationController c, Widget child) {
    final curved = CurvedAnimation(parent: c, curve: Curves.easeOutCubic);
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(begin: const Offset(0, .25), end: Offset.zero).animate(curved),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: cs.surface,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _finish,
        child: SizedBox.expand(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _reveal(
                  _ar,
                  Container(
                    width: 84,
                    height: 84,
                    decoration:
                        BoxDecoration(color: cs.primaryContainer, shape: BoxShape.circle),
                    child: Icon(Icons.auto_awesome_rounded,
                        size: 40, color: cs.onPrimaryContainer),
                  ),
                ),
                const SizedBox(height: 28),
                _reveal(
                  _ar,
                  Text('كن مميزًا',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          color: cs.primary, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 14),
                _reveal(
                  _en,
                  Text('Be Special',
                      textDirection: TextDirection.ltr,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: cs.onSurfaceVariant, letterSpacing: 1.5)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
