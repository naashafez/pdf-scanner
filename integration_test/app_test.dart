// اختبارات تعمل على محاكي أندرويد في GitHub Actions:
// تجرّب كل أدوات PDF على ملفات حقيقية، وتفتح كل شاشات التطبيق.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' show PdfPageFormat;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

import 'package:pdf_scanner/l10n/i18n.dart';
import 'package:pdf_scanner/main.dart' as app;
import 'package:pdf_scanner/models/scan_page.dart';
import 'package:pdf_scanner/services/annotation_baker.dart';
import 'package:pdf_scanner/services/app_settings.dart';
import 'package:pdf_scanner/services/image_processor.dart';
import 'package:pdf_scanner/services/pdf_edit.dart';
import 'package:pdf_scanner/services/pdf_service.dart';
import 'package:pdf_scanner/services/pdf_tools.dart';
import 'package:pdf_scanner/services/recent_files.dart';
import 'package:pdf_scanner/services/sfx.dart';
import 'package:pdf_scanner/screens/pdf_reader_screen.dart';
import 'package:pdf_scanner/tools/file_tools.dart';
import 'package:pdf_scanner/tools/tool_kit.dart';
import 'package:pdf_scanner/tools/tools_screen.dart';

Future<String> _makePdf(String name, int pages) async {
  final doc = pw.Document();
  for (var i = 1; i <= pages; i++) {
    doc.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (_) => pw.Center(
        child: pw.Text('$name page $i', style: const pw.TextStyle(fontSize: 40)),
      ),
    ));
  }
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/$name.pdf');
  await f.writeAsBytes(await doc.save());
  return f.path;
}

Future<int> _count(String path) => PdfTools.pageCount(path);

