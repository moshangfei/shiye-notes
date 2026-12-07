import 'dart:math';
import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../models/schedule.dart';

/// 离线 OCR 识别到的单个文字行及坐标框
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

/// 手机端免密钥离线课表识图服务（基于端侧 ML Kit 中文 OCR + 二维网格坐标解析）
class ScheduleOcrService {
  static Future<ScheduleOcrOutcome> pickAndRecognize({
    required String Function() nextId,
    ImageSource source = ImageSource.gallery,
  }) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: source,
        imageQuality: 90,
        maxWidth: 1800,
      );
      if (file == null) return const ScheduleOcrOutcome(cancelled: true);

      final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
      try {
        final inputImage = InputImage.fromFilePath(file.path);
        final recognized = await recognizer.processImage(inputImage);

        final lines = <OcrTextLine>[];
        double maxX = 1;
        double maxY = 1;

        for (final block in recognized.blocks) {
          for (final line in block.lines) {
            final elements = line.elements;
            if (elements.isEmpty) {
              final box = line.boundingBox;
              maxX = max(maxX, box.right);
              maxY = max(maxY, box.bottom);
              if (line.text.trim().isNotEmpty) {
                lines.add(OcrTextLine(text: line.text.trim(), box: box));
              }
              continue;
            }
            final sorted = [...elements]
              ..sort((a, b) => a.boundingBox.left.compareTo(b.boundingBox.left));
            var curText = sorted.first.text;
            var curBox = sorted.first.boundingBox;
            maxX = max(maxX, curBox.right);
            maxY = max(maxY, curBox.bottom);
            for (var i = 1; i < sorted.length; i++) {
              final el = sorted[i];
              final b = el.boundingBox;
              maxX = max(maxX, b.right);
              maxY = max(maxY, b.bottom);
              if (b.left - curBox.right > 36) {
                if (curText.trim().isNotEmpty) {
                  lines.add(OcrTextLine(text: curText.trim(), box: curBox));
                }
                curText = el.text;
                curBox = b;
              } else {
                curText = '$curText${el.text}';
                curBox = Rect.fromLTRB(
                  min(curBox.left, b.left),
                  min(curBox.top, b.top),
                  max(curBox.right, b.right),
                  max(curBox.bottom, b.bottom),
                );
              }
            }
            if (curText.trim().isNotEmpty) {
              lines.add(OcrTextLine(text: curText.trim(), box: curBox));
            }
          }
        }

        var courses = ScheduleGridOcrParser.parse(
          lines: lines,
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

/// 二维课表网格解析器：通过表头星期坐标与左侧节次坐标，将文字块映射为课程对象
class ScheduleGridOcrParser {
  static List<CourseItem> parse({
    required List<OcrTextLine> lines,
    required double imageWidth,
    required double imageHeight,
    required String Function() nextId,
  }) {
    if (lines.isEmpty || imageWidth <= 0 || imageHeight <= 0) return const [];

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

    for (final l in lines.where((e) => e.cy < imageHeight * 0.40)) {
      for (final (wd, re) in dayMatchers) {
        if (re.hasMatch(l.text) && !colCenters.containsKey(wd)) {
          colCenters[wd] = l.cx;
          headerBottom = max(headerBottom, l.box.bottom + 4);
        }
      }
    }

    final hasWeekend = colCenters.containsKey(6) || colCenters.containsKey(7);
    final totalCols = hasWeekend ? 7 : 5;
    final axisRight = imageWidth * 0.11;
    final bodyColW = (imageWidth - axisRight) / totalCols;

    int findWeekday(double cx) {
      if (colCenters.length >= 3) {
        int bestWd = 1;
        double bestDist = double.infinity;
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

    final rowAnchors = <(int, double)>[];
    for (final l in lines.where(
      (e) => e.cx < axisRight * 1.3 && e.cy > headerBottom,
    )) {
      final m = RegExp(r'^(\d{1,2})$').firstMatch(l.text);
      if (m != null) {
        final sec = int.tryParse(m.group(1) ?? '');
        if (sec != null && sec >= 1 && sec <= 10) {
          rowAnchors.add((sec, l.cy));
        }
      }
    }

    final maxSec = rowAnchors.isEmpty
        ? 8
        : rowAnchors.map((r) => r.$1).reduce(max).clamp(8, 10);
    final bodyH = max(100.0, imageHeight - headerBottom);
    final estRowH = bodyH / maxSec;

    int yToSection(double y) {
      if (rowAnchors.length >= 4) {
        int bestSec = 1;
        double bestD = double.infinity;
        for (final (sec, cy) in rowAnchors) {
          final d = (y - cy).abs();
          if (d < bestD) {
            bestD = d;
            bestSec = sec;
          }
        }
        return bestSec;
      }
      return ((y - headerBottom) / estRowH).floor().clamp(0, 9) + 1;
    }

    final bodyLines = lines
        .where((l) => l.box.top >= headerBottom && l.cx > axisRight * 0.9)
        .map((l) => (line: l, wd: findWeekday(l.cx)))
        .toList()
      ..sort((a, b) {
        final cmpWd = a.wd.compareTo(b.wd);
        return cmpWd != 0 ? cmpWd : a.line.box.top.compareTo(b.line.box.top);
      });

    final cells = <({int wd, double top, double bottom, List<String> texts})>[];
    for (final item in bodyLines) {
      if (cells.isNotEmpty &&
          cells.last.wd == item.wd &&
          (item.line.box.top - cells.last.bottom) < estRowH * 0.95) {
        final prev = cells.removeLast();
        cells.add((
          wd: prev.wd,
          top: prev.top,
          bottom: max(prev.bottom, item.line.box.bottom),
          texts: [...prev.texts, item.line.text],
        ));
      } else {
        cells.add((
          wd: item.wd,
          top: item.line.box.top,
          bottom: item.line.box.bottom,
          texts: [item.line.text],
        ));
      }
    }

    final results = <CourseItem>[];
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      final cleaned = cell.texts
          .map((t) => t.replaceAll(RegExp(r'\s+'), ''))
          .where((t) => t.length >= 2)
          .toList();
      if (cleaned.isEmpty) continue;

      final locPattern = RegExp(r'^[@＠]|[A-Za-z]?\d{3,4}|楼|室|场|馆');
      String location = '';
      for (var k = 1; k < cleaned.length; k++) {
        if (locPattern.hasMatch(cleaned[k])) {
          location = cleaned[k].replaceFirst(RegExp(r'^[@＠]'), '');
          break;
        }
      }

      final startSec = yToSection((cell.top + cell.bottom) / 2 - estRowH * 0.35);
      final endSec = max(startSec + 1, yToSection(cell.bottom - 4));

      results.add(
        CourseItem(
          id: nextId(),
          name: cleaned.first,
          weekday: cell.wd,
          startSection: startSec.clamp(1, 10),
          endSection: endSec.clamp(1, 10),
          location: location,
          colorIndex: i,
        ),
      );
    }

    return results;
  }
}
