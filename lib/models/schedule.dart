import 'dart:convert';
import 'package:flutter/material.dart';

/// 课程表色块预设（含背景色、边框色与文字色）
class CourseColorStyle {
  const CourseColorStyle({
    required this.bg,
    required this.border,
    required this.title,
    required this.sub,
  });

  final Color bg;
  final Color border;
  final Color title;
  final Color sub;
}

const List<CourseColorStyle> kCourseStyles = [
  CourseColorStyle(
    bg: Color(0xFFEFF6FF),
    border: Color(0xFFBFDBFE),
    title: Color(0xFF1E3A8A),
    sub: Color(0xFF3B82F6),
  ),
  CourseColorStyle(
    bg: Color(0xFFF0FDFA),
    border: Color(0xFF99F6E4),
    title: Color(0xFF134E4A),
    sub: Color(0xFF0D9488),
  ),
  CourseColorStyle(
    bg: Color(0xFFFFFBEB),
    border: Color(0xFFFDE68A),
    title: Color(0xFF78350F),
    sub: Color(0xFFD97706),
  ),
  CourseColorStyle(
    bg: Color(0xFFF5F3FF),
    border: Color(0xFFDDD6FE),
    title: Color(0xFF4C1D95),
    sub: Color(0xFF7C3AED),
  ),
  CourseColorStyle(
    bg: Color(0xFFFFF1F2),
    border: Color(0xFFFECDD3),
    title: Color(0xFF881337),
    sub: Color(0xFFE11D48),
  ),
  CourseColorStyle(
    bg: Color(0xFFEEF2FF),
    border: Color(0xFFC7D2FE),
    title: Color(0xFF312E81),
    sub: Color(0xFF4F46E5),
  ),
];

/// 单双周类型
enum WeekParity {
  all(id: 'all', label: '每周'),
  odd(id: 'odd', label: '单周'),
  even(id: 'even', label: '双周');

  const WeekParity({required this.id, required this.label});
  final String id;
  final String label;

  static WeekParity fromId(String? id) {
    return WeekParity.values.firstWhere(
      (e) => e.id == id,
      orElse: () => WeekParity.all,
    );
  }
}

/// 单周临时调整（某周停课或临时更换教室）
class WeekOverride {
  const WeekOverride({
    this.cancelled = false,
    this.overrideLocation = '',
  });

  final bool cancelled;
  final String overrideLocation;

  Map<String, dynamic> toJson() {
    return {
      'cancelled': cancelled,
      'overrideLocation': overrideLocation,
    };
  }

  factory WeekOverride.fromJson(Map<String, dynamic> json) {
    return WeekOverride(
      cancelled: json['cancelled'] as bool? ?? false,
      overrideLocation: json['overrideLocation'] as String? ?? '',
    );
  }
}

/// 默认国内高校 12 节课上下课时间
const List<String> kDefaultSectionStartTimes = [
  '08:00',
  '08:55',
  '10:00',
  '10:55',
  '14:00',
  '14:55',
  '16:00',
  '16:55',
  '19:00',
  '19:55',
  '20:50',
  '21:40',
];

const List<String> kDefaultSectionEndTimes = [
  '08:45',
  '09:40',
  '10:45',
  '11:40',
  '14:45',
  '15:40',
  '16:45',
  '17:40',
  '19:45',
  '20:40',
  '21:35',
  '22:25',
];

/// 单门课程条目
class CourseItem {
  const CourseItem({
    required this.id,
    required this.name,
    required this.weekday,
    required this.startSection,
    required this.endSection,
    this.startWeek = 1,
    this.endWeek = 16,
    this.weekParity = WeekParity.all,
    this.location = '',
    this.teacher = '',
    this.colorIndex = 0,
    this.linkedNotebookId,
    this.reminderMuted = false,
    this.customReminderMinutes,
    this.weekOverrides = const {},
  });

  final String id;
  final String name;
  final int weekday; // 1 (周一) - 7 (周日)
  final int startSection; // 1 - 10
  final int endSection; // 1 - 10
  final int startWeek;
  final int endWeek;
  final WeekParity weekParity;
  final String location;
  final String teacher;
  final int colorIndex;
  final String? linkedNotebookId;
  final bool reminderMuted; // 单门课是否静音提醒
  final int? customReminderMinutes; // 为空时沿用全局课前提醒分钟数
  final Map<int, WeekOverride> weekOverrides; // key 为周次

  CourseColorStyle get colorStyle =>
      kCourseStyles[colorIndex % kCourseStyles.length];

  Color get bgColor => colorStyle.bg;

  String get weekdayLabel => switch (weekday) {
        1 => '周一',
        2 => '周二',
        3 => '周三',
        4 => '周四',
        5 => '周五',
        6 => '周六',
        7 => '周日',
        _ => '周一',
      };

