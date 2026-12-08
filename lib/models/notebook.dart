import 'package:flutter/material.dart';

/// 本子类型：笔记本 / 记账本 / 密钥本 / 账号本 / 生活提醒 / 英语本
enum NotebookType {
  note(id: 'note', label: '笔记本', defaultTag: '笔记'),
  ledger(id: 'ledger', label: '记账本', defaultTag: '记账'),
  vault(id: 'vault', label: '密钥本', defaultTag: '密钥'),
  account(id: 'account', label: '账号本', defaultTag: '账号'),
  reminder(id: 'reminder', label: '生活提醒', defaultTag: '提醒'),
  vocab(id: 'vocab', label: '英语本', defaultTag: '英语');

  const NotebookType({
    required this.id,
    required this.label,
    required this.defaultTag,
  });

  final String id;
  final String label;
  final String defaultTag;

  static NotebookType fromId(String? id) {
    return NotebookType.values.firstWhere(
      (item) => item.id == id,
      orElse: () => NotebookType.note,
    );
  }
}

/// 记事本封面配色（柔和纸墨色系，不刺眼）
enum BookCoverTheme {
  white(
    id: 'white',
    label: '纯白',
    bgColor: Color(0xFFFFFFFF),
    textColor: Color(0xFF1F2328),
    accentBarColor: Color(0xFFF5F3EF),
    swatchColor: Color(0xFFFFFFFF),
  ),
  slate(
    id: 'slate',
    label: '深灰',
    bgColor: Color(0xFF2D3138),
    textColor: Color(0xFFF3F4F6),
    accentBarColor: Color(0xFF1F2328),
    swatchColor: Color(0xFF27272A),
  ),
  blue(
    id: 'blue',
    label: '雾蓝',
    bgColor: Color(0xFFEEF4FA),
    textColor: Color(0xFF1E334A),
    accentBarColor: Color(0xFFE1EBF5),
    swatchColor: Color(0xFFE1EBF5),
  ),
  teal(
    id: 'teal',
    label: '淡青',
    bgColor: Color(0xFFEBF5F2),
    textColor: Color(0xFF193830),
    accentBarColor: Color(0xFFDCECE7),
    swatchColor: Color(0xFFDCECE7),
  ),
  amber(
    id: 'amber',
    label: '米杏',
    bgColor: Color(0xFFF9F2E7),
    textColor: Color(0xFF46321C),
    accentBarColor: Color(0xFFF1E6D4),
    swatchColor: Color(0xFFF1E6D4),
  ),
  rose(
    id: 'rose',
    label: '浅绯',
    bgColor: Color(0xFFF9EEEE),
    textColor: Color(0xFF4E2326),
    accentBarColor: Color(0xFFF2E1E1),
    swatchColor: Color(0xFFF2E1E1),
  ),
  violet(
    id: 'violet',
    label: '丁香',
    bgColor: Color(0xFFF1EEF8),
    textColor: Color(0xFF31254D),
    accentBarColor: Color(0xFFE6E1F2),
    swatchColor: Color(0xFFE6E1F2),
  );

  const BookCoverTheme({
    required this.id,
    required this.label,
    required this.bgColor,
    required this.textColor,
    required this.accentBarColor,
    required this.swatchColor,
  });

  final String id;
  final String label;
  final Color bgColor;
  final Color textColor;
  final Color accentBarColor;
  final Color swatchColor;

  static BookCoverTheme fromId(String? id) {
    switch (id) {
      case 'paper':
        return BookCoverTheme.white;
      case 'sage':
        return BookCoverTheme.teal;
      case 'mist':
        return BookCoverTheme.blue;
      case 'apricot':
        return BookCoverTheme.amber;
      case 'lavender':
        return BookCoverTheme.violet;
      case 'clay':
      case 'ink':
        return BookCoverTheme.slate;
    }
    return BookCoverTheme.values.firstWhere(
      (item) => item.id == id,
      orElse: () => BookCoverTheme.white,
    );
  }
}

/// 局部脱敏展示（不完全显示所有字符，复制时复制完整原文）
String maskPartialString(String raw, {bool hideAll = false}) {
  if (hideAll) return '••••••••••••';
  final s = raw.trim();
  if (s.isEmpty) return '—';
  if (s.length <= 3) return '${s.substring(0, 1)}••';
  if (s.length <= 7) {
    return '${s.substring(0, 2)}•••${s.substring(s.length - 1)}';
  }
  return '${s.substring(0, 3)}••••${s.substring(s.length - 3)}';
}

