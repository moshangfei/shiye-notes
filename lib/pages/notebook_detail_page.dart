import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../models/notebook.dart';
import '../services/note_ocr_service.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/notebook_form_sheet.dart';
import '../widgets/share_export_sheet.dart';
import 'note_editor_page.dart';

/// 记事本内部列表页：展示本册笔记、筛选与左滑删除
class NotebookDetailPage extends StatefulWidget {
  const NotebookDetailPage({
    super.key,
    required this.store,
    required this.bookId,
  });

  final NotebookStore store;
  final String bookId;

  @override
  State<NotebookDetailPage> createState() => _NotebookDetailPageState();
}

class _NotebookDetailPageState extends State<NotebookDetailPage> {
  bool _searching = false;
  bool _scanning = false;
  bool _selecting = false;
  final Set<String> _selectedIds = {};
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _createAndOpenNote() async {
    final note = await widget.store.createNote(widget.bookId);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorPage(
          store: widget.store,
          bookId: widget.bookId,
          initialNote: note,
        ),
      ),
    );
  }

  Future<void> _openNote(NoteItem note) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorPage(
          store: widget.store,
          bookId: widget.bookId,
          initialNote: note,
        ),
      ),
    );
  }

  Future<void> _scanBookToNewNote() async {
    if (_scanning) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (sheetCtx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text(
                '书页拍照 / 相册识图',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('自动识别大段教材、板书或讲义文字并写入新笔记'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照识图'),
              onTap: () => Navigator.of(sheetCtx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选图识图'),
              onTap: () => Navigator.of(sheetCtx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _scanning = true);
    try {
      final outcome = await NoteOcrService.pickAndRecognize(source: source);
      if (!mounted) return;
      if (outcome.cancelled) return;
      if (outcome.errorMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(outcome.errorMessage!)),
        );
        return;
      }
      final result = outcome.result;
      if (result == null || result.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('未识别到清晰文字，请换一张正对书页的照片重试')),
        );
        return;
      }

      final firstLine = result.text.split('\n').first.trim();
      final title = firstLine.length > 24 ? firstLine.substring(0, 24) : firstLine;
      final emptyNote = await widget.store.createNote(widget.bookId);
      final filledNote = emptyNote.copyWith(
        title: title.isEmpty ? '书页识图笔记' : title,
        content: result.text,
        imagePaths: [result.imagePath],
      );
      await widget.store.saveNote(bookId: widget.bookId, note: filledNote);
      if (!mounted) return;
      await _openNote(filledNote);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _editBookCover(Notebook book) async {
    final result = await showNotebookFormSheet(context, initial: book);
    if (result == null) return;
    await widget.store.updateNotebook(
      bookId: book.id,
      title: result.title,
      tag: result.tag,
      desc: result.desc,
      coverTheme: result.coverTheme,
    );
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
            body: const Center(child: Text('该记事本已被删除')),
          );
        }

        final q = _query.trim().toLowerCase();
        final notes = [...book.notes]
          ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
        final filteredNotes = q.isEmpty
            ? notes
            : notes
                .where(
                  (n) =>
                      n.title.toLowerCase().includes(q) ||
                      n.content.toLowerCase().includes(q),
                )
                .toList();

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 4,
            title: Row(
              children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: book.coverTheme.swatchColor,
                    borderRadius: BorderRadius.circular(3),
                    border: Border.all(color: const Color(0x28000000)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '搜索本册',
                icon: Icon(
                  _searching ? Icons.close_rounded : Icons.search_rounded,
                ),
                onPressed: () {
                  setState(() {
                    _searching = !_searching;
                    if (!_searching) {
                      _query = '';
                      _searchCtrl.clear();
                    }
                  });
                },
              ),
              TextButton.icon(
                onPressed: _scanning ? null : _scanBookToNewNote,
                icon: _scanning
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.document_scanner_outlined, size: 18),
                label: Text(_scanning ? '识别中' : '识图'),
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
                tooltip: '编辑记事本',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _editBookCover(book),
              ),
            ],
          ),
          floatingActionButton: _selecting
              ? null
              : FloatingActionButton(
                  tooltip: '新建笔记',
                  onPressed: _createAndOpenNote,
                  child: const Icon(Icons.edit_note_rounded, size: 26),
                ),
          bottomNavigationBar: _selecting
              ? BatchSelectionBar(
                  selectedCount: _selectedIds.length,
                  totalCount: filteredNotes.length,
                  onToggleAll: () {
                    setState(() {
                      if (_selectedIds.length >= filteredNotes.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(filteredNotes.map((n) => n.id));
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
                        SnackBar(content: Text('已复制 ${_selectedIds.length} 篇笔记')),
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
                      unit: '篇笔记',
                    );
                    if (!ok) return;
                    await widget.store.deleteNotesBatch(
                      bookId: book.id,
                      noteIds: Set<String>.from(_selectedIds),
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
              if (_searching)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                  child: TextField(
                    controller: _searchCtrl,
                    autofocus: true,
                    onChanged: (val) => setState(() => _query = val),
                    decoration: const InputDecoration(
                      hintText: '筛选本册笔记…',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                    ),
                  ),
                ),
              Expanded(
                child: filteredNotes.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                q.isEmpty ? '这本记事本还是空的' : '没有匹配的笔记',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                              if (q.isEmpty) ...[
                                const SizedBox(height: 14),
                                FilledButton.icon(
                                  onPressed: _createAndOpenNote,
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('写下第一页笔记'),
                                ),
                                const SizedBox(height: 10),
                                OutlinedButton.icon(
                                  onPressed: _scanning ? null : _scanBookToNewNote,
                                  icon: const Icon(
                                    Icons.document_scanner_outlined,
                                    size: 18,
                                  ),
                                  label: const Text('拍照识图记笔记'),
                                ),
                              ],
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                        itemCount: filteredNotes.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (context, index) {
                          final note = filteredNotes[index];
                          return Dismissible(
                            key: ValueKey(note.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 20),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .error
                                    .withAlpha(32),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                color: Theme.of(context).colorScheme.error,
                              ),
                            ),
                            onDismissed: (_) {
                              widget.store.deleteNote(
                                bookId: book.id,
                                noteId: note.id,
                              );
                            },
                            child: _NoteListCard(
                              note: note,
                              selecting: _selecting,
                              selected: _selectedIds.contains(note.id),
                              onTap: _selecting
                                  ? () => setState(() {
                                        if (_selectedIds.contains(note.id)) {
                                          _selectedIds.remove(note.id);
                                        } else {
                                          _selectedIds.add(note.id);
                                        }
                                      })
                                  : () => _openNote(note),
                              onLongPress: _selecting
                                  ? null
                                  : () => setState(() {
                                        _selecting = true;
                                        _selectedIds
                                          ..clear()
                                          ..add(note.id);
                                      }),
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

extension _StringMatchExt on String {
  bool includes(String query) => contains(query);
}

class _NoteListCard extends StatelessWidget {
  const _NoteListCard({
    required this.note,
    required this.onTap,
    this.selecting = false,
    this.selected = false,
    this.onLongPress,
  });

  final NoteItem note;
  final VoidCallback onTap;
  final bool selecting;
  final bool selected;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final border = Theme.of(context).dividerColor;
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(140);

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: border, width: 0.8),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (selecting)
                Checkbox(
                  value: selected,
                  visualDensity: VisualDensity.compact,
                  onChanged: (_) => onTap(),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            note.displayTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                  if (note.imagePaths.isNotEmpty)
                    Container(
                      margin: const EdgeInsets.only(left: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: Theme.of(context)
                            .colorScheme
                            .primary
                            .withAlpha(20),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '图 ${note.imagePaths.length}',
                        style: TextStyle(
                          fontSize: 11,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                note.snippet,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  height: 1.45,
                  color:
                      Theme.of(context).colorScheme.onSurface.withAlpha(175),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    formatRelativeTime(note.updatedAt),
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
                  Text(
                    '${note.wordCount} 字',
                    style: TextStyle(fontSize: 11.5, color: muted),
                  ),
                ],
              ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
