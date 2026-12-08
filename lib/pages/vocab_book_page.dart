import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:image_picker/image_picker.dart';

import '../models/notebook.dart';
import '../services/note_ocr_service.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../services/vocab_lookup_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/notebook_form_sheet.dart';
import '../widgets/share_export_sheet.dart';

/// 解析批量英文词汇行：
/// 支持 `word | /phonetic/ | 中文释义`、`word /phonetic/ 中文释义`、或 `word 中文释义`
List<VocabEntry> parseVocabBatchLines(
  String raw,
  String Function() nextId, {
  int? nowMs,
}) {
  final ts = nowMs ?? DateTime.now().millisecondsSinceEpoch;
  final result = <VocabEntry>[];
  final phoneticRe = RegExp(r'(\/[^\/]+\/|\[[^\]]+\])');
  final zhRe = RegExp(r'[\u4e00-\u9fff]');

  for (final rawLine in raw.split(RegExp(r'\r?\n'))) {
    final line = rawLine.trim();
    if (line.isEmpty) continue;

    String word = '';
    String phonetic = '';
    String meaning = '';

    if (line.contains('|') || line.contains('｜')) {
      final parts = line
          .split(RegExp(r'[|｜]'))
          .map((s) => s.trim())
          .where((s) => s.isNotEmpty)
          .toList();
      if (parts.isEmpty) continue;
      word = parts[0];
      if (parts.length >= 3) {
        phonetic = parts[1];
        meaning = parts.sublist(2).join(' ');
      } else if (parts.length == 2) {
        if (phoneticRe.hasMatch(parts[1]) &&
            (parts[1].startsWith('/') || parts[1].startsWith('['))) {
          phonetic = parts[1];
        } else {
          meaning = parts[1];
        }
      }
    } else {
      final phMatch = phoneticRe.firstMatch(line);
      if (phMatch != null) {
        word = line.substring(0, phMatch.start).trim();
        phonetic = phMatch.group(0)!.trim();
        meaning = line.substring(phMatch.end).trim();
      } else {
        final zhMatch = zhRe.firstMatch(line);
        if (zhMatch != null && zhMatch.start > 0) {
          word = line.substring(0, zhMatch.start).trim();
          meaning = line.substring(zhMatch.start).trim();
        } else {
          word = line;
        }
      }
    }

    if (word.isEmpty) continue;
    result.add(
      VocabEntry(
        id: nextId(),
        word: word,
        phonetic: phonetic,
        meaning: meaning,
        createdAt: ts,
      ),
    );
  }
  return result;
}

/// 英语本详情页：逐行展示英文、音标、中文释义，支持点击整行或喇叭按钮朗读发音
class VocabBookPage extends StatefulWidget {
  const VocabBookPage({
    super.key,
    required this.store,
    required this.bookId,
  });

  final NotebookStore store;
  final String bookId;

  @override
  State<VocabBookPage> createState() => _VocabBookPageState();
}

class _VocabBookPageState extends State<VocabBookPage> {
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _searchCtrl = TextEditingController();

