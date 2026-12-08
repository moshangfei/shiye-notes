import 'dart:math';
import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../models/schedule.dart';

/// 离线 OCR 识别到的单个文字行或词元及坐标框
class OcrTextLine {
  const OcrTextLine({
    required this.text,
    required this.box,
  });

  final String text;
  final Rect box;

  double get cx => box.center.dx;
  double get cy => box.center.dy;
}

/// 离线课表识图返回结果（含结构化课程列表、原始文字兜底与错误提示）
class ScheduleOcrOutcome {
  const ScheduleOcrOutcome({
    this.courses = const [],
    this.rawText = '',
    this.errorMessage,
    this.cancelled = false,
  });

  final List<CourseItem> courses;
  final String rawText;
  final String? errorMessage;
  final bool cancelled;
}

/// 手机端免密钥离线课表识图服务（基于端侧 ML Kit 中文 OCR + 二维网格按列分割解析）
class ScheduleOcrService {
  static Future<ScheduleOcrOutcome> pickAndRecognize({
    required String Function() nextId,
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: source,
        imageQuality: 95,
        maxWidth: 2000,
      );
      if (file == null) return const ScheduleOcrOutcome(cancelled: true);

      final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
      try {
        final inputImage = InputImage.fromFilePath(file.path);
        final recognized = await recognizer.processImage(inputImage);

        final lines = <OcrTextLine>[];
        final elements = <OcrTextLine>[];
        double maxX = 1;
        double maxY = 1;

        for (final block in recognized.blocks) {
          for (final line in block.lines) {
            final lineBox = line.boundingBox;
            maxX = max(maxX, lineBox.right);
            maxY = max(maxY, lineBox.bottom);
            if (line.text.trim().isNotEmpty) {
              lines.add(OcrTextLine(text: line.text.trim(), box: lineBox));
            }
            if (line.elements.isEmpty) {
              if (line.text.trim().isNotEmpty) {
                elements.add(OcrTextLine(text: line.text.trim(), box: lineBox));
              }
            } else {
              for (final el in line.elements) {
                final b = el.boundingBox;
                maxX = max(maxX, b.right);
                maxY = max(maxY, b.bottom);
                if (el.text.trim().isNotEmpty) {
                  elements.add(OcrTextLine(text: el.text.trim(), box: b));
                }
              }
            }
          }
        }

        var courses = ScheduleGridOcrParser.parse(
          lines: lines,
          elements: elements,
          imageWidth: maxX,
          imageHeight: maxY,
          nextId: nextId,
        );
        final rawText = recognized.text.trim();
        if (courses.isEmpty && rawText.isNotEmpty) {
          courses = ScheduleParser.parse(rawText, nextId);
        }

        return ScheduleOcrOutcome(
          courses: courses,
          rawText: rawText,
        );
      } finally {
        await recognizer.close();
      }
    } catch (e) {
      return ScheduleOcrOutcome(errorMessage: '拍照或识图失败：$e');
    }
  }
}

/// 二维课表网格解析器：
/// 1) 识别星期表头 + 过滤其下方的日期副行（如 12-07..12-13）
/// 2) 按列分界线先切分细粒度词元再同行拼接，彻底杜绝跨列串课
/// 3) 基于节次坐标（支持 1-12 节）+ 教室行切分换行课程全名
class ScheduleGridOcrParser {
  static final RegExp _dateLikeRe = RegExp(
    r'^(20\d{2}[-/\.])?\d{1,2}[-/\.]\d{1,2}(?:[/~-]\d{1,2}[-/\.]\d{1,2})?$|^\d{1,2}月\d{1,2}日?$',
  );
  static final RegExp _timeLikeRe = RegExp(r'^\d{1,2}[:：]\d{2}$');
  static final RegExp _chromeRe = RegExp(
    r'^(教学管理.*|周课表|学期课表|其他课表|第\d+周.*|课表|星期|节次|\d{1,2}月)$',
  );
  static final RegExp _locRe = RegExp(
    r'^[@＠]|[主教综理信文实图阶A-Za-z][A-Za-z]?-?\d{3,4}|^[A-Za-z]-?\d{3,4}|^\d{3,4}[A-Za-z]?$|教[A-Za-z]?\d|实验|报告厅|体育馆|操场|教学楼|信息楼|博学楼|理科楼|综合楼|[A-Za-z]区\d',
  );
  static final RegExp _weekTagRe = RegExp(r'^\d{1,2}[-~]\d{1,2}周');