  String get sectionLabel =>
      startSection == endSection ? '第$startSection节' : '$startSection-$endSection节';

  String get weekRangeLabel {
    final base = '$startWeek-$endWeek周';
    return weekParity == WeekParity.all ? base : '$base(${weekParity.label})';
  }

  String timeRangeLabel([List<String> startTimes = kDefaultSectionStartTimes]) {
    final sIdx = (startSection - 1).clamp(0, startTimes.length - 1);
    final eIdx = (endSection - 1).clamp(0, kDefaultSectionEndTimes.length - 1);
    return '${startTimes[sIdx]}-${kDefaultSectionEndTimes[eIdx]}';
  }

  /// 获取某周的实际教室（优先使用本周临时修改的教室）
  String locationForWeek(int week) {
    final override = weekOverrides[week];
    if (override != null && override.overrideLocation.trim().isNotEmpty) {
      return override.overrideLocation.trim();
    }
    return location;
  }

  bool isCancelledInWeek(int week) => weekOverrides[week]?.cancelled ?? false;

  bool isActiveInWeek(int week) {
    if (isCancelledInWeek(week)) return false;
    if (week < startWeek || week > endWeek) return false;
    return switch (weekParity) {
      WeekParity.all => true,
      WeekParity.odd => week.isOdd,
      WeekParity.even => week.isEven,
    };
  }

  int effectiveReminderMinutes(int globalDefaultMinutes) {
    if (reminderMuted) return 0;
    return customReminderMinutes ?? globalDefaultMinutes;
  }

  CourseItem copyWith({
    String? id,
    String? name,
    int? weekday,
    int? startSection,
    int? endSection,
    int? startWeek,
    int? endWeek,
    WeekParity? weekParity,
    String? location,
    String? teacher,
    int? colorIndex,
    String? linkedNotebookId,
    bool? reminderMuted,
    int? customReminderMinutes,
    bool clearCustomReminder = false,
    Map<int, WeekOverride>? weekOverrides,
  }) {
    return CourseItem(
      id: id ?? this.id,
      name: name ?? this.name,
      weekday: weekday ?? this.weekday,
      startSection: startSection ?? this.startSection,
      endSection: endSection ?? this.endSection,
      startWeek: startWeek ?? this.startWeek,
      endWeek: endWeek ?? this.endWeek,
      weekParity: weekParity ?? this.weekParity,
      location: location ?? this.location,
      teacher: teacher ?? this.teacher,
      colorIndex: colorIndex ?? this.colorIndex,
      linkedNotebookId: linkedNotebookId ?? this.linkedNotebookId,
      reminderMuted: reminderMuted ?? this.reminderMuted,
      customReminderMinutes: clearCustomReminder
          ? null
          : (customReminderMinutes ?? this.customReminderMinutes),
      weekOverrides: weekOverrides ?? this.weekOverrides,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'weekday': weekday,
      'startSection': startSection,
      'endSection': endSection,
      'startWeek': startWeek,
      'endWeek': endWeek,
      'weekParity': weekParity.id,
      'location': location,
      'teacher': teacher,
      'colorIndex': colorIndex,
      'linkedNotebookId': linkedNotebookId,
      'reminderMuted': reminderMuted,
      'customReminderMinutes': customReminderMinutes,
      'weekOverrides': {
        for (final entry in weekOverrides.entries)
          entry.key.toString(): entry.value.toJson(),
      },
    };
  }

  factory CourseItem.fromJson(Map<String, dynamic> json) {
    final sWeek = ((json['startWeek'] as num?)?.toInt() ?? 1).clamp(1, 30);
    final eWeek = ((json['endWeek'] as num?)?.toInt() ?? 16).clamp(sWeek, 30);
    final rawOverrides = json['weekOverrides'] as Map<String, dynamic>? ?? const {};
    final parsedOverrides = <int, WeekOverride>{};
    for (final entry in rawOverrides.entries) {
      final w = int.tryParse(entry.key);
      if (w != null && entry.value is Map<String, dynamic>) {
        parsedOverrides[w] =
            WeekOverride.fromJson(entry.value as Map<String, dynamic>);
      }
    }

    return CourseItem(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '未命名课程',
      weekday: ((json['weekday'] as num?)?.toInt() ?? 1).clamp(1, 7),
      startSection: ((json['startSection'] as num?)?.toInt() ?? 1).clamp(1, 10),
      endSection: ((json['endSection'] as num?)?.toInt() ?? 2).clamp(1, 10),
      startWeek: sWeek,
      endWeek: eWeek,
      weekParity: WeekParity.fromId(json['weekParity'] as String?),
      location: json['location'] as String? ?? '',
      teacher: json['teacher'] as String? ?? '',
      colorIndex: (json['colorIndex'] as num?)?.toInt() ?? 0,
      linkedNotebookId: json['linkedNotebookId'] as String?,
      reminderMuted: json['reminderMuted'] as bool? ?? false,
      customReminderMinutes: (json['customReminderMinutes'] as num?)?.toInt(),
      weekOverrides: parsedOverrides,
    );
  }
}

