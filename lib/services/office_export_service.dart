import 'dart:convert';
import 'dart:typed_data';

import '../models/notebook.dart';
import '../models/schedule.dart';

class ExportNoteSection {
  const ExportNoteSection({
    required this.title,
    this.meta = '',
    this.body = '',
  });

  final String title;
  final String meta;
  final String body;
}

class ExportSlideData {
  const ExportSlideData({
    required this.title,
    required this.lines,
  });

  final String title;
  final List<String> lines;
}

class ExportDocumentSpec {
  const ExportDocumentSpec({
    required this.title,
    required this.subtitle,
    required this.filenameBase,
    this.columns = const [],
    this.rows = const [],
    this.numericCols = const {},
    this.sections = const [],
    this.slides = const [],
    required this.plainText,
  });

  final String title;
  final String subtitle;
  final String filenameBase;
  final List<String> columns;
  final List<List<String>> rows;
  final Set<int> numericCols;
  final List<ExportNoteSection> sections;
  final List<ExportSlideData> slides;
  final String plainText;
}

/// 纯 Dart OpenXML 文档导出服务：无需额外第三方压缩依赖即可生成标准 Word (.docx)、Excel (.xlsx)、PPT (.pptx)
class OfficeExportService {
  static final List<int> _crcTable = List<int>.generate(256, (i) {
    var c = i;
    for (var j = 0; j < 8; j++) {
      c = (c & 1) != 0 ? (0xEDB88320 ^ (c >>> 1)) : (c >>> 1);
    }
    return c & 0xFFFFFFFF;
  });

  static int _crc32(Uint8List bytes) {
    var c = 0xFFFFFFFF;
    for (var i = 0; i < bytes.length; i++) {
      c = _crcTable[(c ^ bytes[i]) & 0xFF] ^ (c >>> 8);
    }
    return (c ^ 0xFFFFFFFF) & 0xFFFFFFFF;
  }

  static Uint8List _zipStore(List<MapEntry<String, Uint8List>> entries) {
    final builder = BytesBuilder(copy: false);
    final central = BytesBuilder(copy: false);
    var offset = 0;

    for (final entry in entries) {
      final nameBytes = Uint8List.fromList(utf8.encode(entry.key));
      final data = entry.value;
      final crc = _crc32(data);

      final lf = ByteData(30);
      lf.setUint32(0, 0x04034B50, Endian.little);
      lf.setUint16(4, 20, Endian.little);
      lf.setUint16(6, 0x0800, Endian.little);
      lf.setUint16(8, 0, Endian.little);
      lf.setUint16(10, 0, Endian.little);
      lf.setUint16(12, 0x5987, Endian.little);
      lf.setUint32(14, crc, Endian.little);
      lf.setUint32(18, data.length, Endian.little);
      lf.setUint32(22, data.length, Endian.little);
      lf.setUint16(26, nameBytes.length, Endian.little);
      lf.setUint16(28, 0, Endian.little);
      builder.add(lf.buffer.asUint8List());
      builder.add(nameBytes);
      builder.add(data);

      final cf = ByteData(46);
      cf.setUint32(0, 0x02014B50, Endian.little);
      cf.setUint16(4, 20, Endian.little);
      cf.setUint16(6, 20, Endian.little);
      cf.setUint16(8, 0x0800, Endian.little);
      cf.setUint16(10, 0, Endian.little);
      cf.setUint16(12, 0, Endian.little);
      cf.setUint16(14, 0x5987, Endian.little);
      cf.setUint32(16, crc, Endian.little);
      cf.setUint32(20, data.length, Endian.little);
      cf.setUint32(24, data.length, Endian.little);
      cf.setUint16(28, nameBytes.length, Endian.little);
      cf.setUint16(30, 0, Endian.little);
      cf.setUint16(32, 0, Endian.little);
      cf.setUint16(34, 0, Endian.little);
      cf.setUint16(36, 0, Endian.little);
      cf.setUint32(38, 0, Endian.little);
      cf.setUint32(42, offset, Endian.little);
      central.add(cf.buffer.asUint8List());
      central.add(nameBytes);

      offset += 30 + nameBytes.length + data.length;
    }

    final centralBytes = central.toBytes();
    final eocd = ByteData(22);
    eocd.setUint32(0, 0x06054B50, Endian.little);
    eocd.setUint16(4, 0, Endian.little);
    eocd.setUint16(6, 0, Endian.little);
    eocd.setUint16(8, entries.length, Endian.little);
    eocd.setUint16(10, entries.length, Endian.little);
    eocd.setUint32(12, centralBytes.length, Endian.little);
    eocd.setUint32(16, offset, Endian.little);
    eocd.setUint16(20, 0, Endian.little);

    builder.add(centralBytes);
    builder.add(eocd.buffer.asUint8List());
    return builder.toBytes();
  }

