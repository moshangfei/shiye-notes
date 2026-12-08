import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show Uint8List, kIsWeb;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../models/schedule.dart';

/// 识别到的单行文字及像素外接框（便于测试直接传入 mock 数据）
class OcrTextLine {
  const OcrTextLine({required this.text, required this.box});

  final String text;
  final ui.Rect box;

  double get cx => box.center.dx;
  double get cy => box.center.dy;
}

class ScheduleOcrOutcome {
  const ScheduleOcrOutcome({
    required this.courses,
    required this.rawText,
    this.errorMessage,
    this.cancelled = false,
  });

  final List<CourseItem> courses;
  final String rawText;
  final String? errorMessage;
  final bool cancelled;
}

/// 课表图像网格几何结构（用于按列隔离裁剪与网格映射）
class ScheduleGridGeometry {
  const ScheduleGridGeometry({
    required this.colCenters,
    required this.colLefts,
    required this.colRights,
    required this.axisRight,
    required this.gridTop,
    required this.gridBottom,
    required this.rowCenters,
    required this.estRowH,
    required this.maxSec,
  });

  final Map<int, double> colCenters;
  final Map<int, double> colLefts;
  final Map<int, double> colRights;
  final double axisRight;
  final double gridTop;
  final double gridBottom;
  final Map<int, double> rowCenters;
  final double estRowH;
  final int maxSec;
}

/// 离线课程表截图 OCR（基于 Google ML Kit 中文文字识别 + 网格按列裁剪 + 空间几何解析）
class ScheduleOcrService {
  ScheduleOcrService._();

  static final ImagePicker _picker = ImagePicker();

  static Future<ScheduleOcrOutcome> pickAndRecognize({
    required String Function() nextId,
    ImageSource source = ImageSource.gallery,
  }) async {
    if (kIsWeb) {
      return const ScheduleOcrOutcome(
        courses: [],
        rawText: '',
        errorMessage: 'Web 浏览器端暂不支持本地离线 OCR，请在 Android 手机端使用或用“文本导入”粘贴课表',
      );
    }

    XFile? picked;
    try {
      picked = await _picker.pickImage(
        source: source,
        imageQuality: 100,
      );
    } catch (e) {
      return ScheduleOcrOutcome(
        courses: const [],
        rawText: '',
        errorMessage: '无法打开相册或相机：$e',
      );
    }
    if (picked == null) {
      return const ScheduleOcrOutcome(
        courses: [],
        rawText: '',
        cancelled: true,
      );
    }

    final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
    final tempFiles = <File>[];
    ui.Image? workImage;

    try {
      final rawBytes = await File(picked.path).readAsBytes();
      final rawImg = await _decodeUiImage(rawBytes);

      var pass1Path = picked.path;
      double imgW = rawImg?.width.toDouble() ?? 1080.0;
      double imgH = rawImg?.height.toDouble() ?? 1920.0;

      if (rawImg != null) {
        if (rawImg.width < 1400) {
          final scale = math.min(3.5, 1600.0 / rawImg.width);
          workImage = await _renderScaledImage(rawImg, scale);
          rawImg.dispose();
        } else {
          workImage = rawImg;
        }
        if (workImage != null) {
          imgW = workImage.width.toDouble();
          imgH = workImage.height.toDouble();
          final byteData =
              await workImage.toByteData(format: ui.ImageByteFormat.png);
          if (byteData != null) {
            final upFile = await _writeTempPng(
              byteData.buffer.asUint8List(),
              'pass1',
            );
            tempFiles.add(upFile);
            pass1Path = upFile.path;
          }
        }
      }

      final inputImage = InputImage.fromFilePath(pass1Path);
      final recognized = await recognizer.processImage(inputImage);

      final pass1Lines = <OcrTextLine>[];
      final pass1Elements = <OcrTextLine>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          final t = line.text.trim();
          if (t.isNotEmpty) {
            pass1Lines.add(OcrTextLine(text: t, box: line.boundingBox));
          }
          for (final elem in line.elements) {
            final et = elem.text.trim();
            if (et.isNotEmpty) {
              pass1Elements.add(OcrTextLine(text: et, box: elem.boundingBox));
            }
          }
        }
      }

      if (pass1Lines.isEmpty && pass1Elements.isEmpty) {
        return const ScheduleOcrOutcome(
          courses: [],
          rawText: '',
          errorMessage: '未在截图中识别到任何清晰文字，请尽量截取完整的网格课表或改用文本导入',
        );
      }

      // 尝试检测 7 列网格，对每一列单独裁剪并 2.5x 白边放大后独立 OCR，彻底避免邻列与左轴串行
      final geometry = ScheduleGridOcrParser.detectGeometry(
        lines: pass1Lines,
        elements: pass1Elements,
        imageWidth: imgW,
        imageHeight: imgH,
      );

