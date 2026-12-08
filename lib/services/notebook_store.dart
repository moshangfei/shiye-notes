import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/notebook.dart';
import '../models/schedule.dart';

enum ShelfFilter { all, pinned }

enum ShelfSort { updated, created, title }

/// 全局状态仓库：多类型本子书架（笔记本 / 记账本 / 密钥本）+ 课程表 + 待办清单
class NotebookStore extends ChangeNotifier {
  static const String _notebooksKey = 'app_v3_notebooks';
  static const String _coursesKey = 'app_v3_courses';
  static const String _todosKey = 'app_v3_todos';
  static const String _themeKey = 'app_v3_dark_mode';
  static const String _weekKey = 'app_v3_current_week';
  static const String _showNonWeekKey = 'app_v3_show_non_week';
  static const String _semesterStartKey = 'app_v3_semester_start';
  static const String _sectionTimesKey = 'app_v3_section_times';
  static const String _reminderMinutesKey = 'app_v3_reminder_minutes';
  static const String _showWeekendKey = 'app_v3_show_weekend';
  static const String _wpModeKey = 'app_v3_wp_mode';
  static const String _wpPresetKey = 'app_v3_wp_preset';
  static const String _wpImageKey = 'app_v3_wp_image';
  static const String _wpOpacityKey = 'app_v3_wp_opacity';
  static const String _wpBlurKey = 'app_v3_wp_blur';
  static const String _vaultClassicKey = 'app_v3_vault_classic_style';
  static const String _lastWeekMondayKey = 'app_v3_last_week_monday';

  final List<Notebook> _notebooks = [];
  final List<CourseItem> _courses = [];
  final List<TodoItem> _todos = [];

  bool _loaded = false;
  bool _isDarkMode = false;
  int _currentWeek = 1;
  bool _showNonCurrentWeek = true;
  bool _showWeekend = true; // 默认显示周末，方便周末实验课排课
  DateTime? _semesterStartDate;
  List<String> _sectionStartTimes = [...kDefaultSectionStartTimes];
  int _defaultReminderMinutes = 15; // 全局课前提醒（0 表示关闭）
  String _wallpaperMode = 'none'; // 'none' | 'preset' | 'image'
  String _wallpaperPreset = 'mist';
  String _wallpaperImagePath = '';
  double _wallpaperOpacity = 0.28;
  double _wallpaperBlur = 0.0;
  bool _vaultClassicStyle = false;
  DateTime? _lastWeekMonday;
  ShelfFilter _filter = ShelfFilter.all;
  ShelfSort _sort = ShelfSort.updated;
  String _searchQuery = '';
  int _uidCounter = 0;

  bool get loaded => _loaded;
  bool get isDarkMode => _isDarkMode;
  int get currentWeek => _currentWeek;
  bool get showNonCurrentWeek => _showNonCurrentWeek;
  bool get showWeekend => _showWeekend;
  DateTime? get semesterStartDate => _semesterStartDate;
  List<String> get sectionStartTimes => List.unmodifiable(_sectionStartTimes);
  int get defaultReminderMinutes => _defaultReminderMinutes;
  String get wallpaperMode => _wallpaperMode;
  String get wallpaperPreset => _wallpaperPreset;
  String get wallpaperImagePath => _wallpaperImagePath;
  double get wallpaperOpacity => _wallpaperOpacity;
  double get wallpaperBlur => _wallpaperBlur;
  bool get vaultClassicStyle => _vaultClassicStyle;
  bool get hasWallpaper =>
      _wallpaperMode == 'preset' ||
      (_wallpaperMode == 'image' && _wallpaperImagePath.isNotEmpty);
  ShelfFilter get filter => _filter;
  ShelfSort get sort => _sort;
  String get searchQuery => _searchQuery;
  int get totalCount => _notebooks.length;
  List<CourseItem> get courses => List.unmodifiable(_courses);
  List<TodoItem> get todos => List.unmodifiable(_todos);

  List<Notebook> get visibleNotebooks {
    final q = _searchQuery.trim().toLowerCase();

    final filtered = _notebooks.where((book) {
      if (_filter == ShelfFilter.pinned && !book.pinned) return false;
      if (q.isEmpty) return true;

      final matchBook = book.title.toLowerCase().contains(q) ||
          book.tag.toLowerCase().contains(q) ||
          book.desc.toLowerCase().contains(q);
      final matchNotes = book.notes.any(
        (n) =>
            n.title.toLowerCase().contains(q) ||
            n.content.toLowerCase().contains(q),
      );
      final matchSecrets = book.secretEntries.any(
        (s) => s.label.toLowerCase().contains(q),
      );
      final matchAccounts = book.accountGroups.any(
        (g) =>
            g.platform.toLowerCase().contains(q) ||
            g.siteUrl.toLowerCase().contains(q),
      );
      final matchLedger = book.ledgerEntries.any(
        (l) =>
            l.category.toLowerCase().contains(q) ||
            l.remark.toLowerCase().contains(q),
      );
      final matchReminders = book.reminderEntries.any(
        (r) =>
            r.title.toLowerCase().contains(q) ||
            r.note.toLowerCase().contains(q),
      );
      final matchVocab = book.vocabEntries.any(
        (v) =>
            v.word.toLowerCase().contains(q) ||
            v.phonetic.toLowerCase().contains(q) ||
            v.meaning.toLowerCase().contains(q),
      );
      return matchBook ||
          matchNotes ||
          matchSecrets ||
          matchAccounts ||
          matchLedger ||
          matchReminders ||
          matchVocab;
    }).toList();

    filtered.sort((a, b) {
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      return switch (_sort) {
        ShelfSort.title => a.title.compareTo(b.title),
        ShelfSort.created => b.createdAt.compareTo(a.createdAt),
        ShelfSort.updated => b.updatedAt.compareTo(a.updatedAt),
      };
    });

    return filtered;
  }

