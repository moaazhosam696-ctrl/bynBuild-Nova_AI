import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:open_filex/open_filex.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path_provider/path_provider.dart';

// يُحقن تلقائيًا من GitHub Actions (owner/repo).
const githubRepo = String.fromEnvironment('GITHUB_REPO');

class UpdateInfo {
  final int build;
  final String name, notes, url;
  UpdateInfo(this.build, this.name, this.notes, this.url);
}

class UpdateError implements Exception {
  final String msg;
  UpdateError(this.msg);
  @override
  String toString() => msg;
}

Future<String> currentVersion() async {
  final p = await PackageInfo.fromPlatform();
  return '${p.version} (${p.buildNumber})';
}

/// يرجع null إذا كان التطبيق محدّثًا.
Future<UpdateInfo?> checkUpdate() async {
  if (githubRepo.isEmpty) {
    throw UpdateError('هذه النسخة لم تُبنَ عبر GitHub Actions، لذا لا يمكن فحص التحديثات.');
  }
  try {
    final r = await http.get(
      Uri.parse('https://api.github.com/repos/$githubRepo/releases/latest'),
      headers: {'Accept': 'application/vnd.github+json'},
    ).timeout(const Duration(seconds: 20));
    if (r.statusCode == 404) {
      throw UpdateError('لا توجد إصدارات منشورة بعد (تأكد أن المستودع عام).');
    }
    if (r.statusCode != 200) {
      throw UpdateError('تعذّر فحص التحديثات (${r.statusCode}).');
    }
    final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, dynamic>;
    final tag = '${j['tag_name']}';
    final n = int.tryParse(RegExp(r'(\d+)$').firstMatch(tag)?.group(1) ?? '');
    final assets = (j['assets'] as List?) ?? [];
    String? url;
    for (final a in assets) {
      if (a is Map && '${a['name']}'.endsWith('.apk')) {
        url = '${a['browser_download_url']}';
        break;
      }
    }
    if (n == null || url == null) return null;
    final cur = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
    if (n <= cur) return null;
    return UpdateInfo(n, '${j['name'] ?? tag}', '${j['body'] ?? ''}'.trim(), url);
  } on UpdateError {
    rethrow;
  } on SocketException {
    throw UpdateError('لا يوجد اتصال بالإنترنت.');
  } on TimeoutException {
    throw UpdateError('انتهت مهلة الاتصال.');
  } catch (_) {
    throw UpdateError('تعذّر فحص التحديثات.');
  }
}

Future<String> _download(UpdateInfo u, void Function(double) onProgress) async {
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/update.apk');
  final client = http.Client();
  try {
    final res = await client
        .send(http.Request('GET', Uri.parse(u.url)))
        .timeout(const Duration(seconds: 30));
    if (res.statusCode != 200) {
      throw UpdateError('فشل تنزيل التحديث (${res.statusCode}).');
    }
    final total = res.contentLength ?? 0;
    var got = 0;
    final sink = f.openWrite();
    try {
      await for (final c in res.stream.timeout(const Duration(seconds: 60))) {
        sink.add(c);
        got += c.length;
        if (total > 0) onProgress(got / total);
      }
    } finally {
      await sink.close();
    }
    return f.path;
  } on UpdateError {
    rethrow;
  } on SocketException {
    throw UpdateError('انقطع الاتصال أثناء التنزيل.');
  } on TimeoutException {
    throw UpdateError('انتهت مهلة التنزيل.');
  } catch (_) {
    throw UpdateError('فشل تنزيل التحديث.');
  } finally {
    client.close();
  }
}

Future<void> showUpdateDialog(BuildContext context, UpdateInfo u) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _UpdateDialog(u),
  );
}

class _UpdateDialog extends StatefulWidget {
  final UpdateInfo u;
  const _UpdateDialog(this.u);
  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  double? _p;
  String? _err;
  bool _busy = false;

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _err = null;
      _p = null;
    });
    try {
      final path = await _download(widget.u, (p) {
        if (mounted) setState(() => _p = p);
      });
      final r = await OpenFilex.open(path, type: 'application/vnd.android.package-archive');
      if (r.type != ResultType.done) {
        throw UpdateError(
            'تعذّر فتح المثبّت. اسمح للتطبيق بتثبيت التطبيقات من الإعدادات ثم أعد المحاولة.');
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => _err = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final u = widget.u;
    return AlertDialog(
      title: const Text('تحديث جديد متاح'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(u.name),
            if (u.notes.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(u.notes, style: TextStyle(color: cs.onSurfaceVariant)),
            ],
            if (_busy) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(value: _p),
            ],
            if (_err != null) ...[
              const SizedBox(height: 12),
              Text(_err!, style: TextStyle(color: cs.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context),
          child: const Text('لاحقًا'),
        ),
        FilledButton(
          onPressed: _busy ? null : _go,
          child: Text(_err == null ? 'تحديث' : 'إعادة المحاولة'),
        ),
      ],
    );
  }
}