      if (workImage != null &&
          geometry != null &&
          geometry.colCenters.length >= 3) {
        final combinedLines = <OcrTextLine>[];
        final combinedElements = <OcrTextLine>[];
        final columnHints = <OcrTextLine, int>{};

        // 保留 Pass 1 的表头和左侧时间/节次轴坐标
        for (final l in pass1Lines) {
          if (l.cy <= geometry.gridTop + 4 || l.cx <= geometry.axisRight + 6) {
            combinedLines.add(l);
          }
        }
        for (final e in pass1Elements) {
          if (e.cy <= geometry.gridTop + 4 || e.cx <= geometry.axisRight + 6) {
            combinedElements.add(e);
          }
        }

        final rawColTexts = <String>[];
        var pass2BodyCount = 0;

        for (var day = 1; day <= 7; day++) {
          final colL = geometry.colLefts[day];
          final colR = geometry.colRights[day];
          if (colL == null || colR == null || colR - colL < 8) continue;

          final cropL = math.max(geometry.axisRight, colL + 1.0);
          final cropR = math.min(imgW, colR - 1.0);
          final cropT = math.max(0.0, geometry.gridTop);
          final cropB = math.min(imgH, geometry.gridBottom);
          if (cropR - cropL < 6 || cropB - cropT < 20) continue;

          const pad = 36.0;
          const cropScale = 2.5;
          final cropImg = await _cropAndPadImage(
            workImage,
            ui.Rect.fromLTRB(cropL, cropT, cropR, cropB),
            scale: cropScale,
            pad: pad,
          );
          if (cropImg == null) continue;

          try {
            final cBytes =
                await cropImg.toByteData(format: ui.ImageByteFormat.png);
            if (cBytes == null) continue;
            final colFile = await _writeTempPng(
              cBytes.buffer.asUint8List(),
              'col_$day',
            );
            tempFiles.add(colFile);

            final colRec = await recognizer.processImage(
              InputImage.fromFilePath(colFile.path),
            );
            for (final block in colRec.blocks) {
              for (final line in block.lines) {
                final lt = line.text.trim();
                if (lt.isEmpty) continue;
                rawColTexts.add('周$day: $lt');
                final mappedLine = OcrTextLine(
                  text: lt,
                  box: _unmapCropBox(line.boundingBox, cropL, cropT, cropScale, pad),
                );
                combinedLines.add(mappedLine);
                columnHints[mappedLine] = day;
                pass2BodyCount++;

                for (final elem in line.elements) {
                  final et = elem.text.trim();
                  if (et.isEmpty) continue;
                  final mappedElem = OcrTextLine(
                    text: et,
                    box: _unmapCropBox(elem.boundingBox, cropL, cropT, cropScale, pad),
                  );
                  combinedElements.add(mappedElem);
                  columnHints[mappedElem] = day;
                }
              }
            }
          } finally {
            cropImg.dispose();
          }
        }

        if (pass2BodyCount > 0) {
          final courses = ScheduleGridOcrParser.parse(
            lines: combinedLines,
            elements: combinedElements,
            imageWidth: imgW,
            imageHeight: imgH,
            nextId: nextId,
            columnHints: columnHints,
          );
          if (courses.isNotEmpty) {
            return ScheduleOcrOutcome(
              courses: courses,
              rawText: rawColTexts.join('\n'),
            );
          }
        }
      }

      // 兜底：若截图非标准 7 列结构或裁剪后未提取到课程，则使用整图结果解析
      final courses = ScheduleGridOcrParser.parse(
        lines: pass1Lines,
        elements: pass1Elements,
        imageWidth: imgW,
        imageHeight: imgH,
        nextId: nextId,
      );

