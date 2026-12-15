import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'data.dart';
import 'l10n.dart';

/// بيئة لينكس (Alpine) داخل التطبيق عبر proot. يستخدمها الوكيل.
/// الملفات الثنائية (libproot.so …) تُضاف أثناء البناء؛ إن غابت تُعتبر الميزة غير متوفرة.
class LinuxEnv {
  static const _ch = MethodChannel('wa');
  static const _urls = [
    'https://dl-cdn.alpinelinux.org/alpine/v3.20/releases/aarch64/alpine-minirootfs-3.20.3-aarch64.tar.gz',
    'https://dl-cdn.alpinelinux.org/alpine/v3.19/releases/aarch64/alpine-minirootfs-3.19.4-aarch64.tar.gz',
  ];
  static String? _nd;

  static Future<String> _nativeDir() async {
    if (_nd != null) return _nd!;
    try {
      _nd = await _ch.invokeMethod<String>('nativeDir') ?? '';
    } catch (_) {
      _nd = '';
    }
    return _nd!;
  }

  static Future<bool> available() async {
    final d = await _nativeDir();
    return d.isNotEmpty &&
        File('$d/libproot.so').existsSync() &&
        File('$d/libproot_loader.so').existsSync();
  }

  static Future<Directory> _base() async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/linux');
    if (!d.existsSync()) d.createSync(recursive: true);
    return d;
  }

  static Future<Directory> _root() async => Directory('${(await _base()).path}/alpine');

  static Future<bool> installed() async =>
      File('${(await _root()).path}/bin/busybox').existsSync();

  /// تنزيل وتثبيت نظام Alpine الأساسي (حوالي 3 MB).
  static Future<void> install(void Function(String) log) async {
    if (await installed()) return;
    final base = await _base();
    final root = await _root();
    final tgz = File('${base.path}/rootfs.tar.gz');
    Object? lastErr;
    var ok = false;
    for (final u in _urls) {
      final c = http.Client();
      try {
        final res = await c.send(http.Request('GET', Uri.parse(u))).timeout(const Duration(seconds: 30));
        if (res.statusCode != 200) {
          lastErr = 'HTTP ${res.statusCode}';
          continue;
        }
        final out = tgz.openWrite();
        try {
          await res.stream.timeout(const Duration(seconds: 60)).pipe(out);
        } finally {
          try {
            await out.close();
          } catch (_) {}
        }
        if (tgz.lengthSync() > 1 << 20) {
          ok = true;
          break;
        }
      } catch (e) {
        lastErr = e;
      } finally {
        c.close();
      }
    }
    if (!ok) throw ApiError(L.t('تعذّر تنزيل نظام لينكس. تحقق من الإنترنت. ($lastErr)', 'Could not download Linux. Check your internet. ($lastErr)'));
    log(L.t('📦 فك الضغط…', '📦 Extracting…'));
    if (root.existsSync()) root.deleteSync(recursive: true);
    root.createSync(recursive: true);
    ProcessResult r;
    try {
      r = await Process.run('/system/bin/tar', ['-xzf', tgz.path, '-C', root.path]);
    } catch (_) {
      r = await Process.run('tar', ['-xzf', tgz.path, '-C', root.path]);
    }
    if (!File('${root.path}/bin/busybox').existsSync()) {
      throw ApiError('فشل فك ضغط نظام لينكس: ${('${r.stderr}').trim()}');
    }
    for (final d in ['tmp', 'root', 'dev', 'proc', 'sys', 'etc']) {
      Directory('${root.path}/$d').createSync(recursive: true);
    }
    File('${root.path}/etc/resolv.conf')
        .writeAsStringSync('nameserver 8.8.8.8\nnameserver 1.1.1.1\n');
    try {
      tgz.deleteSync();
    } catch (_) {}
    log(L.t('✅ تم تثبيت Alpine Linux', '✅ Alpine Linux installed'));
  }

  /// يشغّل أمرًا داخل بيئة لينكس ويعيد العملية لقراءة المخرجات مباشرة.
  static Future<Process> spawn(String cmd, {String cwd = '/root'}) async {
    final nd = await _nativeDir();
    final root = await _root();
    final tmp = Directory('${(await getTemporaryDirectory()).path}/proot');
    if (!tmp.existsSync()) tmp.createSync(recursive: true);
    return Process.start(
      '$nd/libproot.so',
      [
        '--kill-on-exit',
        '-0',
        '--link2symlink',
        '-r', root.path,
        '-b', '/dev',
        '-b', '/proc',
        '-b', '/sys',
        '-w', cwd,
        '/usr/bin/env', '-i',
        'HOME=/root',
        'USER=root',
        'TERM=xterm',
        'LANG=C.UTF-8',
        'PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin',
        '/bin/sh', '-c', cmd,
      ],
      environment: {
        'PROOT_TMP_DIR': tmp.path,
        'PROOT_LOADER': '$nd/libproot_loader.so',
        'PROOT_NO_SECCOMP': '1',
        'LD_LIBRARY_PATH': '$nd:/system/lib64',
      },
    );
  }

  /// حذف نظام لينكس بالكامل (لإعادة التثبيت من الصفر).
  static Future<void> remove() async {
    final r = await _root();
    if (r.existsSync()) r.deleteSync(recursive: true);
  }

  /// ينفّذ أمرًا داخل بيئة لينكس ويعيد (رمز الخروج + المخرجات) كنص.
  static Future<String> run(String cmd, {int timeoutSec = 120}) async {
    final p = await spawn(cmd);
    try {
      await p.stdin.close();
    } catch (_) {}
    final sb = StringBuffer();
    void sink(List<int> d) {
      if (sb.length < 40000) {
        sb.write(const Utf8Decoder(allowMalformed: true).convert(d));
      }
    }

    final s1 = p.stdout.listen(sink, onError: (_) {});
    final s2 = p.stderr.listen(sink, onError: (_) {});
    var timedOut = false;
    int code;
    try {
      code = await p.exitCode.timeout(Duration(seconds: timeoutSec.clamp(5, 300).toInt()));
    } on TimeoutException {
      timedOut = true;
      p.kill();
      await Future<void>.delayed(const Duration(seconds: 1));
      p.kill(ProcessSignal.sigkill);
      code = -1;
    }
    await Future<void>.delayed(const Duration(milliseconds: 150));
    await s1.cancel();
    await s2.cancel();
    var out = sb.toString().trim();
    if (out.length > 6000) {
      out = '${out.substring(0, 2000)}\n…[تم اختصار المخرجات]…\n${out.substring(out.length - 4000)}';
    }
    final head = timedOut ? 'انتهت المهلة ($timeoutSec ث) وأُوقف الأمر.' : 'رمز الخروج: $code';
    return '$head\n${out.isEmpty ? '(لا مخرجات)' : out}';
  }
}
