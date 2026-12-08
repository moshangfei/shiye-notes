import 'dart:math' show max;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/schedule.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../services/schedule_ocr_service.dart';
import '../widgets/share_export_sheet.dart';
import 'notebook_detail_page.dart';

/// 课程表页面：
/// - 仅在今日仍有课程时显示顶部 1 行「下一节课」轻提示
/// - 周次切换 / 日期星期表头 / 自定义节次时间轴
/// - 课程详情联动：打开课程笔记本、+ 记作业/DDL、单周临时停课/换教室、单课提醒
/// - ⚙ 课表设置：课前提醒、开学日期自动算周次、自定义每节课上课时间
class SchedulePage extends StatefulWidget {
  const SchedulePage({super.key, required this.store});

  final NotebookStore store;

  @override
  State<SchedulePage> createState() => _SchedulePageState();
}

class _SchedulePageState extends State<SchedulePage> {
  static const int _minSections = 10;
  static const int _maxSections = 12;
  static const double _rowHeight = 56;
  static const double _axisWidth = 42;

  void _openWeekPicker() {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        final primary = Theme.of(sheetCtx).colorScheme.primary;
        final onPrimary = Theme.of(sheetCtx).colorScheme.onPrimary;
        final border = Theme.of(sheetCtx).dividerColor;

        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 34,
                    height: 4,
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '切换周次（当前第 ${widget.store.currentWeek} 周）',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 5,
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.7,
                  ),
                  itemCount: 20,
                  itemBuilder: (_, idx) {
                    final week = idx + 1;
                    final selected = week == widget.store.currentWeek;
                    return InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () {
                        widget.store.setCurrentWeek(week);
                        Navigator.of(sheetCtx).pop();
                      },
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: selected ? primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: selected ? primary : border,
                            width: 0.9,
                          ),
                        ),
                        child: Text(
                          '第$week周',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w600 : FontWeight.w400,
                            color: selected ? onPrimary : null,
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openImportSheet({ImageSource? initialSource}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _ImportScheduleSheet(
        store: widget.store,
        initialSource: initialSource,
      ),
    );
  }

  Future<void> _openPhotoSchedulePicker() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                '拍照 / 相册读课表',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('自动识别课表照片中的课程、周几、节次与教室'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照读课表'),
              onTap: () => Navigator.of(sheetCtx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选图导入'),
              onTap: () => Navigator.of(sheetCtx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    _openImportSheet(initialSource: source);
  }

  void _openCourseForm({CourseItem? initial}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (_) => _CourseFormSheet(
        store: widget.store,
        initial: initial,
      ),
    );
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        return ListenableBuilder(
          listenable: widget.store,
          builder: (ctx, _) {
            final semStart = widget.store.semesterStartDate;
            final semLabel = semStart == null
                ? '未绑定（每逢周一仍自动 +1 周）'
                : '${semStart.year}-${semStart.month.toString().padLeft(2, '0')}-${semStart.day.toString().padLeft(2, '0')}';

            return SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '课表设置',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 14),
                    // 1. 课前提醒设置（全局默认）
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '课前提醒',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          widget.store.defaultReminderMinutes == 0
                              ? '已关闭'
                              : '提前 ${widget.store.defaultReminderMinutes} 分钟',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Theme.of(ctx)
                                .colorScheme
                                .onSurface
                                .withAlpha(140),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      children: [0, 10, 15, 30].map((min) {
                        final selected =
                            widget.store.defaultReminderMinutes == min;
                        return ChoiceChip(
                          label: Text(min == 0 ? '关闭' : '提前$min分钟'),
                          selected: selected,
                          onSelected: (_) =>
                              widget.store.setDefaultReminderMinutes(min),
                        );
                      }).toList(),
                    ),
                    const Divider(height: 24),
                    // 2. 开学第一周日期（自动计算当前周次）
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('开学第一周日期'),
                      subtitle: Text(semLabel),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (semStart != null)
                            TextButton(
                              onPressed: () =>
                                  widget.store.setSemesterStartDate(null),
                              child: const Text('清除'),
                            ),
                          TextButton(
                            onPressed: () async {
                              final picked = await showDatePicker(
                                context: ctx,
                                initialDate: semStart ?? DateTime.now(),
                                firstDate: DateTime(2020),
                                lastDate: DateTime(2035),
                              );
                              if (picked != null) {
                                await widget.store.setSemesterStartDate(picked);
                              }
                            },
                            child: const Text('选择日期'),
                          ),
                        ],
                      ),
                    ),
                    // 3. 自定义每节课上课时间
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('每节课上课时间'),
                      subtitle: Text(
                        '第1节 ${widget.store.sectionStartTimes.first} · 第5节 ${widget.store.sectionStartTimes[4]}',
                      ),
                      trailing: TextButton(
                        onPressed: () => _openSectionTimesEditor(),
                        child: const Text('自定义'),
                      ),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('显示周末（周六、周日）'),
                      value: widget.store.showWeekend,
                      onChanged: widget.store.setShowWeekend,
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('显示非本周或停课课程（灰显）'),
                      value: widget.store.showNonCurrentWeek,
                      onChanged: widget.store.setShowNonCurrentWeek,
                    ),
                    const Divider(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        Icons.delete_sweep_outlined,
                        color: Theme.of(ctx).colorScheme.error,
                      ),
                      title: Text(
                        '清空当前课表',
                        style: TextStyle(
                          color: Theme.of(ctx).colorScheme.error,
                        ),
                      ),
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await widget.store.clearCourses();
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openSectionTimesEditor() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return ListenableBuilder(
          listenable: widget.store,
          builder: (sheetCtx, _) {
            final times = widget.store.sectionStartTimes;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      '自定义各节上课时间',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 320,
                      child: ListView.separated(
                        itemCount: times.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, idx) {
                          final parts = times[idx].split(':');
                          final initial = TimeOfDay(
                            hour: int.tryParse(parts[0]) ?? 8,
                            minute: int.tryParse(parts[1]) ?? 0,
                          );
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('第 ${idx + 1} 节上课时间'),
                            trailing: TextButton(
                              onPressed: () async {
                                final picked = await showTimePicker(
                                  context: sheetCtx,
                                  initialTime: initial,
                                );
                                if (picked != null) {
                                  final formatted =
                                      '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                                  await widget.store
                                      .updateSectionStartTime(idx, formatted);
                                }
                              },
                              child: Text(times[idx]),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  /// 一键记作业/DDL，同步到「待办」Tab
  Future<void> _openQuickHomeworkSheet(CourseItem course) async {
    final titleCtrl = TextEditingController(text: '[${course.name}] ');
    final dueCtrl = TextEditingController();
    String reminderChoice = '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final bottomInset = MediaQuery.of(sheetCtx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '记作业 / DDL（${course.name}）',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      autofocus: true,
                      decoration: const InputDecoration(
                        labelText: '作业或考试内容',
                        hintText: '如：[高数] 第五章课后题',
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: dueCtrl,
                      decoration: const InputDecoration(
                        labelText: '截止时间（可选）',
                        hintText: '如：下周一课前 / 周五 18:00',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '提醒时间',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: ['', '今晚20:00', '明早08:00', '课前1小时'].map((opt) {
                        return ChoiceChip(
                          label: Text(opt.isEmpty ? '不提醒' : opt),
                          selected: reminderChoice == opt,
                          onSelected: (_) =>
                              setSheetState(() => reminderChoice = opt),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final title = titleCtrl.text.trim();
                        if (title.isEmpty) return;
                        await widget.store.addTodo(
                          title,
                          dueLabel: dueCtrl.text.trim(),
                          reminderLabel: reminderChoice,
                        );
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已添加到待办清单')),
                          );
                        }
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('添加到待办'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    titleCtrl.dispose();
    dueCtrl.dispose();
  }

  /// 本周临时调课（第 X 周停课或临时更换教室，不影响其他周）
  Future<void> _openWeekOverrideSheet(CourseItem course, int week) async {
    final currentOverride = course.weekOverrides[week];
    bool cancelled = currentOverride?.cancelled ?? false;
    final locCtrl = TextEditingController(
      text: currentOverride?.overrideLocation ?? '',
    );

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (sheetCtx, setSheetState) {
            final bottomInset = MediaQuery.of(sheetCtx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '第 $week 周临时调整（${course.name}）',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '仅对第 $week 周生效，不改变整学期原课表。',
                      style: TextStyle(
                        fontSize: 12,
                        color: Theme.of(sheetCtx)
                            .colorScheme
                            .onSurface
                            .withAlpha(140),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('第 $week 周停课'),
                      value: cancelled,
                      onChanged: (v) => setSheetState(() => cancelled = v),
                    ),
                    if (!cancelled) ...[
                      const SizedBox(height: 6),
                      TextField(
                        controller: locCtrl,
                        decoration: InputDecoration(
                          labelText: '第 $week 周临时教室（留空则用原教室）',
                          hintText: '原教室：${course.location.isEmpty ? "未填" : course.location}',
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () async {
                              await widget.store.setCourseWeekOverride(
                                courseId: course.id,
                                week: week,
                                override: null,
                              );
                              if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                            },
                            child: const Text('恢复默认'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            onPressed: () async {
                              await widget.store.setCourseWeekOverride(
                                courseId: course.id,
                                week: week,
                                override: WeekOverride(
                                  cancelled: cancelled,
                                  overrideLocation: locCtrl.text.trim(),
                                ),
                              );
                              if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                            },
                            child: const Text('保存本周调整'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    locCtrl.dispose();
  }

  void _openCourseDetail(CourseItem course) {
    final week = widget.store.currentWeek;
    final effectiveLocation = course.locationForWeek(week);
    final isCancelled = course.isCancelledInWeek(week);

    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        return ListenableBuilder(
          listenable: widget.store,
          builder: (ctx, _) {
            final latestCourse = widget.store.courses.firstWhere(
              (c) => c.id == course.id,
              orElse: () => course,
            );
            final muted =
                Theme.of(ctx).colorScheme.onSurface.withAlpha(145);
            final remMin = latestCourse
                .effectiveReminderMinutes(widget.store.defaultReminderMinutes);

            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 34,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(ctx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            latestCourse.name,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        // 单课快捷提醒切换胶囊
                        InkWell(
                          onTap: () {
                            widget.store.setCourseReminder(
                              courseId: latestCourse.id,
                              muted: !latestCourse.reminderMuted,
                            );
                          },
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(ctx)
                                  .colorScheme
                                  .onSurface
                                  .withAlpha(14),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  remMin == 0
                                      ? Icons.notifications_off_outlined
                                      : Icons.notifications_active_outlined,
                                  size: 14,
                                  color: muted,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  remMin == 0 ? '已静音' : '课前$remMin分',
                                  style: TextStyle(fontSize: 11.5, color: muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _DetailInfoRow(
                      icon: Icons.access_time_rounded,
                      text:
                          '${latestCourse.weekdayLabel} ${latestCourse.sectionLabel}（${latestCourse.timeRangeLabel(widget.store.sectionStartTimes)}）',
                      color: muted,
                    ),
                    const SizedBox(height: 5),
                    _DetailInfoRow(
                      icon: Icons.date_range_outlined,
                      text: isCancelled
                          ? '${latestCourse.weekRangeLabel} · 第$week周停课'
                          : latestCourse.weekRangeLabel,
                      color: muted,
                    ),
                    if (effectiveLocation.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      _DetailInfoRow(
                        icon: Icons.place_outlined,
                        text: effectiveLocation,
                        color: muted,
                      ),
                    ],
                    if (latestCourse.teacher.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      _DetailInfoRow(
                        icon: Icons.person_outline_rounded,
                        text: latestCourse.teacher,
                        color: muted,
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              Navigator.of(ctx).pop();
                              final book = await widget.store
                                  .openOrCreateCourseNotebook(latestCourse);
                              if (!mounted) return;
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => NotebookDetailPage(
                                    store: widget.store,
                                    bookId: book.id,
                                  ),
                                ),
                              );
                            },
                            style: FilledButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.menu_book_outlined, size: 17),
                            label: const Text('打开笔记本'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _openQuickHomeworkSheet(latestCourse);
                            },
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.add_task_rounded, size: 17),
                            label: const Text('记作业/DDL'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _openWeekOverrideSheet(latestCourse, week);
                            },
                            child: const Text('本周调课/停课'),
                          ),
                        ),
                        Expanded(
                          child: TextButton(
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              _openCourseForm(initial: latestCourse);
                            },
                            child: const Text('编辑课程'),
                          ),
                        ),
                        Expanded(
                          child: TextButton(
                            onPressed: () async {
                              Navigator.of(ctx).pop();
                              await widget.store.deleteCourse(latestCourse.id);
                            },
                            style: TextButton.styleFrom(
                              foregroundColor: Theme.of(ctx).colorScheme.error,
                            ),
                            child: const Text('删除'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final week = widget.store.currentWeek;
        final courses = widget.store.courses;
        final times = widget.store.sectionStartTimes;
        final hasWeekendCourse = courses.any((c) => c.weekday > 5);
        final dayCount =
            (widget.store.showWeekend || hasWeekendCourse) ? 7 : 5;
        final borderColor = Theme.of(context).dividerColor;
        final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);

        final now = DateTime.now();
        final monday = now.subtract(Duration(days: now.weekday - 1));
        final todayClassCount = courses
            .where((c) => c.weekday == now.weekday && c.isActiveInWeek(week))
            .length;
        final nextClass = findNextClassToday(
          courses: courses,
          currentWeek: week,
          sectionStartTimes: times,
          now: now,
        );

        final sectionCount = courses
            .fold<int>(_minSections, (m, c) => max(m, c.endSection))
            .clamp(_minSections, _maxSections);

        final visibleCourses = courses.where((c) {
          if (c.weekday > dayCount) return false;
          if (!widget.store.showNonCurrentWeek && !c.isActiveInWeek(week)) {
            return false;
          }
          return true;
        }).toList()
          ..sort((a, b) {
            final aActive = a.isActiveInWeek(week) ? 1 : 0;
            final bActive = b.isActiveInWeek(week) ? 1 : 0;
            return aActive.compareTo(bActive);
          });

        return Scaffold(
          backgroundColor: widget.store.hasWallpaper ? Colors.transparent : null,
          appBar: AppBar(
            backgroundColor: widget.store.hasWallpaper ? Colors.transparent : null,
            titleSpacing: 16,
            title: InkWell(
              onTap: _openWeekPicker,
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '第 $week 周',
                          style: const TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.keyboard_arrow_down_rounded, size: 20),
                      ],
                    ),
                    Text(
                      '${now.month}月 · 今日 $todayClassCount 节课',
                      style: TextStyle(fontSize: 11, color: muted),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              IconButton(
                tooltip: '分享课表 (Word/Excel/PPT)',
                icon: const Icon(Icons.ios_share_outlined, size: 20),
                onPressed: () => showShareExportSheet(
                  context,
                  OfficeExportService.fromCourses(widget.store.courses, week),
                ),
              ),
              IconButton(
                tooltip: '拍照读课表',
                icon: const Icon(Icons.document_scanner_outlined, size: 20),
                onPressed: _openPhotoSchedulePicker,
              ),
              TextButton(
                onPressed: _openImportSheet,
                child: const Text('导入'),
              ),
              IconButton(
                tooltip: '添加课程',
                icon: const Icon(Icons.add_rounded),
                onPressed: () => _openCourseForm(),
              ),
              IconButton(
                tooltip: '课表设置',
                icon: const Icon(Icons.tune_rounded, size: 20),
                onPressed: _openSettingsSheet,
              ),
            ],
          ),
          body: Column(
            children: [
              // 仅在今日还有课/正在上课时显示的极简 1 行「下一节课」提示
              if (nextClass != null)
                _NextClassStrip(
                  info: nextClass,
                  onTap: () => _openCourseDetail(nextClass.course),
                ),
              // 星期 + 日期表头
              Container(
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: widget.store.hasWallpaper
                      ? Theme.of(context).colorScheme.surface.withAlpha(216)
                      : Theme.of(context).colorScheme.surface,
                  border: Border(
                    top: BorderSide(color: borderColor, width: 0.7),
                    bottom: BorderSide(color: borderColor, width: 0.8),
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: _axisWidth,
                      child: Center(
                        child: Text(
                          '${now.month}月',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                    ...List.generate(dayCount, (idx) {
                      const labels = ['一', '二', '三', '四', '五', '六', '日'];
                      final date = monday.add(Duration(days: idx));
                      final isToday = now.weekday == idx + 1;
                      return Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isToday
                                  ? Theme.of(context).colorScheme.primary
                                  : null,
                              borderRadius: BorderRadius.circular(7),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '周${labels[idx]}',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: isToday
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                    color: isToday
                                        ? Theme.of(context)
                                            .colorScheme
                                            .onPrimary
                                        : null,
                                  ),
                                ),
                                Text(
                                  '${date.day}',
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isToday
                                        ? Theme.of(context)
                                            .colorScheme
                                            .onPrimary
                                            .withAlpha(200)
                                        : muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
              // 课表网格区域（节次与自定义上课时间轴）
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: SizedBox(
                    height: sectionCount * _rowHeight,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final colWidth =
                            (constraints.maxWidth - _axisWidth) / dayCount;

                        return Stack(
                          children: [
                            Column(
                              children: List.generate(sectionCount, (secIdx) {
                                final isBreakLine = secIdx == 3 || secIdx == 7;
                                return Container(
                                  height: _rowHeight,
                                  decoration: BoxDecoration(
                                    border: Border(
                                      bottom: BorderSide(
                                        color: isBreakLine
                                            ? borderColor
                                            : borderColor.withAlpha(110),
                                        width: isBreakLine ? 1.2 : 0.6,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      SizedBox(
                                        width: _axisWidth,
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              '${secIdx + 1}',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600,
                                                color: Theme.of(context)
                                                    .colorScheme
                                                    .onSurface
                                                    .withAlpha(185),
                                              ),
                                            ),
                                            Text(
                                              secIdx < times.length ? times[secIdx] : '',
                                              style: TextStyle(
                                                fontSize: 9,
                                                color: muted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ),
                            ...visibleCourses.map((course) {
                              final active = course.isActiveInWeek(week);
                              final cancelled = course.isCancelledInWeek(week);
                              final effectiveLoc = course.locationForWeek(week);
                              final start =
                                  course.startSection.clamp(1, sectionCount);
                              final end =
                                  course.endSection.clamp(start, sectionCount);
                              final top = (start - 1) * _rowHeight + 2;
                              final height = (end - start + 1) * _rowHeight - 4;
                              final left = _axisWidth +
                                  (course.weekday - 1) * colWidth +
                                  2;
                              final style = course.colorStyle;

                              return Positioned(
                                top: top,
                                left: left,
                                width: colWidth - 4,
                                height: height,
                                child: Material(
                                  color: active
                                      ? style.bg
                                      : Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withAlpha(12),
                                  borderRadius: BorderRadius.circular(8),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => _openCourseDetail(course),
                                    child: Container(
                                      padding: const EdgeInsets.all(5),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: active
                                              ? style.border
                                              : borderColor,
                                          width: 0.9,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          if (!active)
                                            Text(
                                              cancelled ? '已停课' : '非本周',
                                              style: TextStyle(
                                                fontSize: 8.5,
                                                color: muted,
                                              ),
                                            ),
                                          Text(
                                            course.name,
                                            maxLines: 3,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w600,
                                              height: 1.22,
                                              decoration: cancelled
                                                  ? TextDecoration.lineThrough
                                                  : null,
                                              color: active
                                                  ? style.title
                                                  : muted,
                                            ),
                                          ),
                                          if (effectiveLoc.isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              '@$effectiveLoc',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 9.5,
                                                color: active
                                                    ? style.sub
                                                    : muted,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              );
                            }),
                            if (widget.store.courses.isEmpty)
                              Positioned.fill(
                                left: _axisWidth,
                                child: Center(
                                  child: Container(
                                    margin: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                    ),
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .surface
                                          .withAlpha(240),
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: borderColor,
                                        width: 0.9,
                                      ),
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Text(
                                          '还没有课程',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 6),
                                        Text(
                                          '可直接拍照/相册识别教务课表，或手动添加课程',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: muted,
                                          ),
                                        ),
                                        const SizedBox(height: 14),
                                        FilledButton.icon(
                                          onPressed: () => _openImportSheet(
                                            initialSource: ImageSource.camera,
                                          ),
                                          icon: const Icon(
                                            Icons.photo_camera_outlined,
                                            size: 18,
                                          ),
                                          label: const Text('拍照读课表'),
                                        ),
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            OutlinedButton.icon(
                                              onPressed: () => _openImportSheet(
                                                initialSource:
                                                    ImageSource.gallery,
                                              ),
                                              icon: const Icon(
                                                Icons.photo_library_outlined,
                                                size: 16,
                                              ),
                                              label: const Text('相册识图'),
                                            ),
                                            const SizedBox(width: 8),
                                            TextButton(
                                              onPressed: () =>
                                                  _openCourseForm(),
                                              child: const Text('手动添加'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NextClassStrip extends StatelessWidget {
  const _NextClassStrip({required this.info, required this.onTap});

  final NextClassInfo info;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.secondary;
    final statusText = info.inProgress
        ? '上课中 · ${info.course.name}'
        : '下一节 ${info.startTime} · ${info.course.name}';
    final tailText = info.inProgress
        ? (info.location.isNotEmpty ? '@${info.location}' : '')
        : [
            if (info.location.isNotEmpty) '@${info.location}',
            '${info.minutesUntilStart}分钟后',
          ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
        color: accent.withAlpha(18),
        child: Row(
          children: [
            Icon(Icons.schedule_rounded, size: 14, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                tailText.isEmpty ? statusText : '$statusText  $tailText',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: accent,
                ),
              ),
            ),
            Icon(Icons.chevron_right_rounded, size: 16, color: accent),
          ],
        ),
      ),
    );
  }
}

class _DetailInfoRow extends StatelessWidget {
  const _DetailInfoRow({
    required this.icon,
    required this.text,
    required this.color,
  });

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 13.5, color: color),
          ),
        ),
      ],
    );
  }
}

/// 课表批量导入弹窗
class _ImportScheduleSheet extends StatefulWidget {
  const _ImportScheduleSheet({
    required this.store,
    this.initialSource,
  });

  final NotebookStore store;
  final ImageSource? initialSource;

  @override
  State<_ImportScheduleSheet> createState() => _ImportScheduleSheetState();
}

class _ImportScheduleSheetState extends State<_ImportScheduleSheet> {
  final TextEditingController _inputCtrl = TextEditingController();
  bool _replaceExisting = false;
  bool _createNotebooks = false;
  bool _recognizing = false;
  List<CourseItem> _preview = const [];

  static const String _sampleText =
      '线性代数 | 周一 3-4节 | 教B-102 | 刘老师 | 1-16周\n'
      '计算机网络 | 周二 1-2节 | 信息楼405 | 周老师 | 1-16周\n'
      '操作系统 | 周四 3-4节 | 信息楼201 | 吴老师 | 1-16周(双)\n'
      '体育选修 | 周五 7-8节 | 田径场 | 1-14周';

  @override
  void initState() {
    super.initState();
    if (widget.initialSource != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pickPhotoAndOcr(widget.initialSource!);
      });
    }
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  void _reparse() {
    var tempCounter = 0;
    final parsed = ScheduleParser.parse(
      _inputCtrl.text,
      () => 'preview_${++tempCounter}',
    );
    setState(() => _preview = parsed);
  }

  Future<void> _pickPhotoAndOcr(ImageSource source) async {
    setState(() => _recognizing = true);
    try {
      final outcome = await ScheduleOcrService.pickAndRecognize(
        nextId: widget.store.nextId,
        source: source,
      );
      if (!mounted) return;
      if (outcome.cancelled) return;
      if (outcome.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(outcome.errorMessage!)),
        );
        return;
      }
      if (outcome.courses.isNotEmpty) {
        _inputCtrl.text = outcome.courses
            .map(
              (c) =>
                  '${c.name} | ${c.weekdayLabel} ${c.sectionLabel}'
                  '${c.location.isNotEmpty ? ' | ${c.location}' : ''}',
            )
            .join('\n');
        _reparse();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('离线识别成功：共 ${outcome.courses.length} 门课程')),
        );
      } else {
        if (outcome.rawText.isNotEmpty) {
          _inputCtrl.text = outcome.rawText;
          _reparse();
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              outcome.rawText.isNotEmpty
                  ? '已提取图片文字到下方，请补充“周一 1-2节”格式后导入'
                  : '未识别到清晰课程文字，请正对课表拍照或换张清晰截图',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _recognizing = false);
    }
  }

  Future<void> _confirmImport() async {
    final parsed = ScheduleParser.parse(
      _inputCtrl.text,
      widget.store.nextId,
    );
    if (parsed.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('未识别到有效课程，请检查格式')),
      );
      return;
    }

    final count = await widget.store.importCourses(
      parsed,
      replaceExisting: _replaceExisting,
      createNotebooksForCourses: _createNotebooks,
    );

    if (!mounted) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('已成功导入 $count 门课程')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(context).dividerColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '导入课表',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                Row(
                  children: [
                    TextButton.icon(
                      onPressed: _recognizing
                          ? null
                          : () => _pickPhotoAndOcr(ImageSource.camera),
                      icon: const Icon(Icons.photo_camera_outlined, size: 17),
                      label: Text(_recognizing ? '识别中' : '拍照'),
                    ),
                    TextButton.icon(
                      onPressed: _recognizing
                          ? null
                          : () => _pickPhotoAndOcr(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: const Text('相册'),
                    ),
                    TextButton(
                      onPressed: () {
                        _inputCtrl.text = _sampleText;
                        _reparse();
                      },
                      child: const Text('示例'),
                    ),
                  ],
                ),
              ],
            ),
            Text(
              '支持粘贴文本（课程 | 周几 节次 | 教室 | 老师 | 周次）或教务导出的 JSON。',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface.withAlpha(145),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _inputCtrl,
              maxLines: 6,
              minLines: 5,
              onChanged: (_) => _reparse(),
              style: const TextStyle(fontSize: 12.5, height: 1.5),
              decoration: const InputDecoration(
                hintText:
                    '高等数学 | 周一 1-2节 | 教A-203 | 张老师 | 1-16周\n大学英语 | 周二 3-4节 | 博学楼105 | 1-16周(单)',
              ),
            ),
            const SizedBox(height: 10),
            if (_preview.isNotEmpty)
              Text(
                '已识别 ${_preview.length} 门课程：${_preview.map((c) => '${c.name}(${c.weekdayLabel}${c.sectionLabel})').join('、')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Theme.of(context).colorScheme.secondary,
                ),
              ),
            const SizedBox(height: 6),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _createNotebooks,
              onChanged: (v) => setState(() => _createNotebooks = v ?? true),
              title: const Text('同时在书架创建同名课程笔记本', style: TextStyle(fontSize: 13)),
            ),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              value: _replaceExisting,
              onChanged: (v) => setState(() => _replaceExisting = v ?? false),
              title: const Text('覆盖当前已有课表', style: TextStyle(fontSize: 13)),
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _confirmImport,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                _preview.isEmpty ? '确认导入' : '确认导入 (${_preview.length} 门)',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 添加 / 编辑单门课程弹窗
class _CourseFormSheet extends StatefulWidget {
  const _CourseFormSheet({
    required this.store,
    this.initial,
  });

  final NotebookStore store;
  final CourseItem? initial;

  @override
  State<_CourseFormSheet> createState() => _CourseFormSheetState();
}

class _CourseFormSheetState extends State<_CourseFormSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _locationCtrl;
  late final TextEditingController _teacherCtrl;
  late int _weekday;
  late int _startSec;
  late int _endSec;
  late int _startWeek;
  late int _endWeek;
  late WeekParity _parity;
  late int _colorIndex;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final c = widget.initial;
    _nameCtrl = TextEditingController(text: c?.name ?? '');
    _locationCtrl = TextEditingController(text: c?.location ?? '');
    _teacherCtrl = TextEditingController(text: c?.teacher ?? '');
    _weekday = c?.weekday ?? 1;
    _startSec = c?.startSection ?? 1;
    _endSec = c?.endSection ?? 2;
    _startWeek = c?.startWeek ?? 1;
    _endWeek = c?.endWeek ?? 16;
    _parity = c?.weekParity ?? WeekParity.all;
    _colorIndex =
        c?.colorIndex ?? widget.store.courses.length % kCourseStyles.length;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _locationCtrl.dispose();
    _teacherCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) return;

    final nextEndSec = _endSec < _startSec ? _startSec : _endSec;
    final nextEndWeek = _endWeek < _startWeek ? _startWeek : _endWeek;

    if (_isEditing) {
      await widget.store.updateCourse(
        widget.initial!.copyWith(
          name: name,
          weekday: _weekday,
          startSection: _startSec,
          endSection: nextEndSec,
          startWeek: _startWeek,
          endWeek: nextEndWeek,
          weekParity: _parity,
          location: _locationCtrl.text.trim(),
          teacher: _teacherCtrl.text.trim(),
          colorIndex: _colorIndex,
        ),
      );
    } else {
      await widget.store.addCourse(
        CourseItem(
          id: widget.store.nextId(),
          name: name,
          weekday: _weekday,
          startSection: _startSec,
          endSection: nextEndSec,
          startWeek: _startWeek,
          endWeek: nextEndWeek,
          weekParity: _parity,
          location: _locationCtrl.text.trim(),
          teacher: _teacherCtrl.text.trim(),
          colorIndex: _colorIndex,
        ),
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isEditing ? '编辑课程' : '添加课程',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _nameCtrl,
              autofocus: !_isEditing,
              decoration: const InputDecoration(labelText: '课程名称'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _weekday,
                    decoration: const InputDecoration(labelText: '星期'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('周一')),
                      DropdownMenuItem(value: 2, child: Text('周二')),
                      DropdownMenuItem(value: 3, child: Text('周三')),
                      DropdownMenuItem(value: 4, child: Text('周四')),
                      DropdownMenuItem(value: 5, child: Text('周五')),
                      DropdownMenuItem(value: 6, child: Text('周六')),
                      DropdownMenuItem(value: 7, child: Text('周日')),
                    ],
                    onChanged: (v) => setState(() => _weekday = v ?? 1),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _startSec,
                    decoration: const InputDecoration(labelText: '开始节'),
                    items: List.generate(
                      10,
                      (i) => DropdownMenuItem(value: i + 1, child: Text('第${i + 1}节')),
                    ),
                    onChanged: (v) {
                      setState(() {
                        _startSec = v ?? 1;
                        if (_endSec < _startSec) _endSec = _startSec;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _endSec,
                    decoration: const InputDecoration(labelText: '结束节'),
                    items: List.generate(
                      10,
                      (i) => DropdownMenuItem(value: i + 1, child: Text('第${i + 1}节')),
                    ),
                    onChanged: (v) => setState(() => _endSec = v ?? _startSec),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _startWeek,
                    decoration: const InputDecoration(labelText: '起始周'),
                    items: List.generate(
                      20,
                      (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}周')),
                    ),
                    onChanged: (v) {
                      setState(() {
                        _startWeek = v ?? 1;
                        if (_endWeek < _startWeek) _endWeek = _startWeek;
                      });
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    value: _endWeek,
                    decoration: const InputDecoration(labelText: '结束周'),
                    items: List.generate(
                      20,
                      (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}周')),
                    ),
                    onChanged: (v) => setState(() => _endWeek = v ?? _startWeek),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<WeekParity>(
                    value: _parity,
                    decoration: const InputDecoration(labelText: '频率'),
                    items: WeekParity.values
                        .map((p) => DropdownMenuItem(value: p, child: Text(p.label)))
                        .toList(),
                    onChanged: (v) => setState(() => _parity = v ?? WeekParity.all),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _locationCtrl,
                    decoration: const InputDecoration(labelText: '教室（可选）'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _teacherCtrl,
                    decoration: const InputDecoration(labelText: '老师（可选）'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: List.generate(kCourseStyles.length, (i) {
                final style = kCourseStyles[i];
                final selected = i == _colorIndex % kCourseStyles.length;
                return GestureDetector(
                  onTap: () => setState(() => _colorIndex = i),
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: style.bg,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? Theme.of(context).colorScheme.primary
                            : style.border,
                        width: selected ? 2.2 : 1.2,
                      ),
                    ),
                    child: selected
                        ? Icon(Icons.check_rounded, size: 16, color: style.title)
                        : null,
                  ),
                );
              }),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(_isEditing ? '保存修改' : '添加到课表'),
            ),
          ],
        ),
      ),
    );
  }
}
