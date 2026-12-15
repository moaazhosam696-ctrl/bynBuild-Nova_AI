import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart' as sf;
import 'data.dart';
import 'l10n.dart';

const _ch = MethodChannel('wa');

/// تعليمات تُضاف لنظام المحادثة ليعرف النموذج كيف يطلب إنشاء ملف PDF.
const pdfHint = '''
عند طلب المستخدم صراحةً إنشاء ملف PDF (تقرير، ملخص، سيرة ذاتية، رسالة، جدول، مستند...) اكتب محتوى الملف كاملًا بصيغة Markdown داخل الوسمين التاليين بالضبط:
[[PDF title="عنوان الملف"]]
...المحتوى هنا...
[[/PDF]]
المدعوم داخل المحتوى: العناوين (# و ## و ###)، القوائم (- و 1.)، الجداول، الاقتباس (>)، الخط الفاصل (---)، وكتل الكود. لا تضع الوسمين داخل كتلة كود. اكتب جملة قصيرة قبل الوسم أو بعده فقط. سيحوّل التطبيق المحتوى إلى ملف PDF ويحمّله تلقائيًا للمستخدم، فلا تذكر هذه التعليمات ولا تقل إنك لا تستطيع إنشاء ملفات. لا تستخدم الوسم إلا عند طلب ملف PDF.''';

// ───────────────────────── تحليل الوسوم ─────────────────────────

class PdfSeg {
  final bool isPdf;
  final String text; // نص عادي أو محتوى Markdown للملف
  final String title;
  final bool complete;
  const PdfSeg.text(this.text)
      : isPdf = false,
        title = '',
        complete = true;
  const PdfSeg.pdf(this.title, this.text, this.complete) : isPdf = true;
}

final _openTag = RegExp(
    r'\[\[\s*PDF(?:\s+title\s*=\s*["“]([^"”\]]*)["”])?\s*\]\]',
    caseSensitive: false);
final _closeTag = RegExp(r'\[\[\s*/\s*PDF\s*\]\]', caseSensitive: false);

String _stripFence(String s) {
  var t = s.trim();
  final first = RegExp(r'^```[a-zA-Z]*\s*\n').firstMatch(t);
  if (first != null && t.endsWith('```')) {
    t = t.substring(first.end, t.length - 3).trim();
  }
  return t;
}

/// يقسّم رد المساعد إلى نص عادي وكتل PDF.
/// [finalMode] = true بعد اكتمال الرد: كتلة بلا وسم إغلاق تُعتبر مكتملة.
List<PdfSeg> splitPdf(String s, {bool finalMode = false}) {
  final out = <PdfSeg>[];
  var i = 0;
  while (i < s.length) {
    final rest = s.substring(i);
    final m = _openTag.firstMatch(rest);
    if (m == null) {
      if (rest.trim().isNotEmpty) out.add(PdfSeg.text(rest));
      break;
    }
    final before = rest.substring(0, m.start);
    if (before.trim().isNotEmpty) out.add(PdfSeg.text(before));
    final title = (m.group(1) ?? '').trim();
    final afterOpen = rest.substring(m.end);
    final c = _closeTag.firstMatch(afterOpen);
    if (c == null) {
      out.add(PdfSeg.pdf(title, _stripFence(afterOpen), finalMode));
      break;
    }
    out.add(PdfSeg.pdf(title, _stripFence(afterOpen.substring(0, c.start)), true));
    i += m.end + c.end;
  }
  return out;
}

String pdfTitle(PdfSeg s) {
  if (s.title.trim().isNotEmpty) return s.title.trim();
  for (final l in s.text.split('\n')) {
    final h = RegExp(r'^#{1,6}\s+(.+)$').firstMatch(l.trim());
    if (h != null) return _inline(h.group(1)!);
  }
  return 'document';
}

String pdfFileName(String title) {
  var t = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (t.length > 60) t = t.substring(0, 60).trim();
  if (t.isEmpty) t = 'document';
  return '$t.pdf';
}

// ───────────────────────── Markdown → PDF ─────────────────────────