      return ScheduleOcrOutcome(
        courses: courses,
        rawText: recognized.text,
      );
    } catch (e) {
      return ScheduleOcrOutcome(
        courses: const [],
        rawText: '',
        errorMessage: 'OCR 识别过程出错：$e',
      );
    } finally {
      workImage?.dispose();
      await recognizer.close();
      for (final f in tempFiles) {
        try {
          if (await f.exists()) await f.delete();
        } catch (_) {}
      }
    }
  }

  static ui.Rect _unmapCropBox(
    ui.Rect r,
    double cropL,
    double cropT,
    double scale,
    double pad,
  ) {
    return ui.Rect.fromLTRB(
      cropL + (r.left - pad) / scale,
      cropT + (r.top - pad) / scale,
      cropL + (r.right - pad) / scale,
      cropT + (r.bottom - pad) / scale,
    );
  }

  static Future<ui.Image?> _decodeUiImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      codec.dispose();
      return frame.image;
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image?> _renderScaledImage(ui.Image src, double scale) async {
    try {
      final targetW = math.max(1, (src.width * scale).round());
      final targetH = math.max(1, (src.height * scale).round());
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawImageRect(
        src,
        ui.Rect.fromLTWH(0, 0, src.width.toDouble(), src.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, targetW.toDouble(), targetH.toDouble()),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final img = await picture.toImage(targetW, targetH);
      picture.dispose();
      return img;
    } catch (_) {
      return null;
    }
  }

  static Future<ui.Image?> _cropAndPadImage(
    ui.Image src,
    ui.Rect srcRect, {
    required double scale,
    required double pad,
  }) async {
    try {
      final outW = math.max(1, (srcRect.width * scale + pad * 2).round());
      final outH = math.max(1, (srcRect.height * scale + pad * 2).round());
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.drawRect(
        ui.Rect.fromLTWH(0, 0, outW.toDouble(), outH.toDouble()),
        ui.Paint()..color = const ui.Color(0xFFFFFFFF),
      );
      canvas.drawImageRect(
        src,
        srcRect,
        ui.Rect.fromLTWH(
          pad,
          pad,
          srcRect.width * scale,
          srcRect.height * scale,
        ),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      final img = await picture.toImage(outW, outH);
      picture.dispose();
      return img;
    } catch (_) {
      return null;
    }
  }

  static Future<File> _writeTempPng(Uint8List bytes, String tag) async {
    final ts = DateTime.now().microsecondsSinceEpoch;
    final file = File('${Directory.systemTemp.path}/shiye_ocr_${tag}_$ts.png');
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }
}

/// 纯 Dart 课表二维网格几何解析器
class ScheduleGridOcrParser {
  ScheduleGridOcrParser._();

  static final RegExp _weekdayRe = RegExp(
    r'^(?:星期|周)([一二三四五六日天1-7])$',
  );
  static final RegExp _weekdayEnRe = RegExp(
    r'^(mon|tue|wed|thu|fri|sat|sun)\.?$',
    caseSensitive: false,
  );
  static final RegExp _dateSubHeaderRe = RegExp(r'^\d{1,2}[-/.]\d{1,2}$');
  static final RegExp _clockTimeRe = RegExp(r'^\d{1,2}[:：]\d{2}$');
  static final RegExp _leadingClockRe = RegExp(r'^\d{1,2}[:：]\d{2}\s*');
  static final RegExp _trailingClockRe = RegExp(r'\s*\d{1,2}[:：]\d{2}$');
  static final RegExp _sectionTokenRe = RegExp(r'^第?(\d{1,2})节?$');
  static final RegExp _timeRangeRe = RegExp(
    r'^\d{1,2}[:：]\d{2}\s*[-~—]\s*\d{1,2}[:：]\d{2}$',
  );
  static final RegExp _noiseChromeRe = RegExp(
    r'^(?:教学管理|教务|周课表|学期课表|其他课表|课表|课程表|上午|下午|晚上|午休|第\d+周|点击|切换|导入|\d{4}[-/]\d{1,2}[-/]\d{1,2}|zfjwxt)',
    caseSensitive: false,
  );
  static final RegExp _roomPrefixRe = RegExp(
    r'^(?:主|教|实|实验|实验楼|综合|综|公|公教|逸夫|工程|工|东|西|南|北|新|老|A|B|C|D|E|F|S|N)[A-Za-z]?\d{2,4}[室号]?',
    caseSensitive: false,
  );
  static final RegExp _roomKeywordRe = RegExp(
    r'(?:教室|实验室|实训室|机房|阶梯|报告厅|[\u4e00-\u9fa5A-Za-z]{1,6}[A-Za-z]?-?\d{3,4}[A-Za-z室号]?|[A-Za-z]-?\d{3,4}[A-Za-z]?|\d{3,4}室|操场|体育馆)',
  );

  static ScheduleGridGeometry? detectGeometry({
    required List<OcrTextLine> lines,
    List<OcrTextLine>? elements,
    required double imageWidth,
    required double imageHeight,
  }) {
    if (lines.isEmpty && (elements == null || elements.isEmpty)) return null;

    // 关键顺序：词级 elements 优先于整行 lines，且过滤掉超过 24% 图宽的合行气泡
    final headerPool = <OcrTextLine>[
      if (elements != null) ...elements,
      ...lines,
    ]
        .where((e) =>
            e.cy < imageHeight * 0.44 && e.box.width < imageWidth * 0.24)
        .toList();

    final rawColCenters = <int, double>{};
    var headerBottom = imageHeight * 0.16;
    var foundWeekdayHeader = false;

    for (final token in headerPool) {
      final clean = token.text.replaceAll(RegExp(r'\s+'), '');
      final day = _parseWeekday(clean);
      if (day != null && !rawColCenters.containsKey(day)) {
        rawColCenters[day] = token.cx;
        headerBottom = math.max(headerBottom, token.box.bottom);
        foundWeekdayHeader = true;
      }
    }

    // 收集日期副行（如 12-07 .. 12-13）辅助确定 gridTop 并防止当作课程内容
    final dateCandidates = <OcrTextLine>[];
    for (final token in headerPool) {
      final clean = token.text.replaceAll(RegExp(r'\s+'), '');
      if (_dateSubHeaderRe.hasMatch(clean) &&
          (!foundWeekdayHeader ||
              (token.cy >= headerBottom - 16 &&
                  token.cy <= headerBottom + imageHeight * 0.12))) {
        dateCandidates.add(token);
      }
    }

    // 若星期表头过少而日期副行足够整齐，则按 X 坐标推断星期列
    if (rawColCenters.length < 2 && dateCandidates.length >= 4) {
      dateCandidates.sort((a, b) => a.cx.compareTo(b.cx));
      for (var i = 0; i < math.min(7, dateCandidates.length); i++) {
        rawColCenters.putIfAbsent(i + 1, () => dateCandidates[i].cx);
        headerBottom = math.max(headerBottom, dateCandidates[i].box.bottom);
      }
    }

    if (rawColCenters.length < 2) return null;

    final colCenters = _fitAllSevenColumns(rawColCenters, imageWidth);
    if (colCenters.length < 3) return null;

    final estColStep = _medianStep(colCenters);
    if (estColStep <= 10) return null;

    for (final d in dateCandidates) {
      if (d.cx > (colCenters[1]! - estColStep * 0.55)) {
        headerBottom = math.max(headerBottom, d.box.bottom);
      }
    }

    // 计算左侧时间/节次轴右边界，坚决屏蔽如 "10:15" 跨列污染周一
    var axisRight =
        (colCenters[1]! - estColStep * 0.50).clamp(imageWidth * 0.04, imageWidth * 0.28);

    final rawPool = <OcrTextLine>[
      if (elements != null && elements.isNotEmpty) ...elements else ...lines,
      ...lines,
    ];

    final leftTimeTokens = <OcrTextLine>[];
    final sectionCandidates = <int, List<OcrTextLine>>{};

    for (final t in rawPool) {
      if (t.cy <= headerBottom - 4) continue;
      final clean = t.text.replaceAll(RegExp(r'\s+'), '');
      if (t.cx < colCenters[1]! - estColStep * 0.25 &&
          _clockTimeRe.hasMatch(clean)) {
        leftTimeTokens.add(t);
        if (t.box.right + 2 > axisRight && t.box.right < colCenters[1]!) {
          axisRight = t.box.right + 2;
        }
        continue;
      }

      if (t.cx < axisRight + 8) {
        final secMatch = _sectionTokenRe.firstMatch(clean);
        if (secMatch != null) {
          final sec = int.tryParse(secMatch.group(1)!);
          if (sec != null && sec >= 1 && sec <= 14) {
            sectionCandidates.putIfAbsent(sec, () => []).add(t);
          }
        }
      }
    }

    // 整理节次 Y 坐标，并尽量配对它正下方的 HH:MM 时钟标签，算出格子的真正中心
    final rawSecY = <int, double>{};
    for (final entry in sectionCandidates.entries) {
      entry.value.sort((a, b) => a.cx.compareTo(b.cx));
      rawSecY[entry.key] = entry.value.first.cy;
    }

    var estRowH = _estimateRowHeight(rawSecY, headerBottom, imageHeight);
    final pairedCenters = <int, double>{};
    for (final entry in rawSecY.entries) {
      final sec = entry.key;
      final numY = entry.value;
      OcrTextLine? pairedTime;
      var bestDy = double.infinity;
      for (final tt in leftTimeTokens) {
        final dy = tt.cy - numY;
        if (dy > estRowH * 0.14 && dy < estRowH * 0.72 && dy < bestDy) {
          bestDy = dy;
          pairedTime = tt;
        }
      }
      pairedCenters[sec] =
          pairedTime != null ? (numY + pairedTime.cy) / 2.0 : numY;
    }

    final fittedRows = _fitRows(pairedCenters, headerBottom, imageHeight, estRowH);
    estRowH = _estimateRowHeight(fittedRows, headerBottom, imageHeight);
    final maxSec = fittedRows.keys.fold<int>(10, math.max);

    final colLefts = <int, double>{};
    final colRights = <int, double>{};
    for (var d = 1; d <= 7; d++) {
      final c = colCenters[d]!;
      var left = c - estColStep * 0.49;
      var right = c + estColStep * 0.49;
      if (d == 1 && left < axisRight) {
        left = axisRight;
      }
      colLefts[d] = left.clamp(0.0, imageWidth);
      colRights[d] = right.clamp(0.0, imageWidth);
    }

    final gridTop = math.max(
      headerBottom + 2.0,
      fittedRows.containsKey(1) ? fittedRows[1]! - estRowH * 0.56 : headerBottom + 2.0,
    );
    final gridBottom = fittedRows.containsKey(maxSec)
        ? math.min(imageHeight, fittedRows[maxSec]! + estRowH * 0.65)
        : imageHeight * 0.96;

    return ScheduleGridGeometry(
      colCenters: colCenters,
      colLefts: colLefts,
      colRights: colRights,
      axisRight: axisRight,
      gridTop: gridTop,
      gridBottom: gridBottom,
      rowCenters: fittedRows,
      estRowH: estRowH,
      maxSec: maxSec,
    );
  }

  static List<CourseItem> parse({
    required List<OcrTextLine> lines,
    List<OcrTextLine>? elements,
    required double imageWidth,
    required double imageHeight,
    required String Function() nextId,
    Map<OcrTextLine, int>? columnHints,
  }) {
    if (lines.isEmpty && (elements == null || elements.isEmpty)) return [];

    final geom = detectGeometry(
      lines: lines,
      elements: elements,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
    );
    if (geom == null) {
      return _fallbackTextParse(lines, nextId);
    }

    final estColStep = _medianStep(geom.colCenters);

    // 主体词元池：优先选用已裁剪列的词块（带有 columnHints），并保留整图其余列词元
    final rawPool = _selectBodyPool(
      lines: lines,
      elements: elements,
      geom: geom,
      columnHints: columnHints,
      estColStep: estColStep,
    );

    final byDay = <int, List<OcrTextLine>>{};
    for (final rawToken in rawPool) {
      if (rawToken.cy <= geom.gridTop - 2 && columnHints?[rawToken] == null) {
        continue;
      }
      if (rawToken.cx <= geom.axisRight && columnHints?[rawToken] == null) {
        continue;
      }

      final origTrim = rawToken.text.trim();
      var text = _stripGluedTimePrefix(origTrim);
      if (text.isEmpty || _isGridNoise(text)) continue;

      final adjustedBox = (text.length < origTrim.length &&
              rawToken.box.left < geom.axisRight &&
              rawToken.box.right > geom.axisRight + 6)
          ? ui.Rect.fromLTRB(
              geom.axisRight + 1,
              rawToken.box.top,
              rawToken.box.right,
              rawToken.box.bottom,
            )
          : rawToken.box;
      final cleanToken = OcrTextLine(text: text, box: adjustedBox);

      int? day = columnHints?[rawToken];
      if (day == null) {
        // 未标注列归属的整图词元：忽略横跨两列边界过宽的粘连框（如合在一起的两个课程）
        if (cleanToken.box.width > estColStep * 1.35) continue;
        day = _nearestColumn(cleanToken.cx, geom);
      }
      if (day == null) continue;

      byDay.putIfAbsent(day, () => []).add(cleanToken);
    }

    final results = <CourseItem>[];
    var colorIdx = 0;

    for (var day = 1; day <= 7; day++) {
      final colTokens = byDay[day];
      if (colTokens == null || colTokens.isEmpty) continue;

      // 先在同一视觉行（Y 重叠）内按 X 从左到右合并同行碎片
      final mergedRows = _mergeHorizontalFragments(colTokens);
      mergedRows.sort((a, b) => a.box.top.compareTo(b.box.top));

      // 再按空行间隙或教室结束行切成一门门课
      final groups = <List<OcrTextLine>>[];
      for (final row in mergedRows) {
        if (groups.isEmpty) {
          groups.add([row]);
          continue;
        }
        final prevGroup = groups.last;
        final prevLast = prevGroup.last;
        final gap = row.box.top - prevLast.box.bottom;
        final prevWasLocation = _looksLikeLocation(prevLast.text) &&
            !_looksLikePureCourseName(row.text, prevLast.text);

        if (gap > geom.estRowH * 0.42 || prevWasLocation) {
          groups.add([row]);
        } else {
          prevGroup.add(row);
        }
      }

      for (final group in groups) {
        final course = _buildCourseFromGroup(
          day: day,
          group: group,
          geom: geom,
          colorIdx: colorIdx,
          nextId: nextId,
        );
        if (course != null) {
          results.add(course);
          colorIdx++;
        }
      }
    }

    results.sort((a, b) {
      final dc = a.weekday.compareTo(b.weekday);
      return dc != 0 ? dc : a.startSection.compareTo(b.startSection);
    });
    return results;
  }

  static List<OcrTextLine> _selectBodyPool({
    required List<OcrTextLine> lines,
    required List<OcrTextLine>? elements,
    required ScheduleGridGeometry geom,
    required Map<OcrTextLine, int>? columnHints,
    required double estColStep,
  }) {
    if (columnHints != null && columnHints.isNotEmpty) {
      // 有按列裁剪识别结果时，仅采用 columnHints 中的 lines（避免 line 与 element 重复计入），
      // 若某列没有 hints 结果再回退到整图 lines
      final hintedDays = columnHints.values.toSet();
      final out = <OcrTextLine>[];
      final hintedLines = lines.where((l) => columnHints.containsKey(l)).toList();
      out.addAll(hintedLines);

      for (final l in lines) {
        if (columnHints.containsKey(l)) continue;
        if (l.cy <= geom.gridTop || l.cx <= geom.axisRight) continue;
        final nearest = _nearestColumn(l.cx, geom);
        if (nearest != null && !hintedDays.contains(nearest)) {
          out.add(l);
        }
      }
      if (out.isNotEmpty) return out;
    }

    if (elements == null || elements.isEmpty) return lines;
    // 整图无列裁剪时：若整图 lines 存在窄框且不跨列，优先用 elements 防粘连
    return elements;
  }

  static List<OcrTextLine> _mergeHorizontalFragments(List<OcrTextLine> tokens) {
    final sorted = [...tokens]..sort((a, b) {
        final yc = a.cy.compareTo(b.cy);
        return yc != 0 ? yc : a.box.left.compareTo(b.box.left);
      });

    final rows = <OcrTextLine>[];
    for (final t in sorted) {
      if (rows.isEmpty) {
        rows.add(t);
        continue;
      }
      final prev = rows.last;
      final minH = math.min(prev.box.height, t.box.height);
      final overlapY = math.min(prev.box.bottom, t.box.bottom) -
          math.max(prev.box.top, t.box.top);
      final sameVisualLine =
          overlapY >= minH * 0.45 || (prev.cy - t.cy).abs() <= minH * 0.40;
      final closeX = t.box.left - prev.box.right <= math.max(18.0, minH * 0.9);
      if (sameVisualLine && closeX && t.box.left >= prev.box.left - 4) {
        final joined = '${prev.text}${t.text}';
        rows[rows.length - 1] = OcrTextLine(
          text: joined,
          box: prev.box.expandToInclude(t.box),
        );
      } else {
        rows.add(t);
      }
    }
    return rows;
  }

  static CourseItem? _buildCourseFromGroup({
    required int day,
    required List<OcrTextLine> group,
    required ScheduleGridGeometry geom,
    required int colorIdx,
    required String Function() nextId,
  }) {
    final texts = group
        .map((e) => _stripGluedTimePrefix(e.text).trim())
        .where((s) => s.isNotEmpty && !_isGridNoise(s))
        .toList();
    if (texts.isEmpty) return null;

    var location = '';
    final nameParts = <String>[];

    for (var i = texts.length - 1; i >= 0; i--) {
      final line = texts[i];
      if (location.isEmpty && _looksLikeLocation(line)) {
        location = line.replaceAll(RegExp(r'^@+'), '').trim();
      } else {
        nameParts.insert(0, line);
      }
    }

    if (nameParts.isEmpty && texts.length == 1) {
      // 避免单独教室名被识别为一门课
      return null;
    }

    final courseName = _joinCourseName(nameParts.isEmpty ? texts : nameParts);
    if (courseName.length < 2 || _isGridNoise(courseName)) return null;

    final groupTop = group.first.box.top;
    final groupBottom = group.last.box.bottom;
    final firstLineH = group.first.box.height;

    final startSection = _yToSection(
      groupTop + math.min(firstLineH * 0.25, geom.estRowH * 0.12),
      geom.rowCenters,
      geom.estRowH,
      geom.maxSec,
    );

    var endSection = _yToSection(
      groupBottom,
      geom.rowCenters,
      geom.estRowH,
      geom.maxSec,
    );

    if (endSection < startSection) endSection = startSection;

    final visualSpanRows = (groupBottom - groupTop) / geom.estRowH;
    // 对多行课表卡且起于奇数节（1/3/5/7/9），若高度超过 1.08 行则默认覆盖标准双节连排
    if (endSection == startSection &&
        group.length >= 2 &&
        visualSpanRows >= 1.08 &&
        startSection % 2 == 1 &&
        startSection < geom.maxSec) {
      endSection = startSection + 1;
    }

    return CourseItem(
      id: nextId(),
      name: courseName,
      weekday: day,
      startSection: startSection.clamp(1, 12),
      endSection: endSection.clamp(startSection.clamp(1, 12), 12),
      location: location,
      colorIndex: colorIdx % kCourseStyles.length,
    );
  }

  static String _joinCourseName(List<String> parts) {
    final buf = StringBuffer();
    for (final p in parts) {
      final clean = p.trim();
      if (clean.isEmpty) continue;
      if (buf.isEmpty) {
        buf.write(clean);
      } else {
        final lastChar = buf.toString().runes.last;
        final nextChar = clean.runes.first;
        final bothAsciiWord = _isAsciiWord(lastChar) && _isAsciiWord(nextChar);
        if (bothAsciiWord) buf.write(' ');
        buf.write(clean);
      }
    }
    return buf.toString().trim();
  }

  static bool _isAsciiWord(int rune) =>
      (rune >= 65 && rune <= 90) ||
      (rune >= 97 && rune <= 122) ||
      (rune >= 48 && rune <= 57);

  static String _stripGluedTimePrefix(String s) {
    return s
        .replaceFirst(_leadingClockRe, '')
        .replaceFirst(_trailingClockRe, '')
        .trim();
  }

  static bool _looksLikeLocation(String s) {
    final clean = s.replaceAll(RegExp(r'\s+'), '');
    if (clean.startsWith('@')) return true;
    if (_roomPrefixRe.hasMatch(clean) || _roomKeywordRe.hasMatch(clean)) {
      return clean.length <= 16;
    }
    return false;
  }

  static bool _looksLikePureCourseName(String nextLine, String prevLine) {
    if (_looksLikeLocation(nextLine)) return false;
    return prevLine.contains(RegExp(r'\d{2,4}'));
  }

  static bool _isGridNoise(String s) {
    final clean = s.replaceAll(RegExp(r'\s+'), '');
    if (clean.isEmpty) return true;
    if (_clockTimeRe.hasMatch(clean)) return true;
    if (_timeRangeRe.hasMatch(clean)) return true;
    if (_dateSubHeaderRe.hasMatch(clean)) return true;
    if (_parseWeekday(clean) != null) return true;
    if (RegExp(r'^\d{1,2}$').hasMatch(clean)) return true;
    if (RegExp(r'^第?\d{1,2}[-~—]\d{1,2}节?$').hasMatch(clean)) return true;
    if (RegExp(r'^[^a-zA-Z0-9\u4e00-\u9fa5]+$').hasMatch(clean)) return true;
    if (_noiseChromeRe.hasMatch(clean)) return true;
    return false;
  }

  static int? _parseWeekday(String s) {
    final m = _weekdayRe.firstMatch(s);
    if (m != null) {
      switch (m.group(1)) {
        case '一':
        case '1':
          return 1;
        case '二':
        case '2':
          return 2;
        case '三':
        case '3':
          return 3;
        case '四':
        case '4':
          return 4;
        case '五':
        case '5':
          return 5;
        case '六':
        case '6':
          return 6;
        case '日':
        case '天':
        case '7':
          return 7;
      }
    }
    final en = _weekdayEnRe.firstMatch(s);
    if (en != null) {
      switch (en.group(1)!.toLowerCase()) {
        case 'mon':
          return 1;
        case 'tue':
          return 2;
        case 'wed':
          return 3;
        case 'thu':
          return 4;
        case 'fri':
          return 5;
        case 'sat':
          return 6;
        case 'sun':
          return 7;
      }
    }
    return null;
  }

  static Map<int, double> _fitAllSevenColumns(
    Map<int, double> raw,
    double imageWidth,
  ) {
    if (raw.length < 2) return Map.of(raw);

    final days = raw.keys.toList()..sort();
    final pairSteps = <double>[];
    for (var i = 0; i < days.length; i++) {
      for (var j = i + 1; j < days.length; j++) {
        final dDiff = days[j] - days[i];
        final xDiff = raw[days[j]]! - raw[days[i]]!;
        if (xDiff > 0) {
          pairSteps.add(xDiff / dDiff);
        }
      }
    }
    if (pairSteps.isEmpty) return Map.of(raw);
    pairSteps.sort();
    final roughStep = pairSteps[pairSteps.length ~/ 2];

    // 过滤离群列（例如被误识别的日期或文字）
    final origins = [for (final d in days) raw[d]! - (d - 1) * roughStep]..sort();
    final roughX0 = origins[origins.length ~/ 2];

    final validDays = <int>[];
    for (final d in days) {
      final pred = roughX0 + (d - 1) * roughStep;
      if ((raw[d]! - pred).abs() <= roughStep * 0.36) {
        validDays.add(d);
      }
    }
    if (validDays.length < 2) validDays.addAll(days);

    final refinedSteps = <double>[];
    for (var i = 0; i < validDays.length; i++) {
      for (var j = i + 1; j < validDays.length; j++) {
        final dDiff = validDays[j] - validDays[i];
        final xDiff = raw[validDays[j]]! - raw[validDays[i]]!;
        if (xDiff > 0) refinedSteps.add(xDiff / dDiff);
      }
    }
    refinedSteps.sort();
    final step =
        refinedSteps.isEmpty ? roughStep : refinedSteps[refinedSteps.length ~/ 2];

    final refinedOrigins = [
      for (final d in validDays) raw[d]! - (d - 1) * step,
    ]..sort();
    final x0 = refinedOrigins[refinedOrigins.length ~/ 2];

    final fitted = <int, double>{};
    for (var d = 1; d <= 7; d++) {
      fitted[d] = (x0 + (d - 1) * step).clamp(1.0, imageWidth - 1.0);
    }
    return fitted;
  }

  static double _medianStep(Map<int, double> cols) {
    final keys = cols.keys.toList()..sort();
    if (keys.length < 2) return 100;
    final steps = <double>[];
    for (var i = 1; i < keys.length; i++) {
      final diff = (cols[keys[i]]! - cols[keys[i - 1]]!) / (keys[i] - keys[i - 1]);
      if (diff > 5) steps.add(diff);
    }
    if (steps.isEmpty) return 100;
    steps.sort();
    return steps[steps.length ~/ 2];
  }

  static int? _nearestColumn(double cx, ScheduleGridGeometry geom) {
    int? bestDay;
    var bestDist = double.infinity;
    for (final entry in geom.colCenters.entries) {
      final l = geom.colLefts[entry.key]!;
      final r = geom.colRights[entry.key]!;
      if (cx >= l - 2 && cx <= r + 2) {
        return entry.key;
      }
      final dist = (cx - entry.value).abs();
      if (dist < bestDist) {
        bestDist = dist;
        bestDay = entry.key;
      }
    }
    return bestDay;
  }

  static double _estimateRowHeight(
    Map<int, double> rawRows,
    double headerBottom,
    double imageHeight,
  ) {
    final keys = rawRows.keys.toList()..sort();
    final steps = <double>[];
    for (var i = 1; i < keys.length; i++) {
      final d = keys[i] - keys[i - 1];
      if (d <= 0) continue;
      final diff = (rawRows[keys[i]]! - rawRows[keys[i - 1]]!) / d;
      if (diff > 15 && diff < imageHeight * 0.25) {
        steps.add(diff);
      }
    }
    if (steps.isNotEmpty) {
      steps.sort();
      return steps[steps.length ~/ 2];
    }
    return (imageHeight - headerBottom) / 11.5;
  }

  static Map<int, double> _fitRows(
    Map<int, double> raw,
    double headerBottom,
    double imageHeight,
    double estRowH,
  ) {
    if (raw.length < 2) {
      final out = <int, double>{};
      final topStart = headerBottom + estRowH * 0.55;
      for (var s = 1; s <= 12; s++) {
        out[s] = topStart + (s - 1) * estRowH;
      }
      return out;
    }

    final keys = raw.keys.toList()..sort();
    final validKeys = <int>[];
    for (final k in keys) {
      if (validKeys.isEmpty) {
        validKeys.add(k);
        continue;
      }
      final prevK = validKeys.last;
      if (raw[k]! > raw[prevK]! + 5) {
        validKeys.add(k);
      }
    }

    final origins = [
      for (final s in validKeys) raw[s]! - (s - 1) * estRowH,
    ]..sort();
    final y1 = origins[origins.length ~/ 2];
    final maxSec = math.max(10, validKeys.fold<int>(10, math.max));

    final fitted = <int, double>{};
    for (var s = 1; s <= maxSec; s++) {
      fitted[s] = raw[s] ?? (y1 + (s - 1) * estRowH);
    }
    return fitted;
  }

  static int _yToSection(
    double y,
    Map<int, double> rowCenters,
    double estRowH,
    int maxSec,
  ) {
    final sortedKeys = rowCenters.keys.toList()..sort();
    if (sortedKeys.isEmpty) return 1;
    final y1 = rowCenters[1] ?? rowCenters[sortedKeys.first]!;
    final est = ((y - (y1 - estRowH * 0.50)) / estRowH).floor() + 1;
    return est.clamp(1, math.max(12, maxSec));
  }

  static List<CourseItem> _fallbackTextParse(
    List<OcrTextLine> lines,
    String Function() nextId,
  ) {
    final full = lines.map((e) => e.text).join('\n');
    return ScheduleParser.parse(full, nextId);
  }
}