  Notebook? findNotebookById(String id) {
    for (final book in _notebooks) {
      if (book.id == id) return book;
    }
    return null;
  }

  Notebook? findNotebookByTitle(String title) {
    final target = title.trim().toLowerCase();
    for (final book in _notebooks) {
      if (book.title.trim().toLowerCase() == target) return book;
    }
    return null;
  }

  Future<void> init({bool seedIfEmpty = false}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _isDarkMode = prefs.getBool(_themeKey) ?? false;
      _currentWeek = (prefs.getInt(_weekKey) ?? 5).clamp(1, 20);
      _showNonCurrentWeek = prefs.getBool(_showNonWeekKey) ?? true;
      _showWeekend = prefs.getBool(_showWeekendKey) ?? true;
      _defaultReminderMinutes = prefs.getInt(_reminderMinutesKey) ?? 15;
      _wallpaperMode = prefs.getString(_wpModeKey) ?? 'none';
      _wallpaperPreset = prefs.getString(_wpPresetKey) ?? 'mist';
      _wallpaperImagePath = prefs.getString(_wpImageKey) ?? '';
      _wallpaperOpacity = prefs.getDouble(_wpOpacityKey) ?? 0.28;
      _wallpaperBlur = prefs.getDouble(_wpBlurKey) ?? 0.0;
      _vaultClassicStyle = prefs.getBool(_vaultClassicKey) ?? false;

      final semStartStr = prefs.getString(_semesterStartKey);
      if (semStartStr != null && semStartStr.isNotEmpty) {
        _semesterStartDate = DateTime.tryParse(semStartStr);
      }
      final lastMonStr = prefs.getString(_lastWeekMondayKey);
      if (lastMonStr != null && lastMonStr.isNotEmpty) {
        _lastWeekMonday = DateTime.tryParse(lastMonStr);
      }
      await syncAutoWeek();

      final timesList = prefs.getStringList(_sectionTimesKey);
      if (timesList != null && timesList.length >= 10) {
        _sectionStartTimes = [
          ...timesList.take(kDefaultSectionStartTimes.length),
          if (timesList.length < kDefaultSectionStartTimes.length)
            ...kDefaultSectionStartTimes.skip(timesList.length),
        ];
      }

      final rawBooks = prefs.getString(_notebooksKey);
      if (rawBooks != null && rawBooks.isNotEmpty) {
        final decoded = jsonDecode(rawBooks) as List<dynamic>;
        _notebooks
          ..clear()
          ..addAll(decoded.whereType<Map<String, dynamic>>().map(Notebook.fromJson));
      } else if (seedIfEmpty) {
        _notebooks
          ..clear()
          ..addAll(_defaultNotebooks());
      }

      final rawCourses = prefs.getString(_coursesKey);
      if (rawCourses != null && rawCourses.isNotEmpty) {
        final decoded = jsonDecode(rawCourses) as List<dynamic>;
        _courses
          ..clear()
          ..addAll(decoded.whereType<Map<String, dynamic>>().map(CourseItem.fromJson));
      } else if (seedIfEmpty) {
        _courses
          ..clear()
          ..addAll(_defaultCourses());
      }

      final rawTodos = prefs.getString(_todosKey);
      if (rawTodos != null && rawTodos.isNotEmpty) {
        final decoded = jsonDecode(rawTodos) as List<dynamic>;
        _todos
          ..clear()
          ..addAll(decoded.whereType<Map<String, dynamic>>().map(TodoItem.fromJson));
      } else if (seedIfEmpty) {
        _todos
          ..clear()
          ..addAll(_defaultTodos());
      }

      if (rawBooks == null && seedIfEmpty) {
        await _persistAll();
      }
    } catch (_) {
      if (_notebooks.isEmpty && seedIfEmpty) {
        _notebooks.addAll(_defaultNotebooks());
        _courses.addAll(_defaultCourses());
        _todos.addAll(_defaultTodos());
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> toggleDarkMode() async {
    _isDarkMode = !_isDarkMode;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_themeKey, _isDarkMode);
    } catch (_) {}
  }

