import 'dart:convert';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:shiye_notes/main.dart';
import 'package:shiye_notes/models/notebook.dart';
import 'package:shiye_notes/models/schedule.dart';
import 'package:shiye_notes/pages/vocab_book_page.dart';
import 'package:shiye_notes/services/notebook_store.dart';
import 'package:shiye_notes/services/office_export_service.dart';
import 'package:shiye_notes/services/schedule_ocr_service.dart';
import 'package:shiye_notes/services/vocab_lookup_service.dart';
import 'package:shiye_notes/widgets/notebook_form_sheet.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Fresh install starts completely empty without demo records', () async {
    final store = NotebookStore();
    await store.init();
    expect(store.totalCount, 0);
    expect(store.visibleNotebooks, isEmpty);
    expect(store.courses, isEmpty);
    expect(store.todos, isEmpty);
  });

  test('Secret vault masks unused partially and hides all chars when checked', () async {
    final store = NotebookStore();
    await store.init();

    final vault = await store.createNotebook(
      type: NotebookType.vault,
      title: '兑换码本',
      desc: '活动兑换码记录',
      coverTheme: BookCoverTheme.slate,
    );
    await store.addSecretEntries(
      bookId: vault.id,
      secrets: ['ABCD-1234-EFGH-5678'],
      label: '会员兑换码',
    );

    final entry = store.findNotebookById(vault.id)!.secretEntries.first;
    expect(entry.used, isFalse);
    expect(entry.usedAt, isNull);
    expect(entry.maskedDisplay, 'ABC••••678');

    await store.toggleSecretUsed(bookId: vault.id, entryId: entry.id);
    final checked = store.findNotebookById(vault.id)!.secretEntries.first;
    expect(checked.used, isTrue);
    expect(checked.usedAt, isNotNull);
    expect(checked.maskedDisplay, '••••••••••••');
  });

  test('Account book supports multi-row credentials per platform and updates', () async {
    final store = NotebookStore();
    await store.init();

    final accountBook = await store.createNotebook(
      type: NotebookType.account,
      title: '测试账号本',
      desc: '网站和软件账号',
      coverTheme: BookCoverTheme.violet,
    );
    await store.addAccountGroup(
      bookId: accountBook.id,
      platform: 'GitHub',
      siteUrl: 'github.com',
      username: 'alice_dev@example.com',
      password: 'SecretPassword99',
    );

    var group = store.findNotebookById(accountBook.id)!.accountGroups.first;
    expect(group.credentials.length, 1);
    expect(group.credentials.first.maskedUsername, 'ali••••com');
    expect(group.credentials.first.maskedPassword, 'Sec••••d99');

    await store.addCredentialToGroup(
      bookId: accountBook.id,
      groupId: group.id,
      username: 'second_user@example.com',
      password: 'AnotherPass88',
    );
    group = store.findNotebookById(accountBook.id)!.accountGroups.first;
    expect(group.credentials.length, 2);

    await store.updateAccountCredential(
      bookId: accountBook.id,
      groupId: group.id,
      credentialId: group.credentials.first.id,
      password: 'UpdatedPass777',
    );
    group = store.findNotebookById(accountBook.id)!.accountGroups.first;
    expect(group.credentials.first.password, 'UpdatedPass777');

    await store.deleteAccountCredential(
      bookId: accountBook.id,
      groupId: group.id,
      credentialId: group.credentials.first.id,
    );
    group = store.findNotebookById(accountBook.id)!.accountGroups.first;
    expect(group.credentials.length, 1);
  });

  test('Schedule parser parses weeks, parity, and store supports week switching & editing', () async {
    final store = NotebookStore();
    await store.init(seedIfEmpty: true);

    final parsed = ScheduleParser.parse(
      '线性代数 | 周一 3-4节 | 教B-102 | 刘老师 | 1-16周(单)\n'
      '操作系统 | 周四 5-6节 | 信息楼201 | 吴老师 | 2-12周(双)',
      store.nextId,
    );
    expect(parsed.length, 2);
    expect(parsed.first.startWeek, 1);
    expect(parsed.first.endWeek, 16);
    expect(parsed.first.weekParity, WeekParity.odd);
    expect(parsed.first.isActiveInWeek(5), isTrue);
    expect(parsed.first.isActiveInWeek(6), isFalse);

    expect(parsed.last.weekParity, WeekParity.even);
    expect(parsed.last.isActiveInWeek(6), isTrue);
    expect(parsed.last.isActiveInWeek(5), isFalse);

    await store.importCourses(parsed);
    await store.setCurrentWeek(6);
    expect(store.currentWeek, 6);

    final firstCourse = store.courses.first;
    await store.updateCourse(firstCourse.copyWith(location: '新教C-301'));
    expect(
      store.courses.firstWhere((c) => c.id == firstCourse.id).location,
      '新教C-301',
    );

    // 单周临时换教室与停课
    await store.setCourseWeekOverride(
      courseId: firstCourse.id,
      week: 5,
      override: const WeekOverride(overrideLocation: '临时B202'),
    );
    var updatedFirst = store.courses.firstWhere((c) => c.id == firstCourse.id);
    expect(updatedFirst.locationForWeek(5), '临时B202');
    expect(updatedFirst.locationForWeek(7), '新教C-301');

    await store.setCourseWeekOverride(
      courseId: firstCourse.id,
      week: 8,
      override: const WeekOverride(cancelled: true),
    );
    updatedFirst = store.courses.firstWhere((c) => c.id == firstCourse.id);
    expect(updatedFirst.isActiveInWeek(8), isFalse);
    expect(updatedFirst.isActiveInWeek(7), isTrue);

    // 全局提醒与单课静音
    await store.setDefaultReminderMinutes(10);
    expect(store.defaultReminderMinutes, 10);
    await store.setCourseReminder(courseId: firstCourse.id, muted: true);
    updatedFirst = store.courses.firstWhere((c) => c.id == firstCourse.id);
    expect(updatedFirst.effectiveReminderMinutes(store.defaultReminderMinutes), 0);

    // 下一节课计算 & 开学日期算周次
    final computedWeek = store.computeWeekFromStart(
      DateTime(2026, 9, 7),
      DateTime(2026, 9, 21),
    );
    expect(computedWeek, 3);

    final nextInfo = findNextClassToday(
      courses: store.courses,
      currentWeek: 5,
      sectionStartTimes: store.sectionStartTimes,
      now: DateTime(2026, 12, 7, 7, 45), // 周一 07:45
    );
    expect(nextInfo, isNotNull);
    expect(nextInfo!.course.name, '高等数学');
    expect(nextInfo.minutesUntilStart, 15);
  });

  test('Life reminder book supports daily app check-in and next-day reset', () async {
    final store = NotebookStore();
    await store.init(seedIfEmpty: true);

    expect(store.showWeekend, isTrue);
    expect(store.courses.any((c) => c.weekday == 6), isTrue);

    final remBook = await store.createNotebook(
      type: NotebookType.reminder,
      title: '每日签到',
      desc: '各软件打卡',
      coverTheme: BookCoverTheme.rose,
    );
    await store.addReminderEntry(
      bookId: remBook.id,
      title: 'B站每日签到',
      cycle: ReminderCycle.daily,
      remindTime: '09:00',
    );

    final day1 = DateTime(2026, 12, 6, 9, 5);
    final day2 = DateTime(2026, 12, 7, 9, 5);
    var entry = store.findNotebookById(remBook.id)!.reminderEntries.first;
    expect(entry.isDoneForCurrentPeriod(day1), isFalse);

    await store.toggleReminderCheckIn(
      bookId: remBook.id,
      entryId: entry.id,
      nowOverride: day1,
    );
    entry = store.findNotebookById(remBook.id)!.reminderEntries.first;
    expect(entry.streak, 1);
    expect(entry.isDoneForCurrentPeriod(day1), isTrue);
    expect(entry.isDoneForCurrentPeriod(day2), isFalse);
  });

  test('ScheduleGridOcrParser maps 2D OCR bounding boxes to courses without API key', () {
    final lines = <OcrTextLine>[
      const OcrTextLine(text: '周一', box: Rect.fromLTWH(120, 20, 80, 30)),
      const OcrTextLine(text: '周二', box: Rect.fromLTWH(280, 20, 80, 30)),
      const OcrTextLine(text: '周三', box: Rect.fromLTWH(440, 20, 80, 30)),
      const OcrTextLine(text: '1', box: Rect.fromLTWH(20, 100, 30, 30)),
      const OcrTextLine(text: '2', box: Rect.fromLTWH(20, 175, 30, 30)),
      const OcrTextLine(text: '3', box: Rect.fromLTWH(20, 250, 30, 30)),
      const OcrTextLine(text: '4', box: Rect.fromLTWH(20, 325, 30, 30)),
      const OcrTextLine(text: '高等数学', box: Rect.fromLTWH(115, 110, 90, 28)),
      const OcrTextLine(text: '教A102', box: Rect.fromLTWH(120, 150, 80, 24)),
      const OcrTextLine(text: '大学英语', box: Rect.fromLTWH(435, 260, 90, 28)),
      const OcrTextLine(text: '外语204', box: Rect.fromLTWH(440, 300, 80, 24)),
    ];

    var seq = 0;
    final parsed = ScheduleGridOcrParser.parse(
      lines: lines,
      imageWidth: 800,
      imageHeight: 680,
      nextId: () => 'ocr_${++seq}',
    );
    expect(parsed.length, 2);
    expect(parsed.first.name, '高等数学');
    expect(parsed.first.weekday, 1);
    expect(parsed.first.location, '教A102');
    expect(parsed.last.name, '大学英语');
    expect(parsed.last.weekday, 3);
    expect(parsed.last.location, '外语204');
  });

  testWidgets('HomeShell renders bookshelf with account, vault and ledger books', (tester) async {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final store = NotebookStore();
    await store.init(seedIfEmpty: true);

    await tester.pumpWidget(NotesApp(store: store));
    await tester.pumpAndSettle();

    expect(find.text('我的书架'), findsOneWidget);
    expect(find.text('常用账号本'), findsWidgets);
    expect(find.text('API与卡密本'), findsWidgets);
    expect(find.text('日常记账'), findsWidgets);
  });

  test('Auto-week advances across Mondays and computes from semester start', () async {
    final prevMon = DateTime(2026, 11, 23);
    SharedPreferences.setMockInitialValues({
      'app_v3_current_week': 5,
      'app_v3_last_week_monday': prevMon.toIso8601String(),
    });
    final store = NotebookStore();
    await store.init();
    await store.syncAutoWeek(DateTime(2026, 12, 7)); // Two Mondays later
    expect(store.currentWeek, 7);

    await store.setSemesterStartDate(DateTime(2026, 11, 2));
    await store.syncAutoWeek(DateTime(2026, 12, 7));
    expect(store.currentWeek, 6);
  });

  test('English vocab book supports row CRUD, batch import, and JSON round-trip', () async {
    final store = NotebookStore();
    await store.init();

    final vocabBook = await store.createNotebook(
      type: NotebookType.vocab,
      title: '四六级词汇',
      desc: '英文 + 音标 + 中文点击朗读',
      coverTheme: BookCoverTheme.teal,
    );
    await store.addVocabEntry(
      bookId: vocabBook.id,
      word: 'substantial',
      phonetic: '/səbˈstænʃl/',
      meaning: 'adj. 大量的；实质性的',
    );

    var entries = store.findNotebookById(vocabBook.id)!.vocabEntries;
    expect(entries.length, 1);
    expect(entries.first.word, 'substantial');
    expect(entries.first.phonetic, '/səbˈstænʃl/');
    expect(entries.first.meaning, 'adj. 大量的；实质性的');

    final parsed = parseVocabBatchLines(
      'inevitably | /ɪnˈevɪtəbli/ | adv. 不可避免地\n'
      'efficient /ɪˈfɪʃnt/ adj. 高效的',
      store.nextId,
    );
    expect(parsed.length, 2);
    expect(parsed.first.phonetic, '/ɪnˈevɪtəbli/');
    expect(parsed.last.word, 'efficient');
    expect(parsed.last.meaning, 'adj. 高效的');

    final imported = await store.importVocabBatch(
      bookId: vocabBook.id,
      entries: parsed,
    );
    expect(imported, 2);

    final updatedBook = store.findNotebookById(vocabBook.id)!;
    expect(updatedBook.vocabEntries.length, 3);
    expect(updatedBook.countLabel, '3词');

    final decoded = Notebook.fromJson(updatedBook.toJson());
    expect(decoded.type, NotebookType.vocab);
    expect(decoded.vocabEntries.length, 3);

    await store.deleteVocabEntry(
      bookId: vocabBook.id,
      entryId: updatedBook.vocabEntries.first.id,
    );
    expect(store.findNotebookById(vocabBook.id)!.vocabEntries.length, 2);
  });

  test('Batch deletion and Office OpenXML export (.docx/.xlsx/.pptx) work across books', () async {
    final store = NotebookStore();
    await store.init();

    final vault = await store.createNotebook(
      type: NotebookType.vault,
      title: '测试密钥本',
      desc: '批量导出与删除测试',
      coverTheme: BookCoverTheme.slate,
    );
    await store.addSecretEntries(
      bookId: vault.id,
      secrets: ['KEY-111', 'KEY-222', 'KEY-333'],
      label: '测试',
    );
    var savedVault = store.findNotebookById(vault.id)!;
    expect(savedVault.secretEntries.length, 3);

    final specAll = OfficeExportService.fromNotebook(savedVault);
    expect(specAll.plainText, contains('KEY-111'));
    expect(specAll.plainText, contains('KEY-333'));

    final docx = OfficeExportService.buildDocxBytes(specAll);
    final xlsx = OfficeExportService.buildXlsxBytes(specAll);
    final pptx = OfficeExportService.buildPptxBytes(specAll);
    for (final pkg in [docx, xlsx, pptx]) {
      expect(pkg.length, greaterThan(200));
      expect(pkg.sublist(0, 4), [0x50, 0x4B, 0x03, 0x04]); // PKZIP local header
    }
    expect(utf8.decode(docx, allowMalformed: true), contains('word/document.xml'));
    expect(utf8.decode(xlsx, allowMalformed: true), contains('xl/worksheets/sheet1.xml'));
    expect(utf8.decode(pptx, allowMalformed: true), contains('ppt/slides/slide1.xml'));

    final toDelete = {
      savedVault.secretEntries[0].id,
      savedVault.secretEntries[2].id,
    };
    await store.deleteSecretsBatch(bookId: vault.id, entryIds: toDelete);
    savedVault = store.findNotebookById(vault.id)!;
    expect(savedVault.secretEntries.length, 1);
    expect(savedVault.secretEntries.first.secret, 'KEY-222');
  });

  test('ScheduleGridOcrParser handles zfjwxt timetable with date sub-row, adjacent columns, and wrapped course names', () {
    // 模拟教务平台 1080x2400 截图：表头星期 + 12-07..12-13 日期副行 + 1-12 节 + 多行折行课程名
    final elements = <OcrTextLine>[
      // 星期表头 (y = 560)
      const OcrTextLine(text: '周一', box: Rect.fromLTWH(160, 550, 60, 28)),
      const OcrTextLine(text: '周二', box: Rect.fromLTWH(290, 550, 60, 28)),
      const OcrTextLine(text: '周三', box: Rect.fromLTWH(420, 550, 60, 28)),
      const OcrTextLine(text: '周四', box: Rect.fromLTWH(550, 550, 60, 28)),
      const OcrTextLine(text: '周五', box: Rect.fromLTWH(680, 550, 60, 28)),
      const OcrTextLine(text: '周六', box: Rect.fromLTWH(810, 550, 60, 28)),
      const OcrTextLine(text: '周日', box: Rect.fromLTWH(940, 550, 60, 28)),
      // 日期副行 12-07..12-13 (y = 620)
      const OcrTextLine(text: '12-07', box: Rect.fromLTWH(155, 610, 70, 24)),
      const OcrTextLine(text: '12-08', box: Rect.fromLTWH(285, 610, 70, 24)),
      const OcrTextLine(text: '12-09', box: Rect.fromLTWH(415, 610, 70, 24)),
      const OcrTextLine(text: '12-10', box: Rect.fromLTWH(545, 610, 70, 24)),
      const OcrTextLine(text: '12-11', box: Rect.fromLTWH(675, 610, 70, 24)),
      const OcrTextLine(text: '12-12', box: Rect.fromLTWH(805, 610, 70, 24)),
      const OcrTextLine(text: '12-13', box: Rect.fromLTWH(935, 610, 70, 24)),
      // 左侧 1-12 节次轴 (x = 35..80)
      for (var s = 1; s <= 12; s++)
        OcrTextLine(text: '$s', box: Rect.fromLTWH(42, 650.0 + (s - 1) * 120, 32, 26)),
      // 周一 1-2 节：专业英语 主A405
      const OcrTextLine(text: '专业', box: Rect.fromLTWH(155, 680, 70, 26)),
      const OcrTextLine(text: '英语', box: Rect.fromLTWH(155, 712, 70, 26)),
      const OcrTextLine(text: '主A405', box: Rect.fromLTWH(148, 746, 86, 26)),
      // 周二 1-2 节：冶金原理 主A401（紧挨周一）
      const OcrTextLine(text: '冶金原', box: Rect.fromLTWH(280, 680, 82, 26)),
      const OcrTextLine(text: '理', box: Rect.fromLTWH(300, 712, 36, 26)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(278, 746, 86, 26)),
      // 周三 1-2 节：电化学原理与测试技术 主A407
      const OcrTextLine(text: '电化学', box: Rect.fromLTWH(410, 680, 82, 26)),
      const OcrTextLine(text: '原理与', box: Rect.fromLTWH(410, 712, 82, 26)),
      const OcrTextLine(text: '测试技', box: Rect.fromLTWH(410, 744, 82, 26)),
      const OcrTextLine(text: '术', box: Rect.fromLTWH(430, 776, 36, 26)),
      const OcrTextLine(text: '主A407', box: Rect.fromLTWH(408, 810, 86, 26)),
      // 周一 3-4 节：文献检索与科技论文写作 主A401
      const OcrTextLine(text: '文献检', box: Rect.fromLTWH(148, 920, 82, 26)),
      const OcrTextLine(text: '索与科', box: Rect.fromLTWH(148, 952, 82, 26)),
      const OcrTextLine(text: '技论文', box: Rect.fromLTWH(148, 984, 82, 26)),
      const OcrTextLine(text: '写作', box: Rect.fromLTWH(160, 1016, 56, 26)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(148, 1048, 86, 26)),
      // 周二 3-4 节：材料热力学 主A403
      const OcrTextLine(text: '材料热', box: Rect.fromLTWH(278, 920, 82, 26)),
      const OcrTextLine(text: '力学', box: Rect.fromLTWH(290, 952, 56, 26)),
      const OcrTextLine(text: '主A403', box: Rect.fromLTWH(278, 986, 86, 26)),
      // 周四 5-6 节：材料物理学 主A401
      const OcrTextLine(text: '材料物', box: Rect.fromLTWH(538, 1160, 82, 26)),
      const OcrTextLine(text: '理学', box: Rect.fromLTWH(550, 1192, 56, 26)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(538, 1226, 86, 26)),
      // 周二 7-8 节：无机非金属材料 主A401
      const OcrTextLine(text: '无机非', box: Rect.fromLTWH(278, 1400, 82, 26)),
      const OcrTextLine(text: '金属材', box: Rect.fromLTWH(278, 1432, 82, 26)),
      const OcrTextLine(text: '料', box: Rect.fromLTWH(300, 1464, 36, 26)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(278, 1498, 86, 26)),
    ];

    var seq = 0;
    final parsed = ScheduleGridOcrParser.parse(
      lines: elements,
      elements: elements,
      imageWidth: 1080,
      imageHeight: 2400,
      nextId: () => 'c_${++seq}',
    );

    expect(parsed.any((c) => c.name.startsWith('12-')), isFalse);
    expect(parsed.length, 7);

    CourseItem byName(String n) => parsed.firstWhere((c) => c.name == n);
    expect(byName('专业英语').weekday, 1);
    expect(byName('专业英语').location, '主A405');
    expect(byName('文献检索与科技论文写作').weekday, 1);
    expect(byName('文献检索与科技论文写作').startSection, 3);
    expect(byName('文献检索与科技论文写作').location, '主A401');
    expect(byName('冶金原理').weekday, 2);
    expect(byName('冶金原理').location, '主A401');
    expect(byName('材料热力学').weekday, 2);
    expect(byName('材料热力学').location, '主A403');
    expect(byName('无机非金属材料').weekday, 2);
    expect(byName('无机非金属材料').startSection, 7);
    expect(byName('电化学原理与测试技术').weekday, 3);
    expect(byName('电化学原理与测试技术').location, '主A407');
    expect(byName('材料物理学').weekday, 4);
    expect(byName('材料物理学').startSection, 5);
  });

  test('VocabLookupService provides instant phonetic and Chinese meaning for core words', () async {
    final res = await VocabLookupService.lookup('many');
    expect(res.phonetic, isNotEmpty);
    expect(res.meaning, contains('许多'));
  });

  test('Custom notebook cover image, color and tag persist via applyNotebookFormResult and JSON', () async {
    final store = NotebookStore();
    await store.init();

    await applyNotebookFormResult(
      store,
      const NotebookFormResult(
        type: NotebookType.vault,
        title: '自定义封面本',
        desc: '含封面图片与颜色',
        coverTag: '私密',
        coverTheme: BookCoverTheme.slate,
        customColorValue: 0xFF1D4ED8,
        coverImagePath: '/mock/path/cover.jpg',
      ),
    );

    final created = store.visibleNotebooks.first;
    expect(created.tag, '私密');
    expect(created.customColorValue, 0xFF1D4ED8);
    expect(created.coverImagePath, '/mock/path/cover.jpg');

    final decoded = Notebook.fromJson(created.toJson());
    expect(decoded.tag, '私密');
    expect(decoded.customColorValue, 0xFF1D4ED8);
    expect(decoded.coverImagePath, '/mock/path/cover.jpg');

    await applyNotebookFormResult(
      store,
      const NotebookFormResult(
        type: NotebookType.vault,
        title: '自定义封面本',
        desc: '',
        coverTag: '密钥',
        coverTheme: BookCoverTheme.blue,
        customColorValue: null,
        coverImagePath: '',
      ),
      existing: created,
    );
    final updated = store.findNotebookById(created.id)!;
    expect(updated.customColorValue, isNull);
    expect(updated.coverImagePath, isEmpty);
    expect(updated.coverTheme, BookCoverTheme.blue);
  });

  test('ScheduleGridOcrParser isolates 460x1024 zfjwxt timetable with merged header line and glued 10:15 left axis', () {
    // 复现用户 460x1024 课表截图场景：合行表头 + 左轴 HH:MM 粘连 + 紧密相邻第 1-3 列 + 第 3 列 7-8 节无机非金属材料
    final mergedHeaderLine = const OcrTextLine(
      text: '周一 周二 周三 周四 周五 周六 周日',
      box: Rect.fromLTWH(64, 232, 386, 20),
    );
    final elements = <OcrTextLine>[
      const OcrTextLine(text: '周一', box: Rect.fromLTWH(72, 232, 32, 18)),
      const OcrTextLine(text: '周二', box: Rect.fromLTWH(128, 232, 32, 18)),
      const OcrTextLine(text: '周三', box: Rect.fromLTWH(184, 232, 32, 18)),
      const OcrTextLine(text: '周四', box: Rect.fromLTWH(240, 232, 32, 18)),
      const OcrTextLine(text: '周五', box: Rect.fromLTWH(296, 232, 32, 18)),
      const OcrTextLine(text: '周六', box: Rect.fromLTWH(352, 232, 32, 18)),
      const OcrTextLine(text: '周日', box: Rect.fromLTWH(408, 232, 32, 18)),
      const OcrTextLine(text: '12-07', box: Rect.fromLTWH(70, 264, 36, 14)),
      const OcrTextLine(text: '12-08', box: Rect.fromLTWH(126, 264, 36, 14)),
      const OcrTextLine(text: '12-09', box: Rect.fromLTWH(182, 264, 36, 14)),
      // 左轴：节次 + 下面对应时刻（每节高度 ~58px，行1从 y=288 开始）
      for (var s = 1; s <= 12; s++) ...[
        OcrTextLine(text: '$s', box: Rect.fromLTWH(24, 294.0 + (s - 1) * 58, 16, 14)),
        OcrTextLine(
          text: const [
            '08:10', '09:00', '10:15', '11:05', '14:00', '14:50',
            '15:50', '16:40', '17:30', '19:00', '19:50', '20:40',
          ][s - 1],
          box: Rect.fromLTWH(16, 318.0 + (s - 1) * 58, 38, 13),
        ),
      ],
      // 周一 1-2 节
      const OcrTextLine(text: '专业英', box: Rect.fromLTWH(64, 296, 46, 15)),
      const OcrTextLine(text: '语', box: Rect.fromLTWH(78, 314, 18, 15)),
      const OcrTextLine(text: '主A405', box: Rect.fromLTWH(62, 336, 50, 14)),
      // 周二 1-2 节
      const OcrTextLine(text: '冶金原', box: Rect.fromLTWH(120, 296, 46, 15)),
      const OcrTextLine(text: '理', box: Rect.fromLTWH(134, 314, 18, 15)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(118, 336, 50, 14)),
      // 周三 1-2 节
      const OcrTextLine(text: '电化学', box: Rect.fromLTWH(176, 296, 46, 15)),
      const OcrTextLine(text: '原理与', box: Rect.fromLTWH(176, 314, 46, 15)),
      const OcrTextLine(text: '测试技', box: Rect.fromLTWH(176, 332, 46, 15)),
      const OcrTextLine(text: '术', box: Rect.fromLTWH(190, 350, 18, 15)),
      const OcrTextLine(text: '主A407', box: Rect.fromLTWH(174, 370, 50, 14)),
      // 周一 3-4 节（模拟左轴 10:15 粘连到索与科）
      const OcrTextLine(text: '文献检', box: Rect.fromLTWH(64, 412, 46, 15)),
      const OcrTextLine(text: '10:15索与科', box: Rect.fromLTWH(16, 430, 96, 15)),
      const OcrTextLine(text: '技论文', box: Rect.fromLTWH(64, 448, 46, 15)),
      const OcrTextLine(text: '写作', box: Rect.fromLTWH(70, 466, 34, 15)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(62, 486, 50, 14)),
      // 周二 3-4 节
      const OcrTextLine(text: '材料热', box: Rect.fromLTWH(120, 412, 46, 15)),
      const OcrTextLine(text: '力学', box: Rect.fromLTWH(126, 430, 34, 15)),
      const OcrTextLine(text: '主A403', box: Rect.fromLTWH(118, 450, 50, 14)),
      // 周四 5-6 节
      const OcrTextLine(text: '材料物', box: Rect.fromLTWH(232, 528, 46, 15)),
      const OcrTextLine(text: '理学', box: Rect.fromLTWH(238, 546, 34, 15)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(230, 566, 50, 14)),
      // 周三 7-8 节：无机非金属材料
      const OcrTextLine(text: '无机非', box: Rect.fromLTWH(176, 644, 46, 15)),
      const OcrTextLine(text: '金属材', box: Rect.fromLTWH(176, 662, 46, 15)),
      const OcrTextLine(text: '料', box: Rect.fromLTWH(190, 680, 18, 15)),
      const OcrTextLine(text: '主A401', box: Rect.fromLTWH(174, 700, 50, 14)),
    ];

    var seq = 0;
    final parsed = ScheduleGridOcrParser.parse(
      lines: [mergedHeaderLine, ...elements],
      elements: elements,
      imageWidth: 460,
      imageHeight: 1024,
      nextId: () => 's_${++seq}',
    );

    expect(parsed.any((c) => c.name.contains('10:15')), isFalse);
    expect(parsed.length, 7);

    CourseItem byName(String n) => parsed.firstWhere((c) => c.name == n);
    expect(byName('专业英语').weekday, 1);
    expect(byName('专业英语').startSection, 1);
    expect(byName('专业英语').location, '主A405');
    expect(byName('文献检索与科技论文写作').weekday, 1);
    expect(byName('文献检索与科技论文写作').startSection, 3);
    expect(byName('冶金原理').weekday, 2);
    expect(byName('冶金原理').location, '主A401');
    expect(byName('材料热力学').weekday, 2);
    expect(byName('材料热力学').location, '主A403');
    expect(byName('电化学原理与测试技术').weekday, 3);
    expect(byName('电化学原理与测试技术').location, '主A407');
    expect(byName('无机非金属材料').weekday, 3);
    expect(byName('无机非金属材料').startSection, 7);
    expect(byName('材料物理学').weekday, 4);
    expect(byName('材料物理学').startSection, 5);
  });
}