  String _accent = 'en-US';
  bool _hideMeaning = false;
  bool _ocrBusy = false;
  bool _selecting = false;
  final Set<String> _selectedIds = {};
  String? _speakingId;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _initTts();
  }

  void _initTts() {
    _tts.setCompletionHandler(() {
      if (mounted) setState(() => _speakingId = null);
    });
    _tts.setCancelHandler(() {
      if (mounted) setState(() => _speakingId = null);
    });
    _tts.setErrorHandler((_) {
      if (mounted) setState(() => _speakingId = null);
    });
  }

  @override
  void dispose() {
    _tts.stop();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _speakEntry(VocabEntry entry) async {
    final text = entry.word.trim();
    if (text.isEmpty) return;

    setState(() => _speakingId = entry.id);
    try {
      await _tts.stop();
      await _tts.setLanguage(_accent);
      await _tts.setSpeechRate(0.46);
      await _tts.setPitch(1.0);
      await _tts.speak(text);
    } catch (_) {
      if (!mounted) return;
      setState(() => _speakingId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('朗读暂不可用：$text')),
      );
    }
  }

  Future<void> _scanVocabFromImage() async {
    if (_ocrBusy) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            const ListTile(
              title: Text(
                '拍照 / 识图导入英语词条',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('支持识别课本单词表，每行自动拆分英文、音标与中文'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照识词'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选图'),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _ocrBusy = true);
    try {
      final outcome = await NoteOcrService.pickAndRecognize(source: source);
      if (!mounted || outcome.cancelled) return;
      if (outcome.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(outcome.errorMessage!)),
        );
        return;
      }
      final rawText = outcome.result?.text ?? '';
      final parsed = parseVocabBatchLines(rawText, widget.store.nextId);
      if (parsed.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未识别到有效英文词条，请换张更清晰的照片')),
        );
        return;
      }
      final count = await widget.store.importVocabBatch(
        bookId: widget.bookId,
        entries: parsed,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('已从图片导入 $count 条英语词汇')),
        );
      }
    } finally {
      if (mounted) setState(() => _ocrBusy = false);
    }
  }

  Future<void> _openVocabForm({VocabEntry? initial}) async {
    final wordCtrl = TextEditingController(text: initial?.word ?? '');
    final phoneticCtrl = TextEditingController(text: initial?.phonetic ?? '');
    final meaningCtrl = TextEditingController(text: initial?.meaning ?? '');
    final batchCtrl = TextEditingController();
    bool batchMode = false;
    bool lookingUp = false;
    bool saving = false;
    String lastAutoWord = '';
    String lastAutoPhonetic = '';
    String lastAutoMeaning = '';
    Timer? debounce;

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
            final muted =
                Theme.of(sheetCtx).colorScheme.onSurface.withAlpha(145);

            Future<void> runLookup(String raw, {bool force = false}) async {
              final q = raw.trim();
              if (q.isEmpty || (!force && q == lastAutoWord)) return;
              lastAutoWord = q;
              setSheetState(() => lookingUp = true);
              final res = await VocabLookupService.lookup(q, accent: _accent);
              if (!sheetCtx.mounted) return;
              // 防止异步返回时用户已经改成了其它词
              if (wordCtrl.text.trim() != q) {
                setSheetState(() => lookingUp = false);
                return;
              }
              if (res.phonetic.isNotEmpty &&
                  (force ||
                      phoneticCtrl.text.trim().isEmpty ||
                      phoneticCtrl.text.trim() == lastAutoPhonetic)) {
                phoneticCtrl.text = res.phonetic;
                lastAutoPhonetic = res.phonetic;
              }
              if (res.meaning.isNotEmpty &&
                  (force ||
                      meaningCtrl.text.trim().isEmpty ||
                      meaningCtrl.text.trim() == lastAutoMeaning)) {
                meaningCtrl.text = res.meaning;
                lastAutoMeaning = res.meaning;
              }
              setSheetState(() => lookingUp = false);
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, 20 + bottomInset),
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
                          color: Theme.of(sheetCtx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          initial == null ? '添加英语词条' : '编辑词条',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        if (initial == null)
                          SegmentedButton<bool>(
                            segments: const [
                              ButtonSegment(value: false, label: Text('单条')),
                              ButtonSegment(value: true, label: Text('批量')),
                            ],
                            selected: {batchMode},
                            onSelectionChanged: (v) {
                              setSheetState(() => batchMode = v.first);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!batchMode) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            '英文单词 / 短句',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: muted,
                            ),
                          ),
                          if (lookingUp)
                            Text(
                              '正在自动补全音标与中文…',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: Theme.of(sheetCtx).colorScheme.secondary,
                              ),
                            )
                          else
                            InkWell(
                              borderRadius: BorderRadius.circular(6),
                              onTap: () => runLookup(wordCtrl.text, force: true),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 2,
                                ),
                                child: Text(
                                  '自动生成音标和中文',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color:
                                        Theme.of(sheetCtx).colorScheme.secondary,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: wordCtrl,
                        autofocus: initial == null,
                        textInputAction: TextInputAction.next,
                        onChanged: (val) {
                          debounce?.cancel();
                          if (val.trim().isEmpty) return;
                          debounce = Timer(
                            const Duration(milliseconds: 450),
                            () => runLookup(val),
                          );
                        },
                        onEditingComplete: () {
                          debounce?.cancel();
                          runLookup(wordCtrl.text);
                          FocusScope.of(sheetCtx).nextFocus();
                        },
                        decoration: const InputDecoration(
                          hintText: '填英文即可自动生成，如 many / substantial',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: phoneticCtrl,
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          hintText: '音标（留空则自动生成，如 /ˈmeni/）',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: meaningCtrl,
                        decoration: const InputDecoration(
                          hintText: '中文释义（留空则自动生成）',
                        ),
                      ),
                    ] else ...[
                      Text(
                        '每行一条（只写英文也会自动补全音标和中文）',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: muted,
                        ),
                      ),
                      const SizedBox(height: 6),
                      TextField(
                        controller: batchCtrl,
                        minLines: 5,
                        maxLines: 9,
                        decoration: const InputDecoration(
                          hintText:
                              'many\nsubstantial\ninevitably | /ɪnˈevɪtəbli/ | adv. 不可避免地',
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: saving
                          ? null
                          : () async {
                              if (!batchMode) {
                                final word = wordCtrl.text.trim();
                                if (word.isEmpty) return;
                                setSheetState(() => saving = true);
                                try {
                                  if (phoneticCtrl.text.trim().isEmpty ||
                                      meaningCtrl.text.trim().isEmpty) {
                                    await runLookup(word);
                                  }
                                  if (initial == null) {
                                    await widget.store.addVocabEntry(
                                      bookId: widget.bookId,
                                      word: word,
                                      phonetic: phoneticCtrl.text.trim(),
                                      meaning: meaningCtrl.text.trim(),
                                    );
                                  } else {
                                    await widget.store.updateVocabEntry(
                                      bookId: widget.bookId,
                                      entryId: initial.id,
                                      word: word,
                                      phonetic: phoneticCtrl.text.trim(),
                                      meaning: meaningCtrl.text.trim(),
                                    );
                                  }
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                } finally {
                                  if (sheetCtx.mounted) {
                                    setSheetState(() => saving = false);
                                  }
                                }
                              } else {
                                final parsed = parseVocabBatchLines(
                                  batchCtrl.text,
                                  widget.store.nextId,
                                );
                                if (parsed.isEmpty) return;
                                setSheetState(() => saving = true);
                                try {
                                  final enriched = await Future.wait(
                                    parsed.map((item) async {
                                      if (item.phonetic.isNotEmpty &&
                                          item.meaning.isNotEmpty) {
                                        return item;
                                      }
                                      final looked =
                                          await VocabLookupService.lookup(
                                        item.word,
                                        accent: _accent,
                                      );
                                      return item.copyWith(
                                        phonetic: item.phonetic.isNotEmpty
                                            ? item.phonetic
                                            : looked.phonetic,
                                        meaning: item.meaning.isNotEmpty
                                            ? item.meaning
                                            : looked.meaning,
                                      );
                                    }),
                                  );
                                  await widget.store.importVocabBatch(
                                    bookId: widget.bookId,
                                    entries: enriched,
                                  );
                                  if (sheetCtx.mounted) {
                                    Navigator.of(sheetCtx).pop();
                                  }
                                } finally {
                                  if (sheetCtx.mounted) {
                                    setSheetState(() => saving = false);
                                  }
                                }
                              }
                            },
                      child: Text(
                        saving
                            ? '正在补全并保存…'
                            : (batchMode ? '批量导入并自动补全' : '保存'),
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

    debounce?.cancel();
    wordCtrl.dispose();
    phoneticCtrl.dispose();
    meaningCtrl.dispose();
    batchCtrl.dispose();
  }

  void _openEntryActions(VocabEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.volume_up_outlined),
                title: const Text('朗读发音'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _speakEntry(entry);
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('编辑单词 / 音标 / 释义'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openVocabForm(initial: entry);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  '删除此词条',
                  style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await widget.store.deleteVocabEntry(
                    bookId: widget.bookId,
                    entryId: entry.id,
                  );
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  Future<void> _editBookMeta(Notebook book) async {
    final result = await showNotebookFormSheet(context, initial: book);
    if (result == null) return;
    await applyNotebookFormResult(widget.store, result, existing: book);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final book = widget.store.findNotebookById(widget.bookId);
        if (book == null) {
          return Scaffold(
            appBar: AppBar(),
            body: const Center(child: Text('该英语本已被删除')),
          );
        }

        final q = _searchQuery.trim().toLowerCase();
        final allEntries = book.vocabEntries;
        final entries = q.isEmpty
            ? allEntries
            : allEntries.where((e) {
                return e.word.toLowerCase().contains(q) ||
                    e.phonetic.toLowerCase().contains(q) ||
                    e.meaning.toLowerCase().contains(q);
              }).toList();

        final border = Theme.of(context).dividerColor;
        final surface = Theme.of(context).colorScheme.surface;
        final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);
        final primary = Theme.of(context).colorScheme.primary;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 4,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  book.title,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${allEntries.length} 词 · 点击任意行朗读',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
            actions: [
              if (!_selecting)
                IconButton(
                  tooltip: '添加单词',
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: () => _openVocabForm(),
                ),
              IconButton(
                tooltip: '拍照识词',
                onPressed: _ocrBusy ? null : _scanVocabFromImage,
                icon: _ocrBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.document_scanner_outlined),
              ),
              IconButton(
                tooltip: '分享导出 (Word/Excel/PPT)',
                icon: const Icon(Icons.ios_share_outlined, size: 20),
                onPressed: () => showShareExportSheet(
                  context,
                  OfficeExportService.fromNotebook(book),
                ),
              ),
              IconButton(
                tooltip: _selecting ? '退出多选' : '批量勾选管理',
                icon: Icon(
                  Icons.checklist_rounded,
                  color: _selecting ? Theme.of(context).colorScheme.primary : null,
                ),
                onPressed: () => setState(() {
                  _selecting = !_selecting;
                  _selectedIds.clear();
                }),
              ),
              IconButton(
                tooltip: '编辑词本',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _editBookMeta(book),
              ),
            ],
          ),
          bottomNavigationBar: _selecting
              ? BatchSelectionBar(
                  selectedCount: _selectedIds.length,
                  totalCount: entries.length,
                  onToggleAll: () {
                    setState(() {
                      if (_selectedIds.length >= entries.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(entries.map((e) => e.id));
                      }
                    });
                  },
                  onCopy: () async {
                    final spec = OfficeExportService.fromNotebook(
                      book,
                      selectedIds: Set<String>.from(_selectedIds),
                    );
                    await Clipboard.setData(ClipboardData(text: spec.plainText));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已复制 ${_selectedIds.length} 条单词')),
                      );
                    }
                  },
                  onShare: () => showShareExportSheet(
                    context,
                    OfficeExportService.fromNotebook(
                      book,
                      selectedIds: Set<String>.from(_selectedIds),
                    ),
                  ),
                  onDelete: () async {
                    final ok = await confirmBatchDeleteDialog(
                      context,
                      count: _selectedIds.length,
                      unit: '条词汇',
                    );
                    if (!ok) return;
                    await widget.store.deleteVocabBatch(
                      bookId: book.id,
                      entryIds: Set<String>.from(_selectedIds),
                    );
                    if (mounted) {
                      setState(() {
                        _selectedIds.clear();
                        _selecting = false;
                      });
                    }
                  },
                  onDone: () => setState(() {
                    _selecting = false;
                    _selectedIds.clear();
                  }),
                )
              : null,
          body: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _TogglePill(
                          label: _accent == 'en-US' ? '美音 US' : '英音 UK',
                          icon: Icons.record_voice_over_outlined,
                          selected: true,
                          onTap: () => setState(() {
                            _accent =
                                _accent == 'en-US' ? 'en-GB' : 'en-US';
                          }),
                        ),
                        const SizedBox(width: 8),
                        _TogglePill(
                          label: _hideMeaning ? '已遮住中文' : '遮住中文背词',
                          icon: _hideMeaning
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                          selected: _hideMeaning,
                          onTap: () =>
                              setState(() => _hideMeaning = !_hideMeaning),
                        ),
                      ],
                    ),
                    if (allEntries.length > 3) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => setState(() => _searchQuery = v),
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: '筛选单词、音标或中文释义...',
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _searchQuery.isEmpty
                              ? null
                              : IconButton(
                                  icon: const Icon(Icons.close_rounded, size: 16),
                                  onPressed: () {
                                    _searchCtrl.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.menu_book_outlined,
                                size: 36,
                                color: muted,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                allEntries.isEmpty
                                    ? '还没有录入单词'
                                    : '未找到匹配的单词',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontSize: 13.5, color: muted),
                              ),
                              if (allEntries.isEmpty) ...[
                                const SizedBox(height: 12),
                                OutlinedButton.icon(
                                  onPressed: () => _openVocabForm(),
                                  icon: const Icon(Icons.add_rounded, size: 18),
                                  label: const Text('添加第一个单词'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 2, 14, 90),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final isSpeaking = _speakingId == entry.id;
                          return Material(
                            color: isSpeaking
                                ? primary.withAlpha(18)
                                : surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                              side: BorderSide(
                                color: isSpeaking ? primary : border,
                                width: isSpeaking ? 1.2 : 1,
                              ),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _selecting
                                  ? () => setState(() {
                                        if (_selectedIds.contains(entry.id)) {
                                          _selectedIds.remove(entry.id);
                                        } else {
                                          _selectedIds.add(entry.id);
                                        }
                                      })
                                  : () => _speakEntry(entry),
                              onLongPress: _selecting
                                  ? null
                                  : () => setState(() {
                                        _selecting = true;
                                        _selectedIds
                                          ..clear()
                                          ..add(entry.id);
                                      }),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    if (_selecting)
                                      Checkbox(
                                        value: _selectedIds.contains(entry.id),
                                        visualDensity: VisualDensity.compact,
                                        onChanged: (_) => setState(() {
                                          if (_selectedIds.contains(entry.id)) {
                                            _selectedIds.remove(entry.id);
                                          } else {
                                            _selectedIds.add(entry.id);
                                          }
                                        }),
                                      ),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Wrap(
                                            spacing: 8,
                                            runSpacing: 4,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            children: [
                                              Text(
                                                entry.word,
                                                style: TextStyle(
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.w600,
                                                  color: isSpeaking
                                                      ? primary
                                                      : null,
                                                ),
                                              ),
                                              if (entry.phonetic.isNotEmpty)
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                                  decoration: BoxDecoration(
                                                    color: Theme.of(context)
                                                        .colorScheme
                                                        .surfaceContainerHighest
                                                        .withAlpha(150),
                                                    borderRadius:
                                                        BorderRadius.circular(6),
                                                  ),
                                                  child: Text(
                                                    entry.phonetic,
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      fontFamily: 'monospace',
                                                      color: muted,
                                                    ),
                                                  ),
                                                ),
                                            ],
                                          ),
                                          if (entry.meaning.isNotEmpty) ...[
                                            const SizedBox(height: 5),
                                            _hideMeaning
                                                ? ImageFiltered(
                                                    imageFilter: ImageFilter.blur(
                                                      sigmaX: 4.5,
                                                      sigmaY: 4.5,
                                                    ),
                                                    child: Text(
                                                      entry.meaning,
                                                      style: TextStyle(
                                                        fontSize: 13.5,
                                                        color: muted,
                                                      ),
                                                    ),
                                                  )
                                                : Text(
                                                    entry.meaning,
                                                    style: TextStyle(
                                                      fontSize: 13.5,
                                                      color: muted,
                                                    ),
                                                  ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (!_selecting) ...[
                                      IconButton(
                                        tooltip: '点击朗读',
                                        onPressed: () => _speakEntry(entry),
                                        icon: Icon(
                                          isSpeaking
                                              ? Icons.graphic_eq_rounded
                                              : Icons.volume_up_rounded,
                                          size: 20,
                                          color: isSpeaking ? primary : muted,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: '更多操作',
                                        onPressed: () => _openEntryActions(entry),
                                        icon: Icon(
                                          Icons.more_horiz_rounded,
                                          size: 20,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TogglePill extends StatelessWidget {
  const _TogglePill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;
    final border = Theme.of(context).dividerColor;

    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? primary : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? primary : border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: selected ? onPrimary : null,
            ),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: selected ? onPrimary : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