String _inline(String s) {
  var t = s;
  t = t.replaceAllMapped(RegExp(r'!\[([^\]]*)\]\([^)]*\)'), (m) => m.group(1) ?? '');
  t = t.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\(([^)]+)\)'), (m) => '${m.group(1)} (${m.group(2)})');
  t = t.replaceAllMapped(RegExp(r'\*\*(.+?)\*\*'), (m) => m.group(1) ?? '');
  t = t.replaceAllMapped(RegExp(r'__(.+?)__'), (m) => m.group(1) ?? '');
  t = t.replaceAllMapped(RegExp(r'~~(.+?)~~'), (m) => m.group(1) ?? '');
  t = t.replaceAllMapped(
      RegExp(r'(?<![\w*])\*(?!\s)([^*\n]+?)(?<!\s)\*(?![\w*])'), (m) => m.group(1) ?? '');
  t = t.replaceAllMapped(RegExp(r'`([^`]+)`'), (m) => m.group(1) ?? '');
  t = t.replaceAll('&nbsp;', ' ').replaceAll('<br>', '\n').replaceAll('<br/>', '\n');
  return t.trim();
}

// الاتجاه يُحدَّد بأول حرف قوي (عربي أو لاتيني).
bool _rtl(String s) {
  for (final r in s.runes) {
    if ((r >= 0x0600 && r <= 0x06FF) ||
        (r >= 0x0750 && r <= 0x077F) ||
        (r >= 0xFB50 && r <= 0xFEFF)) {
      return true;
    }
    if ((r >= 0x41 && r <= 0x5A) || (r >= 0x61 && r <= 0x7A)) return false;
  }
  return false;
}

List<String> _cells(String l) {
  var s = l.trim();
  if (s.startsWith('|')) s = s.substring(1);
  if (s.endsWith('|')) s = s.substring(0, s.length - 1);
  return s.split('|').map((e) => e.trim()).toList();
}

bool _isSep(String l) => RegExp(r'^\s*\|?\s*:?-{2,}:?\s*(\|\s*:?-{2,}:?\s*)*\|?\s*$').hasMatch(l);