  static Uint8List _u8(String s) => Uint8List.fromList(utf8.encode(s));

  static String _xmlEsc(String raw) {
    final cleaned = raw.replaceAll(
      RegExp(r'[\u0000-\u0008\u000B\u000C\u000E-\u001F\uFFFE\uFFFF]'),
      '',
    );
    return cleaned
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&apos;');
  }

  static String _colLetter(int idx) {
    var s = '';
    var x = idx;
    while (x >= 0) {
      s = String.fromCharCode((x % 26) + 65) + s;
      x = (x ~/ 26) - 1;
    }
    return s;
  }

  static String _safeFilename(String title) {
    final clean = title.trim().replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    return clean.isEmpty ? '导出文档' : clean;
  }

  static List<ExportSlideData> _paginateSlides(
    String title,
    List<String> lines, {
    int perSlide = 6,
  }) {
    if (lines.isEmpty) {
      return [ExportSlideData(title: title, lines: const ['暂无内容'])];
    }
    final total = (lines.length / perSlide).ceil();
    final out = <ExportSlideData>[];
    for (var i = 0; i < lines.length; i += perSlide) {
      final end = (i + perSlide).clamp(0, lines.length);
      final part = out.length + 1;
      out.add(
        ExportSlideData(
          title: total > 1 ? '$title ($part/$total)' : title,
          lines: lines.sublist(i, end),
        ),
      );
    }
    return out;
  }