/// 今日「下一节课」摘要信息
class NextClassInfo {
  const NextClassInfo({
    required this.course,
    required this.startTime,
    required this.location,
    required this.minutesUntilStart,
    required this.inProgress,
  });

  final CourseItem course;
  final String startTime;
  final String location;
  final int minutesUntilStart;
  final bool inProgress;
}

/// 查找当天下一节（或正在上的）课程
NextClassInfo? findNextClassToday({
  required List<CourseItem> courses,
  required int currentWeek,
  required List<String> sectionStartTimes,
  DateTime? now,
}) {
  final current = now ?? DateTime.now();
  final nowMinutes = current.hour * 60 + current.minute;

  final todayCourses = courses
      .where((c) => c.weekday == current.weekday && c.isActiveInWeek(currentWeek))
      .toList()
    ..sort((a, b) => a.startSection.compareTo(b.startSection));

  for (final course in todayCourses) {
    final sIdx = (course.startSection - 1).clamp(0, sectionStartTimes.length - 1);
    final startStr = sectionStartTimes[sIdx];
    final parts = startStr.split(':');
    final startMinutes =
        (int.tryParse(parts[0]) ?? 8) * 60 + (int.tryParse(parts[1]) ?? 0);

    final eIdx =
        (course.endSection - 1).clamp(0, kDefaultSectionEndTimes.length - 1);
    final endParts = kDefaultSectionEndTimes[eIdx].split(':');
    final endMinutes =
        (int.tryParse(endParts[0]) ?? 9) * 60 + (int.tryParse(endParts[1]) ?? 40);

    if (nowMinutes < startMinutes) {
      return NextClassInfo(
        course: course,
        startTime: startStr,
        location: course.locationForWeek(currentWeek),
        minutesUntilStart: startMinutes - nowMinutes,
        inProgress: false,
      );
    }
    if (nowMinutes >= startMinutes && nowMinutes <= endMinutes) {
      return NextClassInfo(
        course: course,
        startTime: startStr,
        location: course.locationForWeek(currentWeek),
        minutesUntilStart: 0,
        inProgress: true,
      );
    }
  }
  return null;
}