/// ضخ إطارات لمدة محددة (لا ننتظر توقف كل الحركات لأن بعضها مستمر)
Future<void> _settle(WidgetTester tester, {int seconds = 1}) async {
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String a, b;

  setUpAll(() async {
    await pdfrxFlutterInitialize();
    await AppSettings.instance.load();
    await I18n.load('ar');
    await RecentFiles.instance.load();
    AppSettings.instance.onboarded = true;
    a = await _makePdf('alpha', 3);
    b = await _makePdf('beta', 2);
  });

  test('merge', () async {
    final out = await PdfTools.merge([File(a), File(b)], 'merged test');
    expect(await _count(out.path), 5);
  });

  test('merge same file twice', () async {
    final out = await PdfTools.merge([File(a), File(a)], 'merged twice');
    expect(await _count(out.path), 6);
  });

  test('split each / ranges', () async {
    final each = await PdfTools.splitGroups(a, [[1], [2], [3]], 'alpha');
    expect(each.length, 3);
    final groups = PdfTools.parseRanges('1-2, 3', 3)!;
    final ranges = await PdfTools.splitGroups(a, groups, 'alpha r');
    expect(await _count(ranges.first.path), 2);
  });

  test('rotate / delete / organize', () async {
    final r = await PdfTools.rebuild(a, 'rot', (p) => [
          p[0].rotatedBy(PdfPageRotation.clockwise90),
          p[1],
          p[2],
        ]);
    final rd = await PdfDocument.openFile(r.path);
    expect(rd.pages[0].rotation, PdfPageRotation.clockwise90);
    expect(rd.pages[1].rotation, PdfPageRotation.none);
    await rd.dispose();
    final d = await PdfTools.rebuild(a, 'del', (p) => [p[0], p[2]]);
    expect(await _count(d.path), 2);
    final o = await PdfTools.rebuild(a, 'org', (p) => [p[2], p[1], p[0]]);
    final t = await PdfTools.extractText(o.path);
    expect(t.first.contains('page 3'), true);
  });

  test('compress', () async {
    final c = await PdfTools.compress(a, CompressLevel.medium, 'cmp');
    expect(await _count(c.path), 3);
  });

  test('to images jpg/png', () async {
    final jpg = await PdfTools.toImages(File(b));
    expect(jpg.length, 2);
    final png = await PdfTools.toImages(File(b), png: true);
    expect(png.length, 2);
  });

  test('text / word', () async {
    final t = await PdfTools.extractText(a);
    expect(t.first.contains('alpha'), true);
    final w = await PdfTools.toWord(a, 'word test');
    expect(await w.length() > 100, true);
  });

  test('scan pipeline: render, bake, create pdf', () async {
    final jpg = await PdfTools.pageToJpg(await File(a).readAsBytes(), 0);
    final dir = await getTemporaryDirectory();
    final src = File('${dir.path}/src.jpg')..writeAsBytesSync(jpg);
    for (final f in PageFilter.values) {
      await ImageProcessor.render(src.path, filter: f, quarterTurns: 1, fineAngle: 3);
    }
    final base = await ImageProcessor.render(src.path, filter: PageFilter.autoColor);
    final baked = await AnnotationBaker.bake(base, [
      PageAnnotation(type: AnnotationType.text, text: 'مرحبا Test', x: 0.5, y: 0.5, size: 0.05),
    ]);
    final pdf = await PdfService.create([PdfPageInput(baked)], 'scan test');
    expect(await _count(pdf.path), 1);
    final id = await ImageProcessor.composeIdCard(src.path, src.path);
    expect(File(id).existsSync(), true);
  });

  test('signed page replace (sign flow)', () async {
    final doc = await PdfDocument.openFile(a);
    final jpg = await PdfTools.pageToJpg(await File(a).readAsBytes(), 1);
    final single = await PdfDocument.createFromJpegData(jpg,
        width: doc.pages[1].width, height: doc.pages[1].height, sourceName: 'sig');
    final pages = doc.pages.toList();
    pages[1] = single.pages.first;
    final out = await PdfDocument.createNew(sourceName: 'signed');
    out.pages = pages;
    final bytes = await out.encodePdf();
    await out.dispose();
    await single.dispose();
    await doc.dispose();
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/signed.pdf')..writeAsBytesSync(bytes);
    final t = await PdfTools.extractText(f.path);
    expect(t.length, 3);
    expect(t[1].contains('alpha'), false); // الصفحة الثانية صارت صورة
    expect(t[2].contains('alpha'), true);
  });

  test('merge real-world and scanned PDFs', () async {
    final dir = await getTemporaryDirectory();
    final samples = <String>[];
    for (final name in ['dummy.pdf', 'sample.pdf', 'big.pdf', 'arabic.pdf']) {
      try {
        final data = await rootBundle.load('integration_test/samples/$name');
        final f = File('${dir.path}/$name')
          ..writeAsBytesSync(data.buffer.asUint8List());
        samples.add(f.path);
      } catch (_) {}
    }
    // ملف "ممسوح" بالتطبيق (صور)
    final jpg = await PdfTools.pageToJpg(await File(a).readAsBytes(), 0);
    final img = File('${dir.path}/scan.jpg')..writeAsBytesSync(jpg);
    final scanned = await PdfService.create(
        [PdfPageInput(img.path), PdfPageInput(img.path)], 'scanned sample');
    samples.add(scanned.path);
    debugPrint('samples: $samples');
    var total = 0;
    for (final p in samples) {
      total += await _count(p);
    }
    final out = await PdfTools.merge([for (final p in samples) File(p)], 'merge real');
    expect(await _count(out.path), total);
    // ودمج كل ملف مع الممسوح
    for (final p in samples) {
      final m = await PdfTools.merge([File(p), scanned], 'pair');
      expect(await _count(m.path), await _count(p) + 2);
    }
  });

  test('page numbers, watermark, highlights, notes (native edit)', () async {
    final n = await PdfEdit.apply(a, 'numbered', [
      PdfEdit.pageNumbers(withTotal: true),
    ]);
    final t = await PdfTools.extractText(n.path);
    expect(t[0].contains('1 / 3'), true);
    expect(t[2].contains('3 / 3'), true);

    final rgba = Uint8List(40 * 20 * 4)..fillRange(0, 40 * 20 * 4, 128);
    final w = await PdfEdit.apply(a, 'wm', [PdfEdit.watermark(rgba, 40, 20, 0.6, 40)]);
    expect(await _count(w.path), 3);

    final h = await PdfEdit.apply(a, 'hl', [
      PdfEdit.highlights([const HighlightSpec(1, [[100, 500, 300, 460]], 0xFFFFEB3B)]),
      PdfEdit.notes([const NoteSpec(1, 100, 700, 'ملاحظة test')]),
    ]);
    expect(await _count(h.path), 3);
    expect(await h.length() > await File(a).length(), true);
  });

  test('sounds', () async {
    Sfx.tap();
    Sfx.success();
    Sfx.shutter();
    await Future<void>.delayed(const Duration(milliseconds: 500));
  });

  testWidgets('every tool has a translated name', (tester) async {
    for (final c in kLanguages.keys) {
      await I18n.load(c);
      for (final t in allTools()) {
        expect(tr(t.titleKey), isNot(t.titleKey), reason: '$c ${t.titleKey}');
        expect(tr(t.descKey), isNot(t.descKey), reason: '$c ${t.descKey}');
      }
      for (final k in ['tools_g_edit', 'tools_g_organize', 'tools_g_from_pdf', 'tools_g_optimize', 'tools_g_security', 'tools_g_to_pdf']) {
        expect(tr(k), isNot(k), reason: '$c $k');
      }
    }
    await I18n.load('ar');
  });

  testWidgets('open every tab and tool screen', (tester) async {
    await tester.pumpWidget(const app.MyApp());
    await _settle(tester);

    final nav = find.byType(NavigationDestination);
    expect(nav, findsNWidgets(5));
    for (var i = 0; i < 5; i++) {
      await tester.tap(nav.at(i));
      await _settle(tester);
    }

    // تبويب الأدوات: افتح كل أداة ثم ارجع
    await tester.tap(nav.at(2));
    await _settle(tester);
    final tiles = find.byType(InkWell);
    final count = tiles.evaluate().length;
    for (var i = 0; i < count; i++) {
      final t = find.byType(InkWell).at(i);
      await tester.ensureVisible(t);
      await tester.tap(t);
      await _settle(tester);
      final back = find.byType(BackButton);
      if (back.evaluate().isNotEmpty) {
        await tester.tap(back.first);
        await _settle(tester);
      }
    }
  });

  testWidgets('merge tool full UI flow', (tester) async {
    final info = allTools().firstWhere((t) => t.titleKey == 'tool_merge_t');
    await tester.pumpWidget(MaterialApp(
      home: MergeTool(
        info: info,
        initialFiles: [PickedPdf(a, 'alpha.pdf'), PickedPdf(b, 'beta.pdf')],
      ),
    ));
    await _settle(tester);
    await tester.tap(find.byType(FilledButton).last);
    await _settle(tester);
    // نافذة الاسم
    expect(find.byType(TextField), findsOneWidget);
    await tester.tap(find.text(tr('annotate_12')));
    await _settle(tester, seconds: 4);
    // نافذة النتيجة
    expect(find.text(tr('tools_done')), findsOneWidget);
  });

  testWidgets('reader opens a pdf', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (context) {
        return const SizedBox();
      }),
    ));
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    // ignore: unawaited_futures
    nav.push(MaterialPageRoute(builder: (_) => PdfReaderScreen(path: a)));
    await _settle(tester, seconds: 3);
    expect(find.text('1 / 3'), findsOneWidget);
  });
}