  static Uint8List buildDocxBytes(ExportDocumentSpec spec) {
    String mkP(
      String txt, {
      int size = 22,
      bool bold = false,
      String? color,
      int after = 120,
    }) {
      final b = bold ? '<w:b/>' : '';
      final col = color != null ? '<w:color w:val="$color"/>' : '';
      return '<w:p><w:pPr><w:spacing w:after="$after"/></w:pPr><w:r><w:rPr>$b$col<w:sz w:val="$size"/><w:szCs w:val="$size"/></w:rPr><w:t xml:space="preserve">${_xmlEsc(txt)}</w:t></w:r></w:p>';
    }

    final buf = StringBuffer();
    buf.write(mkP(spec.title, size: 34, bold: true, after: 80));
    buf.write(
      mkP(
        '${spec.subtitle} · 导出时间 ${formatFullDateTime(DateTime.now().millisecondsSinceEpoch)}',
        size: 18,
        color: '6B7280',
        after: 220,
      ),
    );

    if (spec.sections.isNotEmpty) {
      for (final sec in spec.sections) {
        buf.write(
          mkP(sec.title.isEmpty ? '无标题笔记' : sec.title, size: 26, bold: true, after: 60),
        );
        if (sec.meta.isNotEmpty) {
          buf.write(mkP(sec.meta, size: 18, color: '6B7280', after: 80));
        }
        for (final line in sec.body.split(RegExp(r'\r?\n'))) {
          buf.write(mkP(line.isEmpty ? ' ' : line, size: 21, after: 80));
        }
        buf.write(mkP('', size: 16, after: 120));
      }
    } else if (spec.columns.isNotEmpty) {
      final cols = spec.columns;
      final colW = 9000 ~/ cols.length;
      final grid = cols.map((_) => '<w:gridCol w:w="$colW"/>').join();
      final hdr = cols
          .map(
            (h) =>
                '<w:tc><w:tcPr><w:tcW w:w="$colW" w:type="dxa"/><w:shd w:val="clear" w:color="auto" w:fill="F3F4F6"/></w:tcPr>${mkP(h, size: 20, bold: true, after: 40)}</w:tc>',
          )
          .join();
      final rowsXml = spec.rows
          .map(
            (r) =>
                '<w:tr>${List.generate(cols.length, (i) {
                  final v = i < r.length ? r[i] : '';
                  return '<w:tc><w:tcPr><w:tcW w:w="$colW" w:type="dxa"/></w:tcPr>${mkP(v, size: 20, after: 40)}</w:tc>';
                }).join()}</w:tr>',
          )
          .join();
      buf.write(
        '<w:tbl><w:tblPr><w:tblW w:w="9000" w:type="dxa"/><w:tblBorders><w:top w:val="single" w:sz="4" w:space="0" w:color="D1D5DB"/><w:bottom w:val="single" w:sz="4" w:space="0" w:color="D1D5DB"/><w:left w:val="single" w:sz="4" w:space="0" w:color="D1D5DB"/><w:right w:val="single" w:sz="4" w:space="0" w:color="D1D5DB"/><w:insideH w:val="single" w:sz="4" w:space="0" w:color="E5E7EB"/><w:insideV w:val="single" w:sz="4" w:space="0" w:color="E5E7EB"/></w:tblBorders></w:tblPr><w:tblGrid>$grid</w:tblGrid><w:tr>$hdr</w:tr>$rowsXml</w:tbl>',
      );
    }

    final docXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>${buf.toString()}<w:sectPr><w:pgSz w:w="11906" w:h="16838"/></w:sectPr></w:body></w:document>';
    const ctXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/></Types>';
    const relsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>';

    return _zipStore([
      MapEntry('[Content_Types].xml', _u8(ctXml)),
      MapEntry('_rels/.rels', _u8(relsXml)),
      MapEntry('word/document.xml', _u8(docXml)),
    ]);
  }

  static Uint8List buildXlsxBytes(ExportDocumentSpec spec) {
    final cols = spec.columns.isNotEmpty
        ? spec.columns
        : const ['标题', '时间', '内容'];
    final rows = spec.columns.isNotEmpty
        ? spec.rows
        : spec.sections.map((s) => [s.title, s.meta, s.body]).toList();
    final colDefs = List.generate(
      cols.length,
      (i) => '<col min="${i + 1}" max="${i + 1}" width="22" customWidth="1"/>',
    ).join();

    final rowsBuf = StringBuffer();
    rowsBuf.write('<row r="1">');
    for (var c = 0; c < cols.length; c++) {
      rowsBuf.write(
        '<c r="${_colLetter(c)}1" t="inlineStr" s="1"><is><t xml:space="preserve">${_xmlEsc(cols[c])}</t></is></c>',
      );
    }
    rowsBuf.write('</row>');

    for (var rIdx = 0; rIdx < rows.length; rIdx++) {
      final rNum = rIdx + 2;
      final r = rows[rIdx];
      rowsBuf.write('<row r="$rNum">');
      for (var c = 0; c < cols.length; c++) {
        final raw = c < r.length ? r[c] : '';
        final ref = '${_colLetter(c)}$rNum';
        final numVal =
            spec.numericCols.contains(c) ? double.tryParse(raw.trim()) : null;
        if (numVal != null) {
          rowsBuf.write('<c r="$ref" t="n"><v>$numVal</v></c>');
        } else {
          rowsBuf.write(
            '<c r="$ref" t="inlineStr"><is><t xml:space="preserve">${_xmlEsc(raw)}</t></is></c>',
          );
        }
      }
      rowsBuf.write('</row>');
    }

    final sheetXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><cols>$colDefs</cols><sheetData>${rowsBuf.toString()}</sheetData></worksheet>';
    const stylesXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><fonts count="2"><font><sz val="11"/><name val="Arial"/></font><font><b/><sz val="11"/><name val="Arial"/></font></fonts><fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill><fill><patternFill patternType="solid"><fgColor rgb="FFEEF2F7"/></patternFill></fill></fills><borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders><cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs><cellXfs count="2"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/><xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/></cellXfs></styleSheet>';
    const wbXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="导出数据" sheetId="1" r:id="rId1"/></sheets></workbook>';
    const wbRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>';
    const ctXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/><Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.styles+xml"/></Types>';
    const relsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>';

    return _zipStore([
      MapEntry('[Content_Types].xml', _u8(ctXml)),
      MapEntry('_rels/.rels', _u8(relsXml)),
      MapEntry('xl/workbook.xml', _u8(wbXml)),
      MapEntry('xl/_rels/workbook.xml.rels', _u8(wbRels)),
      MapEntry('xl/styles.xml', _u8(stylesXml)),
      MapEntry('xl/worksheets/sheet1.xml', _u8(sheetXml)),
    ]);
  }

  static Uint8List buildPptxBytes(ExportDocumentSpec spec) {
    String mkBox(
      int id,
      int x,
      int y,
      int w,
      int h,
      List<String> lines, {
      int fontSize = 1800,
      bool bold = false,
      String color = '1F2937',
    }) {
      final paras = (lines.isEmpty ? const [' '] : lines)
          .map(
            (l) =>
                '<a:p><a:pPr spcAft="120"/><a:r><a:rPr lang="zh-CN" sz="$fontSize" b="${bold ? 1 : 0}"><a:solidFill><a:srgbClr val="$color"/></a:solidFill></a:rPr><a:t>${_xmlEsc(l)}</a:t></a:r></a:p>',
          )
          .join();
      return '<p:sp><p:nvSpPr><p:cNvPr id="$id" name="Box$id"/><p:cNvSpPr txBox="1"/><p:nvPr/></p:nvSpPr><p:spPr><a:xfrm><a:off x="$x" y="$y"/><a:ext cx="$w" cy="$h"/></a:xfrm><a:prstGeom prst="rect"><a:avLst/></a:prstGeom></p:spPr><p:txBody><a:bodyPr wrap="square"/><a:lstStyle/>$paras</p:txBody></p:sp>';
    }

    String mkSlideXml(String shapes) =>
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sld xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/>$shapes</p:spTree></p:cSld></p:sld>';

    final slideDocs = <String>[
      mkSlideXml(
        mkBox(2, 914400, 1800000, 10363200, 1400000, [spec.title],
                fontSize: 4000, bold: true, color: '111827') +
            mkBox(
              3,
              914400,
              3300000,
              10363200,
              1200000,
              [
                spec.subtitle,
                '导出时间：${formatFullDateTime(DateTime.now().millisecondsSinceEpoch)}',
              ],
              fontSize: 2000,
              color: '6B7280',
            ),
      ),
    ];

    final contentSlides = spec.slides.isNotEmpty
        ? spec.slides
        : [ExportSlideData(title: spec.title, lines: const ['暂无内容'])];
    for (final s in contentSlides) {
      slideDocs.add(
        mkSlideXml(
          mkBox(2, 762000, 520000, 10668000, 820000, [s.title],
                  fontSize: 2800, bold: true, color: '111827') +
              mkBox(3, 762000, 1480000, 10668000, 4800000, s.lines,
                  fontSize: 1800, color: '374151'),
        ),
      );
    }

    const slideRelsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/></Relationships>';
    const themeXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><a:theme xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" name="Simple"><a:themeElements><a:clrScheme name="Simple"><a:dk1><a:srgbClr val="111827"/></a:dk1><a:lt1><a:srgbClr val="FFFFFF"/></a:lt1><a:dk2><a:srgbClr val="374151"/></a:dk2><a:lt2><a:srgbClr val="F3F4F6"/></a:lt2><a:accent1><a:srgbClr val="2563EB"/></a:accent1><a:accent2><a:srgbClr val="16A34A"/></a:accent2><a:accent3><a:srgbClr val="D97706"/></a:accent3><a:accent4><a:srgbClr val="DC2626"/></a:accent4><a:accent5><a:srgbClr val="7C3AED"/></a:accent5><a:accent6><a:srgbClr val="0D9488"/></a:accent6><a:hlink><a:srgbClr val="2563EB"/></a:hlink><a:folHlink><a:srgbClr val="7C3AED"/></a:folHlink></a:clrScheme><a:fontScheme name="Simple"><a:majorFont><a:latin typeface="Arial"/><a:ea typeface="PingFang SC"/><a:cs typeface="Arial"/></a:majorFont><a:minorFont><a:latin typeface="Arial"/><a:ea typeface="PingFang SC"/><a:cs typeface="Arial"/></a:minorFont></a:fontScheme><a:fmtScheme name="Simple"><a:fillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:fillStyleLst><a:lnStyleLst><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln><a:ln w="9525"><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:ln></a:lnStyleLst><a:effectStyleLst><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle><a:effectStyle><a:effectLst/></a:effectStyle></a:effectStyleLst><a:bgFillStyleLst><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill><a:solidFill><a:schemeClr val="phClr"/></a:solidFill></a:bgFillStyleLst></a:fmtScheme></a:themeElements></a:theme>';
    const layoutXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sldLayout xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main" type="blank"><p:cSld name="Blank"><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld></p:sldLayout>';
    const layoutRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="../slideMasters/slideMaster1.xml"/></Relationships>';
    const masterXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:sldMaster xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:cSld><p:bg><p:bgPr><a:solidFill><a:srgbClr val="FFFFFF"/></a:solidFill><a:effectLst/></p:bgPr></p:bg><p:spTree><p:nvGrpSpPr><p:cNvPr id="1" name=""/><p:cNvGrpSpPr/><p:nvPr/></p:nvGrpSpPr><p:grpSpPr/></p:spTree></p:cSld><p:clrMap bg1="lt1" tx1="dk1" bg2="lt2" tx2="dk2" accent1="accent1" accent2="accent2" accent3="accent3" accent4="accent4" accent5="accent5" accent6="accent6" hlink="hlink" folHlink="folHlink"/><p:sldLayoutIdLst><p:sldLayoutId id="2147483649" r:id="rId1"/></p:sldLayoutIdLst></p:sldMaster>';
    const masterRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideLayout" Target="../slideLayouts/slideLayout1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="../theme/theme1.xml"/></Relationships>';

    final sldIds = List.generate(
      slideDocs.length,
      (i) => '<p:sldId id="${256 + i}" r:id="rId${i + 3}"/>',
    ).join();
    final presXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><p:presentation xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships" xmlns:p="http://schemas.openxmlformats.org/presentationml/2006/main"><p:sldMasterIdLst><p:sldMasterId id="2147483648" r:id="rId1"/></p:sldMasterIdLst><p:sldIdLst>$sldIds</p:sldIdLst><p:sldSz cx="12192000" cy="6858000" type="screen16x9"/><p:notesSz cx="6858000" cy="9144000"/></p:presentation>';
    final slideRelsEntries = List.generate(
      slideDocs.length,
      (i) =>
          '<Relationship Id="rId${i + 3}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slide" Target="slides/slide${i + 1}.xml"/>',
    ).join();
    final presRels =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/slideMaster" Target="slideMasters/slideMaster1.xml"/><Relationship Id="rId2" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/theme" Target="theme/theme1.xml"/>$slideRelsEntries</Relationships>';
    final slideOverrides = List.generate(
      slideDocs.length,
      (i) =>
          '<Override PartName="/ppt/slides/slide${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slide+xml"/>',
    ).join();
    final ctXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/ppt/presentation.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.presentation.main+xml"/><Override PartName="/ppt/slideMasters/slideMaster1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideMaster+xml"/><Override PartName="/ppt/slideLayouts/slideLayout1.xml" ContentType="application/vnd.openxmlformats-officedocument.presentationml.slideLayout+xml"/><Override PartName="/ppt/theme/theme1.xml" ContentType="application/vnd.openxmlformats-officedocument.theme+xml"/>$slideOverrides</Types>';
    const relsXml =
        '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="ppt/presentation.xml"/></Relationships>';

    final entries = <MapEntry<String, Uint8List>>[
      MapEntry('[Content_Types].xml', _u8(ctXml)),
      MapEntry('_rels/.rels', _u8(relsXml)),
      MapEntry('ppt/presentation.xml', _u8(presXml)),
      MapEntry('ppt/_rels/presentation.xml.rels', _u8(presRels)),
      MapEntry('ppt/slideMasters/slideMaster1.xml', _u8(masterXml)),
      MapEntry('ppt/slideMasters/_rels/slideMaster1.xml.rels', _u8(masterRels)),
      MapEntry('ppt/slideLayouts/slideLayout1.xml', _u8(layoutXml)),
      MapEntry('ppt/slideLayouts/_rels/slideLayout1.xml.rels', _u8(layoutRels)),
      MapEntry('ppt/theme/theme1.xml', _u8(themeXml)),
    ];
    for (var i = 0; i < slideDocs.length; i++) {
      entries.add(MapEntry('ppt/slides/slide${i + 1}.xml', _u8(slideDocs[i])));
      entries.add(MapEntry('ppt/slides/_rels/slide${i + 1}.xml.rels', _u8(slideRelsXml)));
    }
    return _zipStore(entries);
  }

  static ExportDocumentSpec fromNotebook(
    Notebook book, {
    Set<String>? selectedIds,
  }) {
    final base = _safeFilename(book.title);
    switch (book.type) {
      case NotebookType.vault:
        final items = selectedIds == null
            ? book.secretEntries
            : book.secretEntries.where((s) => selectedIds.contains(s.id)).toList();
        final rows = items
            .map((s) => [
                  s.secret,
                  s.label.isEmpty ? '-' : s.label,
                  s.used ? '已使用' : '未使用',
                  formatFullDateTime(s.createdAt),
                ])
            .toList();
        final lines = List.generate(
          items.length,
          (i) =>
              '${i + 1}. ${items[i].secret}${items[i].label.isEmpty ? '' : ' (${items[i].label})'} [${items[i].used ? '已使用' : '未使用'}]',
        );
        return ExportDocumentSpec(
          title: book.title,
          subtitle: '密钥本 · 共 ${items.length} 条记录',
          filenameBase: base,
          columns: const ['密钥 / 卡密', '备注说明', '状态', '放入时间'],
          rows: rows,
          slides: _paginateSlides(book.title, lines, perSlide: 7),
          plainText: '${book.title}（${items.length} 条）\n${lines.join('\n')}',
        );

      case NotebookType.account:
        final rows = <List<String>>[];
        final lines = <String>[];
        for (final g in book.accountGroups) {
          for (final c in g.credentials) {
            if (selectedIds != null && !selectedIds.contains(c.id)) continue;
            rows.add([
              g.platform,
              g.siteUrl.isEmpty ? '-' : g.siteUrl,
              c.username,
              c.password,
            ]);
            lines.add(
              '${g.platform}${g.siteUrl.isEmpty ? '' : ' (${g.siteUrl})'} | 账号: ${c.username} | 密码: ${c.password}',
            );
          }
        }
        return ExportDocumentSpec(
          title: book.title,
          subtitle: '账号本 · 共 ${rows.length} 条账号',
          filenameBase: base,
          columns: const ['平台/软件', '网址', '账号', '密码'],
          rows: rows,
          slides: _paginateSlides(book.title, lines, perSlide: 6),
          plainText: '${book.title}（${rows.length} 条）\n${lines.join('\n')}',
        );

      case NotebookType.ledger:
        final items = selectedIds == null
            ? book.ledgerEntries
            : book.ledgerEntries.where((e) => selectedIds.contains(e.id)).toList();
        final rows = items
            .map((e) => [
                  formatFullDateTime(e.createdAt),
                  e.isExpense ? '支出' : '收入',
                  e.category,
                  e.amount.toStringAsFixed(2),
                  e.remark.isEmpty ? '-' : e.remark,
                ])
            .toList();
        final lines = items
            .map(
              (e) =>
                  '${e.isExpense ? '-' : '+'}¥${e.amount.toStringAsFixed(2)} · ${e.category}${e.remark.isEmpty ? '' : ' (${e.remark})'} · ${formatRelativeTime(e.createdAt)}',
            )
            .toList();
        return ExportDocumentSpec(
          title: book.title,
          subtitle: '记账本 · 共 ${items.length} 笔流水',
          filenameBase: base,
          columns: const ['时间', '类型', '分类', '金额(元)', '备注'],
          numericCols: const {3},
          rows: rows,
          slides: _paginateSlides(book.title, lines, perSlide: 7),
          plainText: '${book.title}（${items.length} 笔）\n${lines.join('\n')}',
        );

      case NotebookType.reminder:
        final items = selectedIds == null
            ? book.reminderEntries
            : book.reminderEntries.where((r) => selectedIds.contains(r.id)).toList();
        final rows = items
            .map((r) => [
                  r.title,
                  r.cycle.label,
                  r.remindTime.isEmpty ? '-' : r.remindTime,
                  '${r.streak}',
                  r.note.isEmpty ? '-' : r.note,
                ])
            .toList();
        final lines = items
            .map(
              (r) =>
                  '• ${r.title}（${r.cycle.label} ${r.remindTime}）${r.note.isEmpty ? '' : ' - ${r.note}'}',
            )
            .toList();
        return ExportDocumentSpec(
          title: book.title,
          subtitle: '生活提醒 · 共 ${items.length} 项',
          filenameBase: base,
          columns: const ['提醒事项', '重复周期', '时间', '连续次数', '备注'],
          numericCols: const {3},
          rows: rows,
          slides: _paginateSlides(book.title, lines, perSlide: 7),
          plainText: '${book.title}（${items.length} 项）\n${lines.join('\n')}',
        );

      case NotebookType.vocab:
        final items = selectedIds == null
            ? book.vocabEntries
            : book.vocabEntries.where((v) => selectedIds.contains(v.id)).toList();
        final rows = items
            .map((v) => [v.word, v.phonetic, v.meaning])
            .toList();
        final lines = items
            .map(
              (v) =>
                  '${v.word}${v.phonetic.isEmpty ? '' : '  ${v.phonetic}'}${v.meaning.isEmpty ? '' : '  —  ${v.meaning}'}',
            )
            .toList();
        return ExportDocumentSpec(
          title: book.title,
          subtitle: '英语本 · 共 ${items.length} 条词汇',
          filenameBase: base,
          columns: const ['英文单词/短句', '音标', '中文释义'],
          rows: rows,
          slides: _paginateSlides(book.title, lines, perSlide: 7),
          plainText: '${book.title}（${items.length} 词）\n${lines.join('\n')}',
        );

      case NotebookType.note:
        final notes = selectedIds == null
            ? book.notes
            : book.notes.where((n) => selectedIds.contains(n.id)).toList();
        final sections = notes
            .map(
              (n) => ExportNoteSection(
                title: n.displayTitle,
                meta: '更新于 ${formatFullDateTime(n.updatedAt)}',
                body: n.content,
              ),
            )
            .toList();
        final slides = <ExportSlideData>[];
        for (final n in notes) {
          final bodyLines = n.content
              .split(RegExp(r'\r?\n'))
              .where((l) => l.trim().isNotEmpty)
              .toList();
          slides.addAll(
            _paginateSlides(
              n.displayTitle,
              bodyLines.isEmpty ? const ['（空笔记）'] : bodyLines,
              perSlide: 7,
            ),
          );
        }
        return ExportDocumentSpec(
          title: book.title,
          subtitle: '笔记本 · 共 ${notes.length} 篇',
          filenameBase: base,
          sections: sections,
          slides: slides,
          plainText:
              '${book.title}（${notes.length} 篇）\n\n${notes.map((n) => '【${n.displayTitle}】\n${n.content}').join('\n\n')}',
        );
    }
  }

  static ExportDocumentSpec fromNote(Notebook book, NoteItem note) {
    return fromNotebook(
      book.copyWith(title: note.displayTitle, notes: [note]),
    );
  }

  static ExportDocumentSpec fromCourses(List<CourseItem> courses, int week) {
    final sorted = [...courses]
      ..sort((a, b) {
        final cmp = a.weekday.compareTo(b.weekday);
        return cmp != 0 ? cmp : a.startSection.compareTo(b.startSection);
      });
    final rows = sorted
        .map((c) => [
              c.weekdayLabel,
              '第${c.sectionLabel}',
              c.name,
              c.location.isEmpty ? '-' : c.location,
              c.teacher.isEmpty ? '-' : c.teacher,
              '${c.startWeek}-${c.endWeek}周',
            ])
        .toList();
    final lines = sorted
        .map(
          (c) =>
              '${c.weekdayLabel} ${c.sectionLabel} · ${c.name}${c.location.isEmpty ? '' : ' @${c.location}'}',
        )
        .toList();
    return ExportDocumentSpec(
      title: '第 $week 周课程表',
      subtitle: '共 ${sorted.length} 门课程',
      filenameBase: '课程表_第$week周',
      columns: const ['星期', '节次', '课程名称', '教室', '老师', '周次'],
      rows: rows,
      slides: _paginateSlides('第 $week 周课程表', lines, perSlide: 7),
      plainText: '课程表（共 ${sorted.length} 门课）\n${lines.join('\n')}',
    );
  }

  static ExportDocumentSpec fromTodos(
    List<TodoItem> todos, {
    Set<String>? selectedIds,
  }) {
    final items = selectedIds == null
        ? todos
        : todos.where((t) => selectedIds.contains(t.id)).toList();
    final rows = items
        .map((t) => [
              t.title,
              t.done ? '已完成' : '未完成',
              t.dueLabel.isEmpty ? '-' : t.dueLabel,
              t.reminderLabel.isEmpty ? '-' : t.reminderLabel,
            ])
        .toList();
    final lines = List.generate(
      items.length,
      (i) =>
          '${i + 1}. [${items[i].done ? '✓' : ' '}] ${items[i].title}${items[i].dueLabel.isEmpty ? '' : ' (${items[i].dueLabel})'}',
    );
    return ExportDocumentSpec(
      title: '待办清单',
      subtitle: '共 ${items.length} 项待办',
      filenameBase: '待办清单',
      columns: const ['待办事项', '状态', '截止时间', '提醒'],
      rows: rows,
      slides: _paginateSlides('待办清单', lines, perSlide: 7),
      plainText: '待办清单（${items.length} 项）\n${lines.join('\n')}',
    );
  }
}