  Future<void> clearWallpaper() async {
    _wallpaperMode = 'none';
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_wpModeKey, _wallpaperMode);
    } catch (_) {}
  }

  Future<void> setWallpaperPreset(String presetId, {bool? darkModeHint}) async {
    _wallpaperMode = 'preset';
    _wallpaperPreset = presetId;
    if (darkModeHint != null) {
      _isDarkMode = darkModeHint;
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_wpModeKey, _wallpaperMode);
      await prefs.setString(_wpPresetKey, _wallpaperPreset);
      if (darkModeHint != null) {
        await prefs.setBool(_themeKey, _isDarkMode);
      }
    } catch (_) {}
  }

  Future<void> setWallpaperImage(String imagePath) async {
    _wallpaperMode = 'image';
    _wallpaperImagePath = imagePath;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_wpModeKey, _wallpaperMode);
      await prefs.setString(_wpImageKey, _wallpaperImagePath);
    } catch (_) {}
  }

  Future<void> setWallpaperOpacity(double opacity) async {
    _wallpaperOpacity = opacity.clamp(0.0, 0.85);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_wpOpacityKey, _wallpaperOpacity);
    } catch (_) {}
  }

  Future<void> setWallpaperBlur(double blur) async {
    _wallpaperBlur = blur.clamp(0.0, 12.0);
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_wpBlurKey, _wallpaperBlur);
    } catch (_) {}
  }

  Future<void> setVaultClassicStyle(bool classic) async {
    if (_vaultClassicStyle == classic) return;
    _vaultClassicStyle = classic;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_vaultClassicKey, _vaultClassicStyle);
    } catch (_) {}
  }

  void setFilter(ShelfFilter filter) {
    if (_filter == filter) return;
    _filter = filter;
    notifyListeners();
  }

  void setSort(ShelfSort sort) {
    if (_sort == sort) return;
    _sort = sort;
    notifyListeners();
  }

  void setSearchQuery(String query) {
    if (_searchQuery == query) return;
    _searchQuery = query;
    notifyListeners();
  }

  // ================= 本子操作（支持笔记/记账/密钥本） =================
  Future<Notebook> createNotebook({
    NotebookType type = NotebookType.note,
    required String title,
    String tag = '',
    String desc = '',
    BookCoverTheme coverTheme = BookCoverTheme.white,
    String coverImagePath = '',
    int? customColorValue,
  }) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final resolvedTag = tag.trim().isEmpty ? type.defaultTag : tag.trim();
    final book = Notebook(
      id: nextId(),
      type: type,
      title: title.trim(),
      tag: resolvedTag,
      desc: desc.trim(),
      coverTheme: coverTheme,
      pinned: false,
      createdAt: now,
      updatedAt: now,
      coverImagePath: coverImagePath,
      customColorValue: customColorValue,
    );
    _notebooks.insert(0, book);
    notifyListeners();
    await _persistNotebooks();
    return book;
  }

  Future<void> updateNotebook({
    required String bookId,
    required String title,
    String tag = '',
    String desc = '',
    BookCoverTheme? coverTheme,
    String? coverImagePath,
    int? customColorValue,
    bool clearCustomColor = false,
  }) async {
    final index = _notebooks.indexWhere((b) => b.id == bookId);
    if (index == -1) return;
    final current = _notebooks[index];
    _notebooks[index] = current.copyWith(
      title: title.trim(),
      tag: tag.trim(),
      desc: desc.trim(),
      coverTheme: coverTheme ?? current.coverTheme,
      coverImagePath: coverImagePath ?? current.coverImagePath,
      customColorValue: customColorValue,
      clearCustomColor: clearCustomColor,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> togglePin(String bookId) async {
    final index = _notebooks.indexWhere((b) => b.id == bookId);
    if (index == -1) return;
    final current = _notebooks[index];
    _notebooks[index] = current.copyWith(pinned: !current.pinned);
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteNotebook(String bookId) async {
    _notebooks.removeWhere((b) => b.id == bookId);
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 普通笔记操作 =================
  Future<NoteItem> createNote(String bookId) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final note = NoteItem(
      id: nextId(),
      title: '',
      content: '',
      createdAt: now,
      updatedAt: now,
    );
    final index = _notebooks.indexWhere((b) => b.id == bookId);
    if (index != -1) {
      final book = _notebooks[index];
      _notebooks[index] = book.copyWith(
        updatedAt: now,
        notes: [note, ...book.notes],
      );
      notifyListeners();
      await _persistNotebooks();
    }
    return note;
  }

  Future<void> saveNote({
    required String bookId,
    required NoteItem note,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;

    final book = _notebooks[bookIndex];
    final now = DateTime.now().millisecondsSinceEpoch;
    final updatedNote = note.copyWith(updatedAt: now);

    final notes = [...book.notes];
    final noteIndex = notes.indexWhere((n) => n.id == note.id);
    if (noteIndex == -1) {
      notes.insert(0, updatedNote);
    } else {
      notes[noteIndex] = updatedNote;
    }

    _notebooks[bookIndex] = book.copyWith(updatedAt: now, notes: notes);
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteNote({
    required String bookId,
    required String noteId,
  }) async {
    await deleteNotesBatch(bookId: bookId, noteIds: {noteId});
  }

  Future<void> deleteNotesBatch({
    required String bookId,
    required Set<String> noteIds,
  }) async {
    if (noteIds.isEmpty) return;
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      notes: book.notes.where((n) => !noteIds.contains(n.id)).toList(),
    );
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 密钥本表格操作 =================
  Future<void> addSecretEntries({
    required String bookId,
    required List<String> secrets,
    String label = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final cleaned = secrets.map((s) => s.trim()).where((s) => s.isNotEmpty).toList();
    if (cleaned.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final created = cleaned
        .map(
          (secret) => SecretEntry(
            id: nextId(),
            secret: secret,
            label: label.trim(),
            used: false,
            createdAt: now,
          ),
        )
        .toList();

    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      secretEntries: [...created, ...book.secretEntries],
    );
    notifyListeners();
    await _persistNotebooks();
  }

  /// 勾选/取消勾选 √（代表是否已使用），勾选时记录 √ 选时间
  Future<void> toggleSecretUsed({
    required String bookId,
    required String entryId,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;

    final book = _notebooks[bookIndex];
    final now = DateTime.now().millisecondsSinceEpoch;
    final updatedEntries = book.secretEntries.map((entry) {
      if (entry.id != entryId) return entry;
      final nextUsed = !entry.used;
      return entry.copyWith(
        used: nextUsed,
        usedAt: nextUsed ? now : null,
        clearUsedAt: !nextUsed,
      );
    }).toList();

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      secretEntries: updatedEntries,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> updateSecretEntry({
    required String bookId,
    required String entryId,
    required String secret,
    String label = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final trimmed = secret.trim();
    if (trimmed.isEmpty) return;

    final book = _notebooks[bookIndex];
    final now = DateTime.now().millisecondsSinceEpoch;
    final updated = book.secretEntries.map((entry) {
      if (entry.id != entryId) return entry;
      return entry.copyWith(secret: trimmed, label: label.trim());
    }).toList();

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      secretEntries: updated,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteSecretEntry({
    required String bookId,
    required String entryId,
  }) async {
    await deleteSecretsBatch(bookId: bookId, entryIds: {entryId});
  }

  Future<void> deleteSecretsBatch({
    required String bookId,
    required Set<String> entryIds,
  }) async {
    if (entryIds.isEmpty) return;
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      secretEntries:
          book.secretEntries.where((e) => !entryIds.contains(e.id)).toList(),
    );
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 记账本操作 =================
  Future<void> addLedgerEntry({
    required String bookId,
    required double amount,
    required bool isExpense,
    required String category,
    String remark = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1 || amount <= 0) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = LedgerEntry(
      id: nextId(),
      amount: amount,
      isExpense: isExpense,
      category: category,
      remark: remark.trim(),
      createdAt: now,
    );

    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      ledgerEntries: [entry, ...book.ledgerEntries],
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteLedgerEntry({
    required String bookId,
    required String entryId,
  }) async {
    await deleteLedgerBatch(bookId: bookId, entryIds: {entryId});
  }

  Future<void> deleteLedgerBatch({
    required String bookId,
    required Set<String> entryIds,
  }) async {
    if (entryIds.isEmpty) return;
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      ledgerEntries:
          book.ledgerEntries.where((e) => !entryIds.contains(e.id)).toList(),
    );
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 账号本操作（软件/网址分组 + 多账号密码行） =================
  Future<void> addAccountGroup({
    required String bookId,
    required String platform,
    String siteUrl = '',
    required String username,
    required String password,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final p = platform.trim();
    final u = username.trim();
    final pw = password.trim();
    if (p.isEmpty || u.isEmpty || pw.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final group = AccountGroup(
      id: nextId(),
      platform: p,
      siteUrl: siteUrl.trim(),
      updatedAt: now,
      credentials: [
        AccountCredential(
          id: nextId(),
          username: u,
          password: pw,
          updatedAt: now,
        ),
      ],
    );

    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      accountGroups: [group, ...book.accountGroups],
    );
    notifyListeners();
    await _persistNotebooks();
  }

  /// 在同一软件/网址分类下再多开一行账号和密码
  Future<void> addCredentialToGroup({
    required String bookId,
    required String groupId,
    required String username,
    required String password,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final u = username.trim();
    final pw = password.trim();
    if (u.isEmpty || pw.isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];
    final updatedGroups = book.accountGroups.map((g) {
      if (g.id != groupId) return g;
      return g.copyWith(
        updatedAt: now,
        credentials: [
          ...g.credentials,
          AccountCredential(
            id: nextId(),
            username: u,
            password: pw,
            updatedAt: now,
          ),
        ],
      );
    }).toList();

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      accountGroups: updatedGroups,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  /// 更新单行账号或密码
  Future<void> updateAccountCredential({
    required String bookId,
    required String groupId,
    required String credentialId,
    String? username,
    String? password,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];

    final updatedGroups = book.accountGroups.map((g) {
      if (g.id != groupId) return g;
      final updatedCreds = g.credentials.map((c) {
        if (c.id != credentialId) return c;
        return c.copyWith(
          username: username != null && username.trim().isNotEmpty
              ? username.trim()
              : c.username,
          password: password != null && password.trim().isNotEmpty
              ? password.trim()
              : c.password,
          updatedAt: now,
        );
      }).toList();
      return g.copyWith(updatedAt: now, credentials: updatedCreds);
    }).toList();

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      accountGroups: updatedGroups,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteAccountCredential({
    required String bookId,
    required String groupId,
    required String credentialId,
  }) async {
    await deleteAccountCredentialsBatch(
      bookId: bookId,
      credentialIds: {credentialId},
    );
  }

  /// 批量删除勾选的账号行（若某软件分组被删空，一并清理空分组）
  Future<void> deleteAccountCredentialsBatch({
    required String bookId,
    required Set<String> credentialIds,
  }) async {
    if (credentialIds.isEmpty) return;
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];

    final updatedGroups = <AccountGroup>[];
    for (final g in book.accountGroups) {
      final left = g.credentials
          .where((c) => !credentialIds.contains(c.id))
          .toList();
      if (left.isNotEmpty) {
        final modified = left.length != g.credentials.length;
        updatedGroups.add(
          modified ? g.copyWith(updatedAt: now, credentials: left) : g,
        );
      }
    }

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      accountGroups: updatedGroups,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 生活提醒 / 软件签到操作 =================
  Future<void> addReminderEntry({
    required String bookId,
    required String title,
    ReminderCycle cycle = ReminderCycle.daily,
    String remindTime = '09:00',
    String note = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1 || title.trim().isEmpty) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = ReminderEntry(
      id: nextId(),
      title: title.trim(),
      cycle: cycle,
      remindTime: remindTime.trim(),
      note: note.trim(),
      streak: 0,
      createdAt: now,
    );

    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      reminderEntries: [entry, ...book.reminderEntries],
    );
    notifyListeners();
    await _persistNotebooks();
  }

  /// 一键签到/完成当前周期打卡
  Future<void> toggleReminderCheckIn({
    required String bookId,
    required String entryId,
    DateTime? nowOverride,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;

    final nowDt = nowOverride ?? DateTime.now();
    final nowMs = nowDt.millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];

    final updated = book.reminderEntries.map((entry) {
      if (entry.id != entryId) return entry;
      if (entry.isDoneForCurrentPeriod(nowDt)) {
        return entry.copyWith(
          streak: entry.streak > 0 ? entry.streak - 1 : 0,
          clearLastDoneAt: true,
        );
      }
      return entry.copyWith(
        streak: entry.streak + 1,
        lastDoneAt: nowMs,
      );
    }).toList();

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: nowMs,
      reminderEntries: updated,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> updateReminderEntry({
    required String bookId,
    required String entryId,
    required String title,
    required ReminderCycle cycle,
    required String remindTime,
    String note = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1 || title.trim().isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];

    final updated = book.reminderEntries.map((e) {
      if (e.id != entryId) return e;
      return e.copyWith(
        title: title.trim(),
        cycle: cycle,
        remindTime: remindTime.trim(),
        note: note.trim(),
      );
    }).toList();

    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      reminderEntries: updated,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteReminderEntry({
    required String bookId,
    required String entryId,
  }) async {
    await deleteRemindersBatch(bookId: bookId, entryIds: {entryId});
  }

  Future<void> deleteRemindersBatch({
    required String bookId,
    required Set<String> entryIds,
  }) async {
    if (entryIds.isEmpty) return;
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      reminderEntries:
          book.reminderEntries.where((e) => !entryIds.contains(e.id)).toList(),
    );
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 英语本操作 =================
  Future<void> addVocabEntry({
    required String bookId,
    required String word,
    String phonetic = '',
    String meaning = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1 || word.trim().isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final entry = VocabEntry(
      id: nextId(),
      word: word.trim(),
      phonetic: phonetic.trim(),
      meaning: meaning.trim(),
      createdAt: now,
    );
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      vocabEntries: [entry, ...book.vocabEntries],
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<int> importVocabBatch({
    required String bookId,
    required List<VocabEntry> entries,
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1 || entries.isEmpty) return 0;
    final valid = entries.where((e) => e.word.trim().isNotEmpty).toList();
    if (valid.isEmpty) return 0;

    final now = DateTime.now().millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      vocabEntries: [...valid, ...book.vocabEntries],
    );
    notifyListeners();
    await _persistNotebooks();
    return valid.length;
  }

  Future<void> updateVocabEntry({
    required String bookId,
    required String entryId,
    required String word,
    String phonetic = '',
    String meaning = '',
  }) async {
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1 || word.trim().isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final book = _notebooks[bookIndex];
    final updated = book.vocabEntries.map((v) {
      if (v.id != entryId) return v;
      return v.copyWith(
        word: word.trim(),
        phonetic: phonetic.trim(),
        meaning: meaning.trim(),
      );
    }).toList();
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: now,
      vocabEntries: updated,
    );
    notifyListeners();
    await _persistNotebooks();
  }

  Future<void> deleteVocabEntry({
    required String bookId,
    required String entryId,
  }) async {
    await deleteVocabBatch(bookId: bookId, entryIds: {entryId});
  }

  Future<void> deleteVocabBatch({
    required String bookId,
    required Set<String> entryIds,
  }) async {
    if (entryIds.isEmpty) return;
    final bookIndex = _notebooks.indexWhere((b) => b.id == bookId);
    if (bookIndex == -1) return;
    final book = _notebooks[bookIndex];
    _notebooks[bookIndex] = book.copyWith(
      updatedAt: DateTime.now().millisecondsSinceEpoch,
      vocabEntries:
          book.vocabEntries.where((v) => !entryIds.contains(v.id)).toList(),
    );
    notifyListeners();
    await _persistNotebooks();
  }

  // ================= 课程表与导入操作 =================
  Future<int> importCourses(
    List<CourseItem> items, {
    bool replaceExisting = false,
    bool createNotebooksForCourses = false,
  }) async {
    if (items.isEmpty) return 0;
    if (replaceExisting) {
      _courses.clear();
    }

    final prepared = <CourseItem>[];
    for (final course in items) {
      String? linkedBookId = course.linkedNotebookId;
      if (createNotebooksForCourses) {
        final existing = findNotebookByTitle(course.name);
        if (existing != null) {
          linkedBookId = existing.id;
        } else {
          final created = await createNotebook(
            type: NotebookType.note,
            title: course.name,
            tag: '课程',
            desc: course.location.isNotEmpty ? course.location : course.weekdayLabel,
            coverTheme: BookCoverTheme.values[
                (course.colorIndex + 2) % BookCoverTheme.values.length],
          );
          linkedBookId = created.id;
        }
      }
      prepared.add(course.copyWith(linkedNotebookId: linkedBookId));
    }

    _courses.addAll(prepared);
    notifyListeners();
    await _persistCourses();
    return prepared.length;
  }

  Future<void> addCourse(CourseItem course) async {
    _courses.add(course);
    notifyListeners();
    await _persistCourses();
  }

  Future<void> updateCourse(CourseItem updated) async {
    final idx = _courses.indexWhere((c) => c.id == updated.id);
    if (idx == -1) return;
    _courses[idx] = updated;
    notifyListeners();
    await _persistCourses();
  }

  Future<void> clearCourses() async {
    _courses.clear();
    notifyListeners();
    await _persistCourses();
  }

  static DateTime _mondayDateOf(DateTime dt) {
    final normalized = DateTime(dt.year, dt.month, dt.day);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  /// 检查当前日期：若绑定了开学日期按开学日计算；否则每跨过一个周一自动 +1 周
  Future<void> syncAutoWeek([DateTime? now]) async {
    final cur = now ?? DateTime.now();
    final thisMon = _mondayDateOf(cur);
    var changed = false;

    if (_semesterStartDate != null) {
      final calc = computeWeekFromStart(_semesterStartDate!, cur);
      if (_currentWeek != calc) {
        _currentWeek = calc;
        changed = true;
      }
    } else if (_lastWeekMonday != null && thisMon.isAfter(_lastWeekMonday!)) {
      final diffWeeks =
          (thisMon.difference(_lastWeekMonday!).inHours / 24).round() ~/ 7;
      if (diffWeeks > 0) {
        _currentWeek = (_currentWeek + diffWeeks).clamp(1, 20);
        changed = true;
      }
    }

    final monChanged = _lastWeekMonday == null ||
        _lastWeekMonday!.year != thisMon.year ||
        _lastWeekMonday!.month != thisMon.month ||
        _lastWeekMonday!.day != thisMon.day;
    _lastWeekMonday = thisMon;

    if (changed || monChanged) {
      if (changed) notifyListeners();
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_lastWeekMondayKey, thisMon.toIso8601String());
        if (changed) await prefs.setInt(_weekKey, _currentWeek);
      } catch (_) {}
    }
  }

  Future<void> setCurrentWeek(int week) async {
    _currentWeek = week.clamp(1, 20);
    final thisMon = _mondayDateOf(DateTime.now());
    _lastWeekMonday = thisMon;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_weekKey, _currentWeek);
      await prefs.setString(_lastWeekMondayKey, thisMon.toIso8601String());
    } catch (_) {}
  }

  Future<void> setShowNonCurrentWeek(bool show) async {
    _showNonCurrentWeek = show;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_showNonWeekKey, show);
    } catch (_) {}
  }

  Future<void> setShowWeekend(bool show) async {
    _showWeekend = show;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_showWeekendKey, show);
    } catch (_) {}
  }

  /// 根据「开学第 1 周日期」自动计算当前是第几周
  int computeWeekFromStart(DateTime start, [DateTime? now]) {
    final curMon = _mondayDateOf(now ?? DateTime.now());
    final startMon = _mondayDateOf(start);
    final diffDays = (curMon.difference(startMon).inHours / 24).round();
    if (diffDays < 0) return 1;
    return ((diffDays ~/ 7) + 1).clamp(1, 20);
  }

  Future<void> setSemesterStartDate(DateTime? date) async {
    _semesterStartDate = date;
    final thisMon = _mondayDateOf(DateTime.now());
    _lastWeekMonday = thisMon;
    if (date != null) {
      _currentWeek = computeWeekFromStart(date);
    }
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_lastWeekMondayKey, thisMon.toIso8601String());
      if (date == null) {
        await prefs.remove(_semesterStartKey);
      } else {
        await prefs.setString(_semesterStartKey, date.toIso8601String());
        await prefs.setInt(_weekKey, _currentWeek);
      }
    } catch (_) {}
  }

  Future<void> setDefaultReminderMinutes(int minutes) async {
    _defaultReminderMinutes = minutes;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_reminderMinutesKey, minutes);
    } catch (_) {}
  }

  Future<void> updateSectionStartTime(int sectionIndex, String timeStr) async {
    if (sectionIndex < 0 || sectionIndex >= _sectionStartTimes.length) return;
    _sectionStartTimes[sectionIndex] = timeStr;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_sectionTimesKey, _sectionStartTimes);
    } catch (_) {}
  }

  /// 设置单门课在某一周的临时停课或临时换教室
  Future<void> setCourseWeekOverride({
    required String courseId,
    required int week,
    required WeekOverride? override,
  }) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return;
    final course = _courses[idx];
    final nextOverrides = Map<int, WeekOverride>.from(course.weekOverrides);
    if (override == null ||
        (!override.cancelled && override.overrideLocation.trim().isEmpty)) {
      nextOverrides.remove(week);
    } else {
      nextOverrides[week] = override;
    }
    _courses[idx] = course.copyWith(weekOverrides: nextOverrides);
    notifyListeners();
    await _persistCourses();
  }

  /// 切换单门课的静音/独立提醒设置
  Future<void> setCourseReminder({
    required String courseId,
    required bool muted,
    int? customMinutes,
  }) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx == -1) return;
    _courses[idx] = _courses[idx].copyWith(
      reminderMuted: muted,
      customReminderMinutes: customMinutes,
      clearCustomReminder: customMinutes == null,
    );
    notifyListeners();
    await _persistCourses();
  }

  Future<void> deleteCourse(String courseId) async {
    _courses.removeWhere((c) => c.id == courseId);
    notifyListeners();
    await _persistCourses();
  }

  Future<Notebook> openOrCreateCourseNotebook(CourseItem course) async {
    if (course.linkedNotebookId != null) {
      final linked = findNotebookById(course.linkedNotebookId!);
      if (linked != null) return linked;
    }
    final byTitle = findNotebookByTitle(course.name);
    if (byTitle != null) {
      await _linkCourseToBook(course.id, byTitle.id);
      return byTitle;
    }

    final created = await createNotebook(
      type: NotebookType.note,
      title: course.name,
      tag: '课程',
      desc: [course.weekdayLabel, course.sectionLabel, course.location]
          .where((s) => s.isNotEmpty)
          .join(' · '),
      coverTheme: BookCoverTheme.blue,
    );
    await _linkCourseToBook(course.id, created.id);
    return created;
  }

  Future<void> _linkCourseToBook(String courseId, String bookId) async {
    final idx = _courses.indexWhere((c) => c.id == courseId);
    if (idx != -1) {
      _courses[idx] = _courses[idx].copyWith(linkedNotebookId: bookId);
      notifyListeners();
      await _persistCourses();
    }
  }

  // ================= 待办清单操作 =================
  Future<void> addTodo(
    String title, {
    String dueLabel = '',
    String reminderLabel = '',
  }) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return;
    _todos.insert(
      0,
      TodoItem(
        id: nextId(),
        title: trimmed,
        dueLabel: dueLabel.trim(),
        reminderLabel: reminderLabel.trim(),
        done: false,
        createdAt: DateTime.now().millisecondsSinceEpoch,
      ),
    );
    notifyListeners();
    await _persistTodos();
  }

  Future<void> toggleTodo(String id) async {
    final idx = _todos.indexWhere((t) => t.id == id);
    if (idx == -1) return;
    _todos[idx] = _todos[idx].copyWith(done: !_todos[idx].done);
    notifyListeners();
    await _persistTodos();
  }

  Future<void> deleteTodo(String id) async {
    await deleteTodosBatch({id});
  }

  Future<void> deleteTodosBatch(Set<String> ids) async {
    if (ids.isEmpty) return;
    _todos.removeWhere((t) => ids.contains(t.id));
    notifyListeners();
    await _persistTodos();
  }

  Future<void> clearCompletedTodos() async {
    _todos.removeWhere((t) => t.done);
    notifyListeners();
    await _persistTodos();
  }

  /// 清空全部本地数据（恢复为全新空白状态）
  Future<void> clearAllLocalData() async {
    _notebooks.clear();
    _courses.clear();
    _todos.clear();
    notifyListeners();
    await _persistAll();
  }

  /// 载入示例体验数据（供体验功能使用）
  Future<void> loadSampleDemoData() async {
    _notebooks
      ..clear()
      ..addAll(_defaultNotebooks());
    _courses
      ..clear()
      ..addAll(_defaultCourses());
    _todos
      ..clear()
      ..addAll(_defaultTodos());
    notifyListeners();
    await _persistAll();
  }

  /// 导出全部本地数据为 JSON 字符串备份
  String exportAllAsJson() {
    return const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'notebooks': _notebooks.map((b) => b.toJson()).toList(),
      'courses': _courses.map((c) => c.toJson()).toList(),
      'todos': _todos.map((t) => t.toJson()).toList(),
    });
  }

  /// 从 JSON 备份恢复数据
  Future<bool> importAllFromJson(String rawJson) async {
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map<String, dynamic>) return false;
      final books = (decoded['notebooks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(Notebook.fromJson)
          .toList();
      final courses = (decoded['courses'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CourseItem.fromJson)
          .toList();
      final todos = (decoded['todos'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(TodoItem.fromJson)
          .toList();

      _notebooks
        ..clear()
        ..addAll(books);
      _courses
        ..clear()
        ..addAll(courses);
      _todos
        ..clear()
        ..addAll(todos);
      notifyListeners();
      await _persistAll();
      return true;
    } catch (_) {
      return false;
    }
  }

  String nextId() {
    _uidCounter += 1;
    final now = DateTime.now().microsecondsSinceEpoch;
    return '${now.toRadixString(36)}_$_uidCounter';
  }

  Future<void> _persistAll() async {
    await _persistNotebooks();
    await _persistCourses();
    await _persistTodos();
  }

  Future<void> _persistNotebooks() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _notebooksKey,
        jsonEncode(_notebooks.map((b) => b.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _persistCourses() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _coursesKey,
        jsonEncode(_courses.map((c) => c.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _persistTodos() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _todosKey,
        jsonEncode(_todos.map((t) => t.toJson()).toList()),
      );
    } catch (_) {}
  }

  List<Notebook> _defaultNotebooks() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      Notebook(
        id: 'book_math',
        type: NotebookType.note,
        title: '高等数学',
        tag: '课程',
        desc: '微积分与习题笔记',
        coverTheme: BookCoverTheme.blue,
        pinned: true,
        createdAt: now - 86400000 * 4,
        updatedAt: now - 3600000 * 1,
        notes: [
          NoteItem(
            id: 'note_math_1',
            title: '第三章 中值定理要点',
            content: '1. 罗尔定理三个条件：闭区间连续、开区间可导、端点相等\n2. 拉格朗日中值定理注意构造辅助函数\n\n- [ ] 课后第12题重做一遍',
            createdAt: now - 86400000 * 2,
            updatedAt: now - 3600000 * 1,
          ),
        ],
      ),
      Notebook(
        id: 'book_vault',
        type: NotebookType.vault,
        title: 'API与卡密本',
        tag: '密钥',
        desc: '兑换码与测试Key管理',
        coverTheme: BookCoverTheme.slate,
        pinned: false,
        createdAt: now - 86400000 * 3,
        updatedAt: now - 1800000,
        secretEntries: [
          SecretEntry(
            id: 'sec_1',
            secret: 'sk-proj-9A8B7C6D5E4F3G2H',
            label: '测试环境 Key',
            used: false,
            createdAt: now - 3600000 * 5,
          ),
          SecretEntry(
            id: 'sec_2',
            secret: 'VIP-2026-X8K9-M4P2',
            label: '校园网激活码',
            used: true,
            createdAt: now - 86400000 * 2,
            usedAt: now - 7200000,
          ),
          SecretEntry(
            id: 'sec_3',
            secret: 'ghp_7kLmNpQrStUvWxYz1234',
            label: '仓库 Token',
            used: false,
            createdAt: now - 86400000,
          ),
        ],
      ),
      Notebook(
        id: 'book_ledger',
        type: NotebookType.ledger,
        title: '日常记账',
        tag: '记账',
        desc: '生活开支流水',
        coverTheme: BookCoverTheme.amber,
        pinned: false,
        createdAt: now - 86400000 * 5,
        updatedAt: now - 3600000 * 3,
        ledgerEntries: [
          LedgerEntry(
            id: 'led_1',
            amount: 24.5,
            isExpense: true,
            category: '餐饮',
            remark: '食堂午饭',
            createdAt: now - 3600000 * 3,
          ),
          LedgerEntry(
            id: 'led_2',
            amount: 15.0,
            isExpense: true,
            category: '交通',
            remark: '地铁充值',
            createdAt: now - 86400000,
          ),
          LedgerEntry(
            id: 'led_3',
            amount: 200.0,
            isExpense: false,
            category: '兼职',
            remark: '辅导补助',
            createdAt: now - 86400000 * 2,
          ),
        ],
      ),
      Notebook(
        id: 'book_account',
        type: NotebookType.account,
        title: '常用账号本',
        tag: '账号',
        desc: '网站与软件账号密码',
        coverTheme: BookCoverTheme.violet,
        pinned: false,
        createdAt: now - 86400000 * 2,
        updatedAt: now - 1200000,
        accountGroups: [
          AccountGroup(
            id: 'grp_github',
            platform: 'GitHub',
            siteUrl: 'github.com',
            updatedAt: now - 1200000,
            credentials: [
              AccountCredential(
                id: 'acc_1',
                username: 'zhangsan_dev@outlook.com',
                password: 'Gh#9821!DevPass',
                updatedAt: now - 1200000,
              ),
              AccountCredential(
                id: 'acc_2',
                username: 'work_team_bot@company.cn',
                password: 'Team@2026!Bot',
                updatedAt: now - 3600000,
              ),
            ],
          ),
          AccountGroup(
            id: 'grp_jwxt',
            platform: '学校教务系统',
            siteUrl: 'jwxt.edu.cn',
            updatedAt: now - 86400000,
            credentials: [
              AccountCredential(
                id: 'acc_3',
                username: '2024010832',
                password: 'Stu#884210',
                updatedAt: now - 86400000,
              ),
            ],
          ),
        ],
      ),
      Notebook(
        id: 'book_reminder',
        type: NotebookType.reminder,
        title: '生活与签到提醒',
        tag: '提醒',
        desc: '每日软件签到与日常周期提醒',
        coverTheme: BookCoverTheme.rose,
        pinned: false,
        createdAt: now - 86400000 * 2,
        updatedAt: now - 900000,
        reminderEntries: [
          ReminderEntry(
            id: 'rem_1',
            title: 'B站每日签到',
            cycle: ReminderCycle.daily,
            remindTime: '09:00',
            note: '打开我的页面领硬币',
            streak: 6,
            createdAt: now - 86400000 * 6,
          ),
          ReminderEntry(
            id: 'rem_2',
            title: '支付宝领积分',
            cycle: ReminderCycle.daily,
            remindTime: '12:30',
            note: '会员签到领积分',
            streak: 12,
            lastDoneAt: now - 600000,
            createdAt: now - 86400000 * 12,
          ),
          ReminderEntry(
            id: 'rem_3',
            title: '每周洗晒床单',
            cycle: ReminderCycle.weekly,
            remindTime: '15:00',
            note: '周日下午',
            streak: 3,
            createdAt: now - 86400000 * 20,
          ),
        ],
      ),
      Notebook(
        id: 'book_english',
        type: NotebookType.vocab,
        title: '英语四六级',
        tag: '英语',
        desc: '英文 · 音标 · 中文释义，点击朗读',
        coverTheme: BookCoverTheme.teal,
        pinned: false,
        createdAt: now - 86400000 * 6,
        updatedAt: now - 3600000 * 5,
        vocabEntries: [
          VocabEntry(
            id: 'voc_1',
            word: 'substantial',
            phonetic: '/səbˈstænʃl/',
            meaning: 'adj. 大量的；实质性的',
            createdAt: now - 86400000 * 3,
          ),
          VocabEntry(
            id: 'voc_2',
            word: 'inevitably',
            phonetic: '/ɪnˈevɪtəbli/',
            meaning: 'adv. 不可避免地；必然地',
            createdAt: now - 86400000 * 2,
          ),
          VocabEntry(
            id: 'voc_3',
            word: 'Practice makes perfect.',
            phonetic: '/ˈpræktɪs meɪks ˈpɜːrfɪkt/',
            meaning: '熟能生巧。',
            createdAt: now - 3600000 * 5,
          ),
        ],
      ),
    ];
  }

  List<CourseItem> _defaultCourses() {
    return const [
      CourseItem(
        id: 'course_1',
        name: '高等数学',
        weekday: 1,
        startSection: 1,
        endSection: 2,
        location: '教A-203',
        teacher: '张教授',
        colorIndex: 0,
        linkedNotebookId: 'book_math',
      ),
      CourseItem(
        id: 'course_2',
        name: '大学英语',
        weekday: 2,
        startSection: 3,
        endSection: 4,
        location: '博学楼105',
        teacher: '李老师',
        colorIndex: 1,
      ),
      CourseItem(
        id: 'course_3',
        name: '数据结构',
        weekday: 3,
        startSection: 5,
        endSection: 6,
        startWeek: 1,
        endWeek: 16,
        weekParity: WeekParity.all,
        location: '信息楼302',
        teacher: '王老师',
        colorIndex: 3,
      ),
      CourseItem(
        id: 'course_4',
        name: '大学物理',
        weekday: 4,
        startSection: 1,
        endSection: 2,
        startWeek: 1,
        endWeek: 16,
        weekParity: WeekParity.odd,
        location: '理科楼108',
        teacher: '陈老师',
        colorIndex: 2,
      ),
      CourseItem(
        id: 'course_5',
        name: '形势与政策',
        weekday: 5,
        startSection: 3,
        endSection: 4,
        startWeek: 1,
        endWeek: 8,
        weekParity: WeekParity.even,
        location: '报告厅201',
        teacher: '周老师',
        colorIndex: 4,
      ),
      CourseItem(
        id: 'course_6',
        name: '大学物理实验',
        weekday: 6,
        startSection: 3,
        endSection: 4,
        startWeek: 3,
        endWeek: 14,
        weekParity: WeekParity.all,
        location: '实验楼B302',
        teacher: '林老师',
        colorIndex: 5,
      ),
    ];
  }

  List<TodoItem> _defaultTodos() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return [
      TodoItem(
        id: 'todo_1',
        title: '提交高数第三章作业',
        dueLabel: '周五 18:00',
        done: false,
        createdAt: now - 3600000 * 6,
      ),
      TodoItem(
        id: 'todo_2',
        title: '背完 Unit 4 核心单词',
        dueLabel: '今天',
        done: false,
        createdAt: now - 3600000 * 12,
      ),
    ];
  }
}