/// 单篇笔记
class NoteItem {
  const NoteItem({
    required this.id,
    required this.title,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
    this.imagePaths = const [],
  });

  final String id;
  final String title;
  final String content;
  final int createdAt;
  final int updatedAt;
  final List<String> imagePaths;

  String get displayTitle {
    final trimmed = title.trim();
    return trimmed.isEmpty ? '无标题' : trimmed;
  }

  String get snippet {
    final normalized = content.replaceAll(RegExp(r'\s+'), ' ').trim();
    return normalized.isEmpty ? '无内容' : normalized;
  }

  int get wordCount => content.replaceAll(RegExp(r'\s+'), '').length;

  NoteItem copyWith({
    String? id,
    String? title,
    String? content,
    int? createdAt,
    int? updatedAt,
    List<String>? imagePaths,
  }) {
    return NoteItem(
      id: id ?? this.id,
      title: title ?? this.title,
      content: content ?? this.content,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      imagePaths: imagePaths ?? this.imagePaths,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'content': content,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      if (imagePaths.isNotEmpty) 'imagePaths': imagePaths,
    };
  }

  factory NoteItem.fromJson(Map<String, dynamic> json) {
    return NoteItem(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      content: json['content'] as String? ?? '',
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      imagePaths: (json['imagePaths'] as List<dynamic>? ?? [])
          .whereType<String>()
          .toList(),
    );
  }
}

/// 记账本单条流水
class LedgerEntry {
  const LedgerEntry({
    required this.id,
    required this.amount,
    required this.isExpense,
    required this.category,
    this.remark = '',
    required this.createdAt,
  });

  final String id;
  final double amount;
  final bool isExpense;
  final String category;
  final String remark;
  final int createdAt;

  LedgerEntry copyWith({
    String? id,
    double? amount,
    bool? isExpense,
    String? category,
    String? remark,
    int? createdAt,
  }) {
    return LedgerEntry(
      id: id ?? this.id,
      amount: amount ?? this.amount,
      isExpense: isExpense ?? this.isExpense,
      category: category ?? this.category,
      remark: remark ?? this.remark,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'amount': amount,
      'isExpense': isExpense,
      'category': category,
      'remark': remark,
      'createdAt': createdAt,
    };
  }