/// 待办事项条目（支持关联提醒时间标签）
class TodoItem {
  const TodoItem({
    required this.id,
    required this.title,
    this.dueLabel = '',
    this.reminderLabel = '',
    this.done = false,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String dueLabel;
  final String reminderLabel;
  final bool done;
  final int createdAt;

  TodoItem copyWith({
    String? id,
    String? title,
    String? dueLabel,
    String? reminderLabel,
    bool? done,
    int? createdAt,
  }) {
    return TodoItem(
      id: id ?? this.id,
      title: title ?? this.title,
      dueLabel: dueLabel ?? this.dueLabel,
      reminderLabel: reminderLabel ?? this.reminderLabel,
      done: done ?? this.done,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'dueLabel': dueLabel,
      'reminderLabel': reminderLabel,
      'done': done,
      'createdAt': createdAt,
    };
  }

  factory TodoItem.fromJson(Map<String, dynamic> json) {
    return TodoItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      dueLabel: json['dueLabel'] as String? ?? '',
      reminderLabel: json['reminderLabel'] as String? ?? '',
      done: json['done'] as bool? ?? false,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 课表解析器：支持 JSON 数组或常见文本行导入
class ScheduleParser {
  static List<CourseItem> parse(String rawInput, String Function() nextId) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return const [];

    if (trimmed.startsWith('[') || trimmed.startsWith('{')) {
      try {
        final decoded = jsonDecode(trimmed);
        final list = decoded is List
            ? decoded
            : (decoded is Map && decoded['courses'] is List)
                ? decoded['courses'] as List
                : const [];
        final result = <CourseItem>[];
        for (var i = 0; i < list.length; i++) {
          final item = list[i];
          if (item is Map<String, dynamic>) {
            final parsed = CourseItem.fromJson(item);
            result.add(
              parsed.copyWith(
                id: parsed.id.isEmpty ? nextId() : parsed.id,
                colorIndex: item['colorIndex'] is num ? parsed.colorIndex : i,
              ),
            );
          }
        }
        if (result.isNotEmpty) return result;
      } catch (_) {}
    }

    final lines = trimmed.split(RegExp(r'\r?\n'));
    final courses = <CourseItem>[];
    var colorCursor = 0;

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty || line.startsWith('#')) continue;

      final parts = line
          .split(RegExp(r'[|｜,，\t]+'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();

      String name = '';
      int? weekday;
      int? startSec;
      int? endSec;
      int startWeek = 1;
      int endWeek = 16;
      WeekParity parity = WeekParity.all;
      String location = '';
      String teacher = '';

      if (parts.length >= 2) {
        name = parts[0];
        for (var i = 1; i < parts.length; i++) {
          final seg = parts[i];
          weekday ??= _extractWeekday(seg);

          final wk = _extractWeeks(seg);
          if (wk != null) {
            startWeek = wk.$1;
            endWeek = wk.$2;
            parity = wk.$3;
            continue;
          }

          final secRange = _extractSections(seg);
          if (secRange != null) {
            startSec ??= secRange.$1;
            endSec ??= secRange.$2;
            continue;
          }

          if (_extractWeekday(seg) != null) continue;

          if (location.isEmpty && !seg.contains('老师') && !seg.contains('教授')) {
            location = seg;
          } else if (teacher.isEmpty) {
            teacher = seg;
          }
        }
      } else {
        weekday = _extractWeekday(line);
        final wk = _extractWeeks(line);
        if (wk != null) {
          startWeek = wk.$1;
          endWeek = wk.$2;
          parity = wk.$3;
        }
        final secRange = _extractSections(line);
        startSec = secRange?.$1;
        endSec = secRange?.$2;

        final tokens = line.split(RegExp(r'\s+'));
        final leftover = <String>[];
        for (final token in tokens) {
          if (_extractWeekday(token) != null ||
              _extractSections(token) != null ||
              _extractWeeks(token) != null) {
            continue;
          }
          leftover.add(token);
        }
        if (leftover.isNotEmpty) {
          name = leftover.first;
          if (leftover.length >= 2) location = leftover[1];
          if (leftover.length >= 3) teacher = leftover[2];
        }
      }

      if (name.isEmpty) continue;
      final s = (startSec ?? 1).clamp(1, 10);
      final e = (endSec ?? s).clamp(s, 10);

      courses.add(
        CourseItem(
          id: nextId(),
          name: name,
          weekday: weekday ?? 1,
          startSection: s,
          endSection: e,
          startWeek: startWeek,
          endWeek: endWeek,
          weekParity: parity,
          location: location,
          teacher: teacher,
          colorIndex: colorCursor++,
        ),
      );
    }

    return courses;
  }

  static int? _extractWeekday(String text) {
    const map = {
      '周一': 1,
      '星期一': 1,
      '周二': 2,
      '星期二': 2,
      '周三': 3,
      '星期三': 3,
      '周四': 4,
      '星期四': 4,
      '周五': 5,
      '星期五': 5,
      '周六': 6,
      '星期六': 6,
      '周日': 7,
      '周天': 7,
      '星期日': 7,
      '星期天': 7,
    };
    for (final entry in map.entries) {
      if (text.contains(entry.key)) return entry.value;
    }
    return null;
  }

  static (int, int)? _extractSections(String text) {
    final rangeMatch = RegExp(r'(\d{1,2})\s*[-~至到]\s*(\d{1,2})\s*节').firstMatch(text) ??
        (!text.contains('周')
            ? RegExp(r'(\d{1,2})\s*[-~至到]\s*(\d{1,2})').firstMatch(text)
            : null);
    if (rangeMatch != null) {
      final a = int.tryParse(rangeMatch.group(1) ?? '');
      final b = int.tryParse(rangeMatch.group(2) ?? '');
      if (a != null && b != null) return (a, b >= a ? b : a);
    }
    final singleMatch = RegExp(r'第?\s*(\d{1,2})\s*节').firstMatch(text);
    if (singleMatch != null) {
      final a = int.tryParse(singleMatch.group(1) ?? '');
      if (a != null) return (a, a);
    }
    return null;
  }

  static (int, int, WeekParity)? _extractWeeks(String text) {
    final match = RegExp(r'(\d{1,2})\s*[-~至到]\s*(\d{1,2})\s*周').firstMatch(text);
    if (match == null) return null;
    final a = (int.tryParse(match.group(1) ?? '') ?? 1).clamp(1, 30);
    final b = (int.tryParse(match.group(2) ?? '') ?? 16).clamp(a, 30);
    var parity = WeekParity.all;
    if (text.contains('单')) {
      parity = WeekParity.odd;
    } else if (text.contains('双')) {
      parity = WeekParity.even;
    }
    return (a, b, parity);
  }
}