  static List<CourseItem> parse({
    required List<OcrTextLine> lines,
    List<OcrTextLine>? elements,
    required double imageWidth,
    required double imageHeight,
    required String Function() nextId,
  }) {
    if (lines.isEmpty || imageWidth <= 0 || imageHeight <= 0) return const [];

    final headerPool = [
      ...lines,
      if (elements != null) ...elements,
    ].where((e) => e.cy < imageHeight * 0.42).toList();

    final dayMatchers = <(int, RegExp)>[
      (1, RegExp(r'周一|星期一|礼拜一|Mon|^一$')),
      (2, RegExp(r'周二|星期二|礼拜二|Tue|^二$')),
      (3, RegExp(r'周三|星期三|礼拜三|Wed|^三$')),
      (4, RegExp(r'周四|星期四|礼拜四|Thu|^四$')),
      (5, RegExp(r'周五|星期五|礼拜五|Fri|^五$')),
      (6, RegExp(r'周六|星期六|礼拜六|Sat|^六$')),
      (7, RegExp(r'周日|周天|星期日|星期天|Sun|^日$')),
    ];

    final colCenters = <int, double>{};
    double headerBottom = imageHeight * 0.12;

    // 优先使用单独匹配的词元/短行定位各列中心
    for (final item in headerPool) {
      final matchedDays = <(int, Match)>[];
      for (final (wd, re) in dayMatchers) {
        final m = re.firstMatch(item.text);
        if (m != null) matchedDays.add((wd, m));
      }
      if (matchedDays.length == 1) {
        final wd = matchedDays.first.$1;
        colCenters.putIfAbsent(wd, () => item.cx);
        headerBottom = max(headerBottom, item.box.bottom + 2);
      } else if (matchedDays.length >= 2 && item.text.isNotEmpty) {
        // ML Kit 把多个星期合并成同一行时，按匹配字符在文本框中的比例插值中心 X
        headerBottom = max(headerBottom, item.box.bottom + 2);
        for (final (wd, m) in matchedDays) {
          final ratio = (m.start + m.end) / (2.0 * item.text.length);
          colCenters.putIfAbsent(
            wd,
            () => item.box.left + item.box.width * ratio,
          );
        }
      }
    }

    // 线性拟合补全未识别到的列中心（常见如周六/周日偏窄）
    final knownDays = colCenters.keys.toList()..sort();
    double estColStep = imageWidth * 0.88 / 7;
    if (knownDays.length >= 2) {
      final firstWd = knownDays.first;
      final lastWd = knownDays.last;
      if (lastWd > firstWd) {
        estColStep = (colCenters[lastWd]! - colCenters[firstWd]!) /
            (lastWd - firstWd);
      }
      final maxCols = (colCenters.containsKey(6) ||
              colCenters.containsKey(7) ||
              (colCenters[knownDays.first]! + 6 * estColStep) <=
                  imageWidth * 1.04)
          ? 7
          : 5;
      for (var wd = 1; wd <= maxCols; wd++) {
        colCenters.putIfAbsent(
          wd,
          () => (colCenters[firstWd]! + (wd - firstWd) * estColStep)
              .clamp(0.0, imageWidth),
        );
      }
    }

    final totalCols = colCenters.keys.any((k) => k > 5) ? 7 : 5;
    final axisRight = colCenters.containsKey(1)
        ? max(imageWidth * 0.08, colCenters[1]! - estColStep * 0.54)
        : imageWidth * 0.11;
    final bodyColW = (imageWidth - axisRight) / totalCols;

    // 扩展 gridTop：把星期表头正下方的日期副行（如 12-07 .. 12-13）纳入表头区排除
    double gridTop = headerBottom;
    for (final item in [...lines, if (elements != null) ...elements]) {
      if (item.cx <= axisRight) continue;
      if (item.box.top >= headerBottom - 6 &&
          item.box.bottom <= headerBottom + imageHeight * 0.09) {
        final clean = item.text.replaceAll(RegExp(r'\s+'), '');
        if (_dateLikeRe.hasMatch(clean) || _chromeRe.hasMatch(clean)) {
          gridTop = max(gridTop, item.box.bottom + 3);
        }
      }
    }

    int findWeekday(double cx) {
      if (colCenters.length >= 3) {
        var bestWd = 1;
        var bestDist = double.infinity;
        colCenters.forEach((wd, colX) {
          final d = (cx - colX).abs();
          if (d < bestDist) {
            bestDist = d;
            bestWd = wd;
          }
        });
        return bestWd;
      }
      return ((cx - axisRight) / bodyColW).floor().clamp(0, totalCols - 1) + 1;
    }

    // 提取左侧节次锚点（支持 1-12 节，排除下方的 08:10 / 09:00 时间文字）
    final rowAnchors = <(int, double)>[];
    for (final item in [...lines, if (elements != null) ...elements]) {
      if (item.cx > axisRight * 1.15 || item.cy < gridTop - 8) continue;
      final t = item.text.trim();
      final m = RegExp(r'^(\d{1,2})$').firstMatch(t);
      if (m != null) {
        final sec = int.tryParse(m.group(1) ?? '');
        if (sec != null && sec >= 1 && sec <= 12) {
          rowAnchors.add((sec, item.cy));
        }
      }
    }
    rowAnchors.sort((a, b) => a.$1.compareTo(b.$1));

    final maxSec = rowAnchors.isEmpty
        ? 10
        : rowAnchors.map((r) => r.$1).reduce(max).clamp(8, 12);
    final bodyBottom = rowAnchors.length >= 4
        ? max(
            imageHeight,
            rowAnchors.last.$2 +
                (rowAnchors.last.$2 - rowAnchors.first.$2) /
                    max(1, rowAnchors.last.$1 - rowAnchors.first.$1) *
                    0.8,
          )
        : imageHeight;
    final bodyH = max(100.0, bodyBottom - gridTop);
    final estRowH = rowAnchors.length >= 4 &&
            rowAnchors.last.$1 > rowAnchors.first.$1
        ? (rowAnchors.last.$2 - rowAnchors.first.$2) /
            (rowAnchors.last.$1 - rowAnchors.first.$1)
        : bodyH / maxSec;

    int yToSection(double y) {
      if (rowAnchors.length >= 4) {
        // 如果上方节次 1 在单元顶部（带时间标签 08:10），使用区间匹配更稳妥
        var bestSec = 1;
        var bestD = double.infinity;
        for (final (sec, cy) in rowAnchors) {
          final d = (y - cy).abs();
          if (d < bestD) {
            bestD = d;
            bestSec = sec;
          }
        }
        return bestSec;
      }
      return ((y - gridTop) / estRowH).floor().clamp(0, maxSec - 1) + 1;
    }

    // 1) 按精确列边界先把细粒度词元分配到对应星期，再同列内同行合并
    final rawSource =
        (elements != null && elements.isNotEmpty) ? elements : lines;
    final byCol = <int, List<OcrTextLine>>{};
    for (final item in rawSource) {
      if (item.cy < gridTop + 1 || item.cx <= axisRight * 0.94) continue;
      final clean = item.text.replaceAll(RegExp(r'\s+'), '');
      if (clean.isEmpty ||
          _dateLikeRe.hasMatch(clean) ||
          _timeLikeRe.hasMatch(clean) ||
          _chromeRe.hasMatch(clean)) {
        continue;
      }
      final wd = findWeekday(item.cx);
      byCol.putIfAbsent(wd, () => []).add(item);
    }

    // 2) 每列内部：将同一水平线的多个词元按从左到右拼接为完整一行
    final perColLines = <int, List<OcrTextLine>>{};
    for (final entry in byCol.entries) {
      final list = [...entry.value]
        ..sort((a, b) => a.cy.compareTo(b.cy));
      final merged = <OcrTextLine>[];
      final rowGroup = <OcrTextLine>[];

      void flushRow() {
        if (rowGroup.isEmpty) return;
        rowGroup.sort((a, b) => a.box.left.compareTo(b.box.left));
        final text = rowGroup.map((e) => e.text).join('').trim();
        var left = rowGroup.first.box.left;
        var top = rowGroup.first.box.top;
        var right = rowGroup.first.box.right;
        var bottom = rowGroup.first.box.bottom;
        for (var i = 1; i < rowGroup.length; i++) {
          left = min(left, rowGroup[i].box.left);
          top = min(top, rowGroup[i].box.top);
          right = max(right, rowGroup[i].box.right);
          bottom = max(bottom, rowGroup[i].box.bottom);
        }
        if (text.isNotEmpty) {
          merged.add(
            OcrTextLine(
              text: text,
              box: Rect.fromLTRB(left, top, right, bottom),
            ),
          );
        }
        rowGroup.clear();
      }

      for (final item in list) {
        if (rowGroup.isEmpty) {
          rowGroup.add(item);
          continue;
        }
        final ref = rowGroup.last;
        final tol = max(6.0, min(ref.box.height, item.box.height) * 0.65);
        if ((item.cy - ref.cy).abs() <= tol) {
          rowGroup.add(item);
        } else {
          flushRow();
          rowGroup.add(item);
        }
      }
      flushRow();
      merged.sort((a, b) => a.box.top.compareTo(b.box.top));
      perColLines[entry.key] = merged;
    }

    // 3) 每列纵向聚簇成课程格子（遇教室/地点行之后出现纵向间隙立刻分格，防止上下两节课合并）
    final cells = <({
      int wd,
      double top,
      double bottom,
      bool hasLoc,
      List<String> texts,
    })>[];

    bool isLocToken(String raw) {
      final t = raw.replaceAll(RegExp(r'\s+'), '');
      if (RegExp(r'^20\d{2}$').hasMatch(t)) return false;
      return _locRe.hasMatch(t);
    }

    for (var wd = 1; wd <= totalCols; wd++) {
      final colLines = perColLines[wd];
      if (colLines == null || colLines.isEmpty) continue;

      for (final line in colLines) {
        final cleanLine = line.text.replaceAll(RegExp(r'\s+'), '');
        if (cleanLine.isEmpty || _dateLikeRe.hasMatch(cleanLine)) continue;

        final prev = cells.isNotEmpty && cells.last.wd == wd ? cells.last : null;
        final gap = prev == null ? double.infinity : line.box.top - prev.bottom;
        final lineIsLoc = isLocToken(cleanLine);

        final shouldMerge = prev != null &&
            gap < estRowH * 0.72 &&
            !(prev.hasLoc && !lineIsLoc && gap > estRowH * 0.18);

        if (shouldMerge) {
          cells.removeLast();
          cells.add((
            wd: wd,
            top: prev.top,
            bottom: max(prev.bottom, line.box.bottom),
            hasLoc: prev.hasLoc || lineIsLoc,
            texts: [...prev.texts, cleanLine],
          ));
        } else {
          cells.add((
            wd: wd,
            top: line.box.top,
            bottom: line.box.bottom,
            hasLoc: lineIsLoc,
            texts: [cleanLine],
          ));
        }
      }
    }

    // 4) 解析课程全名、地点与起始/结束节次
    final results = <CourseItem>[];
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      final cleaned = cell.texts.where((t) => t.isNotEmpty).toList();
      if (cleaned.isEmpty) continue;

      final nameParts = <String>[];
      final locParts = <String>[];
      var foundLoc = false;

      for (final token in cleaned) {
        if (_weekTagRe.hasMatch(token)) continue;
        if (!foundLoc && isLocToken(token)) {
          foundLoc = true;
          locParts.add(token.replaceFirst(RegExp(r'^[@＠]'), ''));
        } else if (foundLoc && isLocToken(token)) {
          locParts.add(token.replaceFirst(RegExp(r'^[@＠]'), ''));
        } else if (!foundLoc) {
          nameParts.add(token);
        }
      }

      final fullName = (nameParts.isNotEmpty ? nameParts.join('') : cleaned.first)
          .trim();
      if (fullName.length < 2 || _dateLikeRe.hasMatch(fullName)) continue;
      final location = locParts.join('');

      final cellH = max(1.0, cell.bottom - cell.top);
      final startSec = yToSection(cell.top + min(cellH * 0.15, estRowH * 0.35))
          .clamp(1, 12);
      final rawEnd = yToSection(cell.bottom - 2).clamp(startSec, 12);
      final endSec = (startSec.isOdd && rawEnd <= startSec)
          ? (startSec + 1).clamp(1, 12)
          : max(startSec + 1, rawEnd).clamp(1, 12);

      results.add(
        CourseItem(
          id: nextId(),
          name: fullName,
          weekday: cell.wd,
          startSection: startSec,
          endSection: endSec,
          location: location,
          colorIndex: i,
        ),
      );
    }

    return results;
  }
}
