import 'dart:convert';
import 'dart:typed_data';

/// كاتب ملفات Word (.docx) بسيط: فقرات نصية مع فواصل صفحات.
/// يدعم العربية (اتجاه من اليمين لليسار) تلقائياً لكل فقرة.
class DocxWriter {
  static final _arabic = RegExp(r'[؀-ۿ]');

  static String _esc(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('"', '&quot;')
      // محارف التحكم غير مسموحة في XML
      .replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');

  static String _paragraph(String text) {
    final rtl = _arabic.hasMatch(text);
    final pPr = rtl ? '<w:pPr><w:bidi/><w:jc w:val="right"/></w:pPr>' : '';
    final rPr = rtl ? '<w:rPr><w:rtl/></w:rPr>' : '';
    return '<w:p>$pPr<w:r>$rPr<w:t xml:space="preserve">${_esc(text)}</w:t></w:r></w:p>';
  }

  /// [pages]: نص كل صفحة
  static Uint8List build(List<String> pages) {
    final body = StringBuffer();
    for (var i = 0; i < pages.length; i++) {
      for (final line in pages[i].split('\n')) {
        body.write(_paragraph(line));
      }
      if (i < pages.length - 1) {
        body.write('<w:p><w:r><w:br w:type="page"/></w:r></w:p>');
      }
    }
    final document = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">'
        '<w:body>$body<w:sectPr><w:pgSz w:w="11906" w:h="16838"/>'
        '<w:pgMar w:top="1134" w:right="1134" w:bottom="1134" w:left="1134" w:header="708" w:footer="708" w:gutter="0"/>'
        '</w:sectPr></w:body></w:document>';
    const contentTypes = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
        '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>'
        '<Default Extension="xml" ContentType="application/xml"/>'
        '<Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/>'
        '</Types>';
    const rels = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
        '<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
        '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/>'
        '</Relationships>';
    return _zip({
      '[Content_Types].xml': utf8.encode(contentTypes),
      '_rels/.rels': utf8.encode(rels),
      'word/document.xml': utf8.encode(document),
    });
  }

  // ───── ملف ZIP بدون ضغط (يكفي لملفات Word) ─────

  static final List<int> _crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    return c;
  });

  static int _crc32(List<int> data) {
    var c = 0xFFFFFFFF;
    for (final b in data) {
      c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
    }
    return c ^ 0xFFFFFFFF;
  }

  static Uint8List _zip(Map<String, List<int>> files) {
    final out = BytesBuilder();
    final central = BytesBuilder();
    var offset = 0;

    void u16(BytesBuilder b, int v) => b.add([v & 0xFF, (v >> 8) & 0xFF]);
    void u32(BytesBuilder b, int v) => b.add(
        [v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

    files.forEach((name, data) {
      final nameBytes = utf8.encode(name);
      final crc = _crc32(data);
      final local = BytesBuilder();
      u32(local, 0x04034b50);
      u16(local, 20); // version
      u16(local, 0x0800); // UTF-8 names
      u16(local, 0); // stored
      u16(local, 0);
      u16(local, 0x21); // date
      u32(local, crc);
      u32(local, data.length);
      u32(local, data.length);
      u16(local, nameBytes.length);
      u16(local, 0);
      local.add(nameBytes);
      local.add(data);
      final localBytes = local.toBytes();

      u32(central, 0x02014b50);
      u16(central, 20);
      u16(central, 20);
      u16(central, 0x0800);
      u16(central, 0);
      u16(central, 0);
      u16(central, 0x21);
      u32(central, crc);
      u32(central, data.length);
      u32(central, data.length);
      u16(central, nameBytes.length);
      u16(central, 0);
      u16(central, 0);
      u16(central, 0);
      u16(central, 0);
      u32(central, 0);
      u32(central, offset);
      central.add(nameBytes);

      out.add(localBytes);
      offset += localBytes.length;
    });

    final centralBytes = central.toBytes();
    out.add(centralBytes);
    final end = BytesBuilder();
    u32(end, 0x06054b50);
    u16(end, 0);
    u16(end, 0);
    u16(end, files.length);
    u16(end, files.length);
    u32(end, centralBytes.length);
    u32(end, offset);
    u16(end, 0);
    out.add(end.toBytes());
    return out.toBytes();
  }
}