  factory LedgerEntry.fromJson(Map<String, dynamic> json) {
    return LedgerEntry(
      id: json['id'] as String? ?? '',
      amount: (json['amount'] as num?)?.toDouble() ?? 0,
      isExpense: json['isExpense'] as bool? ?? true,
      category: json['category'] as String? ?? '其他',
      remark: json['remark'] as String? ?? '',
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 密钥本单行记录
class SecretEntry {
  const SecretEntry({
    required this.id,
    required this.secret,
    this.label = '',
    this.used = false,
    required this.createdAt,
    this.usedAt,
  });

  final String id;
  final String secret;
  final String label;
  final bool used;
  final int createdAt;
  final int? usedAt;

  String get maskedDisplay => maskPartialString(secret, hideAll: used);

  SecretEntry copyWith({
    String? id,
    String? secret,
    String? label,
    bool? used,
    int? createdAt,
    int? usedAt,
    bool clearUsedAt = false,
  }) {
    return SecretEntry(
      id: id ?? this.id,
      secret: secret ?? this.secret,
      label: label ?? this.label,
      used: used ?? this.used,
      createdAt: createdAt ?? this.createdAt,
      usedAt: clearUsedAt ? null : (usedAt ?? this.usedAt),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'secret': secret,
      'label': label,
      'used': used,
      'createdAt': createdAt,
      'usedAt': usedAt,
    };
  }

  factory SecretEntry.fromJson(Map<String, dynamic> json) {
    return SecretEntry(
      id: json['id'] as String? ?? '',
      secret: json['secret'] as String? ?? '',
      label: json['label'] as String? ?? '',
      used: json['used'] as bool? ?? false,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      usedAt: (json['usedAt'] as num?)?.toInt(),
    );
  }
}

/// 账号本：单条账号密码行（并列显示，脱敏不显示全部字符，各自可复制）
class AccountCredential {
  const AccountCredential({
    required this.id,
    required this.username,
    required this.password,
    required this.updatedAt,
  });

  final String id;
  final String username;
  final String password;
  final int updatedAt;

  String get maskedUsername => maskPartialString(username);
  String get maskedPassword => maskPartialString(password);

  AccountCredential copyWith({
    String? id,
    String? username,
    String? password,
    int? updatedAt,
  }) {
    return AccountCredential(
      id: id ?? this.id,
      username: username ?? this.username,
      password: password ?? this.password,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'username': username,
      'password': password,
      'updatedAt': updatedAt,
    };
  }

  factory AccountCredential.fromJson(Map<String, dynamic> json) {
    return AccountCredential(
      id: json['id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 账号本：一类软件/网址分组（第一行：软件或网址；第二行起：多个账号密码行）
class AccountGroup {
  const AccountGroup({
    required this.id,
    required this.platform,
    this.siteUrl = '',
    this.credentials = const [],
    required this.updatedAt,
  });

  final String id;
  final String platform; // 如：GitHub、微信、教务系统
  final String siteUrl; // 可选网址，如：github.com
  final List<AccountCredential> credentials;
  final int updatedAt;

  String get headerText =>
      siteUrl.trim().isEmpty ? platform : '$platform · ${siteUrl.trim()}';

  AccountGroup copyWith({
    String? id,
    String? platform,
    String? siteUrl,
    List<AccountCredential>? credentials,
    int? updatedAt,
  }) {
    return AccountGroup(
      id: id ?? this.id,
      platform: platform ?? this.platform,
      siteUrl: siteUrl ?? this.siteUrl,
      credentials: credentials ?? this.credentials,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'platform': platform,
      'siteUrl': siteUrl,
      'credentials': credentials.map((c) => c.toJson()).toList(),
      'updatedAt': updatedAt,
    };
  }

  factory AccountGroup.fromJson(Map<String, dynamic> json) {
    final rawCreds = json['credentials'] as List<dynamic>? ?? const [];
    return AccountGroup(
      id: json['id'] as String? ?? '',
      platform: json['platform'] as String? ?? '未命名平台',
      siteUrl: json['siteUrl'] as String? ?? '',
      credentials: rawCreds
          .whereType<Map<String, dynamic>>()
          .map(AccountCredential.fromJson)
          .toList(),
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 生活提醒周期
enum ReminderCycle {
  daily(id: 'daily', label: '每天'),
  weekly(id: 'weekly', label: '每周'),
  monthly(id: 'monthly', label: '每月'),
  once(id: 'once', label: '单次');

  const ReminderCycle({required this.id, required this.label});
  final String id;
  final String label;

  static ReminderCycle fromId(String? id) {
    return ReminderCycle.values.firstWhere(
      (e) => e.id == id,
      orElse: () => ReminderCycle.daily,
    );
  }
}

/// 生活提醒 / 软件签到条目
class ReminderEntry {
  const ReminderEntry({
    required this.id,
    required this.title,
    this.cycle = ReminderCycle.daily,
    this.remindTime = '09:00',
    this.note = '',
    this.streak = 0,
    this.lastDoneAt,
    required this.createdAt,
  });

  final String id;
  final String title; // 如：B站签到、交房租、领会员券
  final ReminderCycle cycle;
  final String remindTime; // 如：09:00
  final String note; // 可选备注，如打开哪款 App
  final int streak; // 连续打卡次数
  final int? lastDoneAt; // 最近一次签到/完成时间戳
  final int createdAt;

  /// 判断当前周期（今日/本周/本月/单次）是否已完成
  bool isDoneForCurrentPeriod([DateTime? now]) {
    if (lastDoneAt == null) return false;
    final current = now ?? DateTime.now();
    final last = DateTime.fromMillisecondsSinceEpoch(lastDoneAt!);

    return switch (cycle) {
      ReminderCycle.once => true,
      ReminderCycle.daily => last.year == current.year &&
          last.month == current.month &&
          last.day == current.day,
      ReminderCycle.weekly => _weekKey(last) == _weekKey(current),
      ReminderCycle.monthly =>
        last.year == current.year && last.month == current.month,
    };
  }

  static String _weekKey(DateTime dt) {
    final monday = DateTime(dt.year, dt.month, dt.day)
        .subtract(Duration(days: dt.weekday - 1));
    return '${monday.year}-${monday.month}-${monday.day}';
  }

  String get scheduleLabel =>
      remindTime.trim().isEmpty ? cycle.label : '${cycle.label} $remindTime';

  ReminderEntry copyWith({
    String? id,
    String? title,
    ReminderCycle? cycle,
    String? remindTime,
    String? note,
    int? streak,
    int? lastDoneAt,
    bool clearLastDoneAt = false,
    int? createdAt,
  }) {
    return ReminderEntry(
      id: id ?? this.id,
      title: title ?? this.title,
      cycle: cycle ?? this.cycle,
      remindTime: remindTime ?? this.remindTime,
      note: note ?? this.note,
      streak: streak ?? this.streak,
      lastDoneAt: clearLastDoneAt ? null : (lastDoneAt ?? this.lastDoneAt),
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'title': title,
      'cycle': cycle.id,
      'remindTime': remindTime,
      'note': note,
      'streak': streak,
      'lastDoneAt': lastDoneAt,
      'createdAt': createdAt,
    };
  }

  factory ReminderEntry.fromJson(Map<String, dynamic> json) {
    return ReminderEntry(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      cycle: ReminderCycle.fromId(json['cycle'] as String?),
      remindTime: json['remindTime'] as String? ?? '09:00',
      note: json['note'] as String? ?? '',
      streak: (json['streak'] as num?)?.toInt() ?? 0,
      lastDoneAt: (json['lastDoneAt'] as num?)?.toInt(),
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 英语本词汇条目：英文单词/短句 + 音标 + 中文释义（支持点击朗读）
class VocabEntry {
  const VocabEntry({
    required this.id,
    required this.word,
    this.phonetic = '',
    this.meaning = '',
    required this.createdAt,
  });

  final String id;
  final String word;
  final String phonetic;
  final String meaning;
  final int createdAt;

  VocabEntry copyWith({
    String? id,
    String? word,
    String? phonetic,
    String? meaning,
    int? createdAt,
  }) {
    return VocabEntry(
      id: id ?? this.id,
      word: word ?? this.word,
      phonetic: phonetic ?? this.phonetic,
      meaning: meaning ?? this.meaning,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'word': word,
      'phonetic': phonetic,
      'meaning': meaning,
      'createdAt': createdAt,
    };
  }

  factory VocabEntry.fromJson(Map<String, dynamic> json) {
    return VocabEntry(
      id: json['id'] as String? ?? '',
      word: json['word'] as String? ?? '',
      phonetic: json['phonetic'] as String? ?? '',
      meaning: json['meaning'] as String? ?? '',
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
    );
  }
}

/// 记事本（书架上的每本本子，支持笔记本 / 记账本 / 密钥本 / 账号本 / 生活提醒 / 英语本）
class Notebook {
  const Notebook({
    required this.id,
    this.type = NotebookType.note,
    required this.title,
    required this.tag,
    required this.desc,
    required this.coverTheme,
    required this.pinned,
    required this.createdAt,
    required this.updatedAt,
    this.notes = const [],
    this.ledgerEntries = const [],
    this.secretEntries = const [],
    this.accountGroups = const [],
    this.reminderEntries = const [],
    this.vocabEntries = const [],
    this.coverImagePath = '',
    this.customColorValue,
  });

  final String id;
  final NotebookType type;
  final String title;
  final String tag;
  final String desc;
  final BookCoverTheme coverTheme;
  final bool pinned;
  final int createdAt;
  final int updatedAt;
  final List<NoteItem> notes;
  final List<LedgerEntry> ledgerEntries;
  final List<SecretEntry> secretEntries;
  final List<AccountGroup> accountGroups;
  final List<ReminderEntry> reminderEntries;
  final List<VocabEntry> vocabEntries;
  final String coverImagePath;
  final int? customColorValue;

  String get countLabel => switch (type) {
        NotebookType.note => '${notes.length}篇',
        NotebookType.ledger => '${ledgerEntries.length}笔',
        NotebookType.vault => '${secretEntries.length}条',
        NotebookType.account =>
          '${accountGroups.fold<int>(0, (sum, g) => sum + g.credentials.length)}个',
        NotebookType.reminder => '${reminderEntries.length}项',
        NotebookType.vocab => '${vocabEntries.length}词',
      };

  Notebook copyWith({
    String? id,
    NotebookType? type,
    String? title,
    String? tag,
    String? desc,
    BookCoverTheme? coverTheme,
    bool? pinned,
    int? createdAt,
    int? updatedAt,
    List<NoteItem>? notes,
    List<LedgerEntry>? ledgerEntries,
    List<SecretEntry>? secretEntries,
    List<AccountGroup>? accountGroups,
    List<ReminderEntry>? reminderEntries,
    List<VocabEntry>? vocabEntries,
    String? coverImagePath,
    int? customColorValue,
    bool clearCustomColor = false,
  }) {
    return Notebook(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      tag: tag ?? this.tag,
      desc: desc ?? this.desc,
      coverTheme: coverTheme ?? this.coverTheme,
      pinned: pinned ?? this.pinned,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      notes: notes ?? this.notes,
      ledgerEntries: ledgerEntries ?? this.ledgerEntries,
      secretEntries: secretEntries ?? this.secretEntries,
      accountGroups: accountGroups ?? this.accountGroups,
      reminderEntries: reminderEntries ?? this.reminderEntries,
      vocabEntries: vocabEntries ?? this.vocabEntries,
      coverImagePath: coverImagePath ?? this.coverImagePath,
      customColorValue:
          clearCustomColor ? null : (customColorValue ?? this.customColorValue),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'type': type.id,
      'title': title,
      'tag': tag,
      'desc': desc,
      'theme': coverTheme.id,
      'pinned': pinned,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'notes': notes.map((n) => n.toJson()).toList(),
      'ledgerEntries': ledgerEntries.map((e) => e.toJson()).toList(),
      'secretEntries': secretEntries.map((s) => s.toJson()).toList(),
      'accountGroups': accountGroups.map((g) => g.toJson()).toList(),
      'reminderEntries': reminderEntries.map((r) => r.toJson()).toList(),
      'vocabEntries': vocabEntries.map((v) => v.toJson()).toList(),
      if (coverImagePath.isNotEmpty) 'coverImagePath': coverImagePath,
      if (customColorValue != null) 'customColorValue': customColorValue,
    };
  }

  factory Notebook.fromJson(Map<String, dynamic> json) {
    final rawNotes = json['notes'] as List<dynamic>? ?? const [];
    final rawLedger = json['ledgerEntries'] as List<dynamic>? ?? const [];
    final rawSecrets = json['secretEntries'] as List<dynamic>? ?? const [];
    final rawAccounts = json['accountGroups'] as List<dynamic>? ?? const [];
    final rawReminders = json['reminderEntries'] as List<dynamic>? ?? const [];
    final rawVocab = json['vocabEntries'] as List<dynamic>? ?? const [];
    return Notebook(
      id: json['id'] as String? ?? '',
      type: NotebookType.fromId(json['type'] as String?),
      title: json['title'] as String? ?? '未命名',
      tag: json['tag'] as String? ?? '',
      desc: json['desc'] as String? ?? '',
      coverTheme: BookCoverTheme.fromId(json['theme'] as String?),
      pinned: json['pinned'] as bool? ?? false,
      createdAt: (json['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (json['updatedAt'] as num?)?.toInt() ?? 0,
      notes: rawNotes
          .whereType<Map<String, dynamic>>()
          .map(NoteItem.fromJson)
          .toList(),
      ledgerEntries: rawLedger
          .whereType<Map<String, dynamic>>()
          .map(LedgerEntry.fromJson)
          .toList(),
      secretEntries: rawSecrets
          .whereType<Map<String, dynamic>>()
          .map(SecretEntry.fromJson)
          .toList(),
      accountGroups: rawAccounts
          .whereType<Map<String, dynamic>>()
          .map(AccountGroup.fromJson)
          .toList(),
      reminderEntries: rawReminders
          .whereType<Map<String, dynamic>>()
          .map(ReminderEntry.fromJson)
          .toList(),
      vocabEntries: rawVocab
          .whereType<Map<String, dynamic>>()
          .map(VocabEntry.fromJson)
          .toList(),
      coverImagePath: json['coverImagePath'] as String? ?? '',
      customColorValue: (json['customColorValue'] as num?)?.toInt(),
    );
  }
}

/// 简洁相对时间格式化
String formatRelativeTime(int timestampMs) {
  final now = DateTime.now();
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  final diff = now.difference(dt);

  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inHours < 1) return '${diff.inMinutes}分钟前';

  final isToday =
      dt.year == now.year && dt.month == now.month && dt.day == now.day;
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  if (isToday) return '$hh:$mm';

  if (dt.year == now.year) return '${dt.month}/${dt.day}';
  return '${dt.year}/${dt.month}/${dt.day}';
}

/// 精确时间格式化（用于密钥本查看放入时间与 √ 选时间）
String formatFullDateTime(int timestampMs) {
  final dt = DateTime.fromMillisecondsSinceEpoch(timestampMs);
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final ss = dt.second.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm:$ss';
}