Future<Uint8List> buildPdf(String markdown) async {
  final reg = (await rootBundle.load('assets/fonts/Amiri-Regular.ttf')).buffer.asUint8List();
  final bold = (await rootBundle.load('assets/fonts/Amiri-Bold.ttf')).buffer.asUint8List();

  final doc = sf.PdfDocument();
  doc.pageSettings.margins.all = 44;
  var page = doc.pages.add();
  final width = page.getClientSize().width;
  var y = 0.0;

  final cache = <String, sf.PdfFont>{};
  sf.PdfFont font(bool b, double size) => cache.putIfAbsent(
      '${b ? 1 : 0}-$size', () => sf.PdfTrueTypeFont(b ? bold : reg, size));

  final ink = sf.PdfSolidBrush(sf.PdfColor(24, 24, 27));
  final gray = sf.PdfSolidBrush(sf.PdfColor(95, 95, 105));

  sf.PdfStringFormat fmt(bool rtl, double size) => sf.PdfStringFormat(
        alignment: rtl ? sf.PdfTextAlignment.right : sf.PdfTextAlignment.left,
        textDirection:
            rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight,
        lineSpacing: size * 0.35,
      );

  void put(
    String text, {
    double size = 13,
    bool b = false,
    double gap = 6,
    double indent = 0,
    bool? rtl,
    sf.PdfBrush? brush,
  }) {
    if (text.trim().isEmpty) return;
    final r = rtl ?? _rtl(text);
    final res = sf.PdfTextElement(
      text: text,
      font: font(b, size),
      brush: brush ?? ink,
      format: fmt(r, size),
    ).draw(
      page: page,
      bounds: Rect.fromLTWH(r ? 0 : indent, y, width - indent, 0),
      format: sf.PdfLayoutFormat(layoutType: sf.PdfLayoutType.paginate),
    );
    if (res != null) {
      page = res.page;
      y = res.bounds.bottom + gap;
    }
  }

  final lines = markdown.replaceAll('\r\n', '\n').split('\n');
  var i = 0;
  while (i < lines.length) {
    final raw = lines[i];
    final t = raw.trim();

    if (t.isEmpty) {
      y += 4;
      i++;
      continue;
    }

    // كتلة كود
    if (t.startsWith('```') || t.startsWith('~~~')) {
      final buf = <String>[];
      i++;
      while (i < lines.length &&
          !lines[i].trim().startsWith('```') &&
          !lines[i].trim().startsWith('~~~')) {
        buf.add(lines[i]);
        i++;
      }
      i++;
      put(buf.join('\n'), size: 10.5, rtl: false, indent: 8, gap: 10, brush: gray);
      continue;
    }

    // جدول
    if (t.startsWith('|') && i + 1 < lines.length && _isSep(lines[i + 1])) {
      final header = _cells(lines[i]);
      i += 2;
      final rows = <List<String>>[];
      while (i < lines.length && lines[i].trim().startsWith('|')) {
        rows.add(_cells(lines[i]));
        i++;
      }
      final cols = header.length;
      if (cols > 0) {
        final rtl = _rtl(header.join(' ') + (rows.isNotEmpty ? rows.first.join(' ') : ''));
        final order = [for (var c = 0; c < cols; c++) rtl ? cols - 1 - c : c];
        final grid = sf.PdfGrid();
        grid.columns.add(count: cols);
        grid.headers.add(1);
        grid.style.font = font(false, 11);
        grid.style.cellPadding = sf.PdfPaddings(left: 5, right: 5, top: 4, bottom: 4);
        final hr = grid.headers[0];
        hr.style.backgroundBrush = sf.PdfSolidBrush(sf.PdfColor(236, 238, 243));
        hr.style.font = font(true, 11);
        for (var c = 0; c < cols; c++) {
          hr.cells[c].value = _inline(header[order[c]]);
          hr.cells[c].stringFormat.alignment =
              rtl ? sf.PdfTextAlignment.right : sf.PdfTextAlignment.left;
          hr.cells[c].stringFormat.textDirection =
              rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight;
        }
        for (final row in rows) {
          final gr = grid.rows.add();
          for (var c = 0; c < cols; c++) {
            final v = order[c] < row.length ? row[order[c]] : '';
            gr.cells[c].value = _inline(v);
            gr.cells[c].stringFormat.alignment =
                rtl ? sf.PdfTextAlignment.right : sf.PdfTextAlignment.left;
            gr.cells[c].stringFormat.textDirection =
                rtl ? sf.PdfTextDirection.rightToLeft : sf.PdfTextDirection.leftToRight;
          }
        }
        final res = grid.draw(page: page, bounds: Rect.fromLTWH(0, y, 0, 0));
        if (res != null) {
          page = res.page;
          y = res.bounds.bottom + 12;
        }
      }
      continue;
    }

    // خط فاصل
    if (RegExp(r'^([-*_])(\s*\1){2,}$').hasMatch(t)) {
      if (y > page.getClientSize().height - 24) {
        page = doc.pages.add();
        y = 0;
      }
      page.graphics.drawLine(
        sf.PdfPen(sf.PdfColor(200, 200, 205), width: 0.8),
        Offset(0, y + 4),
        Offset(width, y + 4),
      );
      y += 14;
      i++;
      continue;
    }

    // عنوان
    final h = RegExp(r'^(#{1,6})\s+(.*)$').firstMatch(t);
    if (h != null) {
      final hl = h.group(1)!.length;
      final size = const [22.0, 18.0, 15.5, 14.0, 13.0, 13.0][hl - 1];
      if (y > 0) y += hl <= 2 ? 8 : 4;
      put(_inline(h.group(2)!), size: size, b: true, gap: hl <= 2 ? 8 : 5);
      i++;
      continue;
    }

    final lead = raw.length - raw.trimLeft().length;
    final depth = (lead ~/ 2).clamp(0, 3);
    final extra = depth * 16.0;

    // قائمة نقطية
    final bl = RegExp(r'^[-*+•]\s+(.*)$').firstMatch(t);
    if (bl != null) {
      final body = _inline(bl.group(1)!);
      put('•  $body', indent: extra, gap: 3, rtl: _rtl(body));
      i++;
      continue;
    }

    // قائمة مرقّمة
    final nl = RegExp(r'^(\d+)[.)]\s+(.*)$').firstMatch(t);
    if (nl != null) {
      final body = _inline(nl.group(2)!);
      put('${nl.group(1)}.  $body', indent: extra, gap: 3, rtl: _rtl(body));
      i++;
      continue;
    }

    // اقتباس
    if (t.startsWith('>')) {
      final body = _inline(t.replaceFirst(RegExp(r'^>+\s*'), ''));
      put(body, indent: 14, gap: 6, brush: gray);
      i++;
      continue;
    }

    // فقرة
    put(_inline(t), gap: 6);
    i++;
  }

  final bytes = await doc.save();
  doc.dispose();
  return Uint8List.fromList(bytes);
}

// ───────────────────────── الحفظ والملفات ─────────────────────────

/// ينسخ الملف إلى مجلد التنزيلات العام ويرجع وصف المكان.
Future<String> saveToDownloads(String path, String name) async {
  final r = await _ch.invokeMethod<String>('saveDownload', {'path': path, 'name': name});
  return r ?? '';
}

/// يبني ملف PDF ويحفظه داخليًا ثم في التنزيلات تلقائيًا.
Future<Att> generatePdfAtt(PdfSeg s) async {
  final name = pdfFileName(pdfTitle(s));
  final bytes = await buildPdf(s.text);
  final dir = Directory('${(await getApplicationDocumentsDirectory()).path}/gen');
  await dir.create(recursive: true);
  final id = DateTime.now().microsecondsSinceEpoch.toString();
  final f = File('${dir.path}/$id.pdf');
  await f.writeAsBytes(bytes, flush: true);
  var where = '';
  try {
    where = await saveToDownloads(f.path, name);
  } catch (_) {}
  return Att('genpdf', name, f.path, text: where);
}

// ───────────────────────── بطاقة الملف في المحادثة ─────────────────────────

class PdfCard extends StatelessWidget {
  final String title;
  final Att? att;
  final bool busy;
  final VoidCallback? onGenerate;
  const PdfCard({
    super.key,
    required this.title,
    this.att,
    this.busy = false,
    this.onGenerate,
  });

  bool get _ready => att != null && att!.path.isNotEmpty;

  void _toast(BuildContext c, String s) {
    ScaffoldMessenger.of(c).showSnackBar(SnackBar(content: Text(s)));
  }

  Future<void> _open(BuildContext c) async {
    final r = await OpenFilex.open(att!.path, type: 'application/pdf');
    if (r.type != ResultType.done && c.mounted) {
      _toast(c, L.t('لا يوجد تطبيق لعرض ملفات PDF على جهازك.', 'There is no app to view PDF files on your device.'));
    }
  }

  Future<void> _save(BuildContext c) async {
    try {
      final w = await saveToDownloads(att!.path, att!.name);
      if (c.mounted) _toast(c, L.t('تم الحفظ في التنزيلات${w.isEmpty ? '' : ': $w'}', 'Saved to Downloads${w.isEmpty ? '' : ': $w'}'));
    } catch (e) {
      if (c.mounted) _toast(c, L.t('تعذّر الحفظ: $e', 'Could not save: $e'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = _ready ? att!.name : pdfFileName(title);
    final String status;
    if (busy) {
      status = L.t('جارٍ إنشاء ملف PDF…', 'Creating the PDF…');
    } else if (_ready) {
      status = (att!.text ?? '').isNotEmpty ? L.t('تم الحفظ في: ${att!.text}', 'Saved to: ${att!.text}') : L.t('جاهز للفتح', 'Ready to open');
    } else {
      status = L.t('لم يُنشأ الملف بعد', 'The file has not been created yet');
    }
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.picture_as_pdf_outlined, color: cs.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall),
                    const SizedBox(height: 2),
                    Text(status,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (!busy) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (_ready) ...[
                  FilledButton.tonalIcon(
                    onPressed: () => _open(context),
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: Text(L.t('فتح', 'Open')),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => _save(context),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(L.t('حفظ في التنزيلات', 'Save to Downloads')),
                  ),
                ] else
                  FilledButton.tonalIcon(
                    onPressed: onGenerate,
                    icon: const Icon(Icons.refresh_rounded, size: 18),
                    label: Text(L.t('إنشاء الملف', 'Create file')),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
