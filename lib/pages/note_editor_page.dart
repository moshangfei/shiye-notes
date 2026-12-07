import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../models/notebook.dart';
import '../services/note_ocr_service.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/share_export_sheet.dart';

/// 手机端沉浸式书写与阅读预览页
class NoteEditorPage extends StatefulWidget {
  const NoteEditorPage({
    super.key,
    required this.store,
    required this.bookId,
    required this.initialNote,
  });

  final NotebookStore store;
  final String bookId;
  final NoteItem initialNote;

  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _contentCtrl;
  Timer? _debounce;
  bool _previewMode = false;
  bool _scanning = false;
  String _saveLabel = '已自动保存';
  late NoteItem _currentNote;

  @override
  void initState() {
    super.initState();
    _currentNote = widget.initialNote;
    _titleCtrl = TextEditingController(text: _currentNote.title);
    _contentCtrl = TextEditingController(text: _currentNote.content);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _flushSaveSync();
    _titleCtrl.dispose();
    _contentCtrl.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (_saveLabel != '保存中…') {
      setState(() => _saveLabel = '保存中…');
    } else {
      setState(() {});
    }
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), _saveNow);
  }

  Future<void> _saveNow() async {
    _debounce?.cancel();
    final title = _titleCtrl.text;
    final content = _contentCtrl.text;
    if (title == _currentNote.title && content == _currentNote.content) {
      if (mounted && _saveLabel != '已自动保存') {
        setState(() => _saveLabel = '已自动保存');
      }
      return;
    }

    _currentNote = _currentNote.copyWith(
      title: title,
      content: content,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    await widget.store.saveNote(bookId: widget.bookId, note: _currentNote);
    if (mounted) {
      setState(() => _saveLabel = '已自动保存');
    }
  }

  void _flushSaveSync() {
    final title = _titleCtrl.text;
    final content = _contentCtrl.text;
    if (title != _currentNote.title || content != _currentNote.content) {
      final updated = _currentNote.copyWith(
        title: title,
        content: content,
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      _currentNote = updated;
      Future<void>.microtask(() {
        widget.store.saveNote(bookId: widget.bookId, note: updated);
      });
    }
  }

  Future<void> _deleteAndExit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除笔记'),
        content: const Text('确定要删除这篇笔记吗？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            child: const Text('删除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.store.deleteNote(
        bookId: widget.bookId,
        noteId: _currentNote.id,
      );
      if (mounted) Navigator.of(context).pop();
    }
  }

  void _insertAtLineStart(String prefix) {
    final value = _contentCtrl.value;
    final text = value.text;
    final selectionStart = value.selection.start < 0 ? text.length : value.selection.start;
    final lineStart = text.lastIndexOf('\n', selectionStart > 0 ? selectionStart - 1 : 0) + 1;
    final insertion = prefix == '---' ? '\n---\n' : prefix;
    final target = prefix == '---' ? selectionStart : lineStart;

    final updated = text.replaceRange(target, target, insertion);
    _contentCtrl.value = TextEditingValue(
      text: updated,
      selection: TextSelection.collapsed(offset: target + insertion.length),
    );
    _onChanged();
  }

  Future<void> _scanPhotoIntoNote() async {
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
                '识图录入（免 API Key）',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text('直接识别书页、黑板或讲义图片中的大段文字并插入笔记'),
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

      if (_titleCtrl.text.trim().isEmpty) {
        final firstLine = result.text.split('\n').first.trim();
        _titleCtrl.text =
            firstLine.length > 24 ? firstLine.substring(0, 24) : firstLine;
      }

      final cur = _contentCtrl.text;
      final sep = cur.trim().isEmpty ? '' : '\n\n';
      final nextContent = '$cur$sep${result.text}';
      _contentCtrl.value = TextEditingValue(
        text: nextContent,
        selection: TextSelection.collapsed(offset: nextContent.length),
      );
      _currentNote = _currentNote.copyWith(
        imagePaths: [..._currentNote.imagePaths, result.imagePath],
        updatedAt: DateTime.now().millisecondsSinceEpoch,
      );
      await _saveNow();
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('识图文字已写入笔记，并附上了原图')),
        );
      }
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  void _removeImageAt(int index) {
    final nextPaths = [..._currentNote.imagePaths]..removeAt(index);
    _currentNote = _currentNote.copyWith(
      imagePaths: nextPaths,
      updatedAt: DateTime.now().millisecondsSinceEpoch,
    );
    setState(() {});
    widget.store.saveNote(bookId: widget.bookId, note: _currentNote);
  }

  void _previewImage(String path) {
    showDialog<void>(
      context: context,
      builder: (dialogCtx) => Dialog(
        child: InteractiveViewer(
          child: kIsWeb ? Image.network(path) : Image.file(File(path)),
        ),
      ),
    );
  }

  int get _wordCount =>
      _contentCtrl.text.replaceAll(RegExp(r'\s+'), '').length;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(140);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(
          _saveLabel,
          style: TextStyle(fontSize: 13, color: muted, fontWeight: FontWeight.w400),
        ),
        actions: [
          TextButton.icon(
            onPressed: _scanning ? null : _scanPhotoIntoNote,
            icon: _scanning
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.document_scanner_outlined, size: 18),
            label: Text(_scanning ? '识别中' : '识图'),
          ),
          TextButton.icon(
            onPressed: () async {
              await _saveNow();
              setState(() => _previewMode = !_previewMode);
            },
            icon: Icon(
              _previewMode ? Icons.edit_outlined : Icons.visibility_outlined,
              size: 18,
            ),
            label: Text(_previewMode ? '编辑' : '预览'),
          ),
          IconButton(
            tooltip: '分享这篇笔记 (Word/Excel/PPT)',
            icon: const Icon(Icons.ios_share_outlined, size: 20),
            onPressed: () async {
              await _saveNow();
              final book = widget.store.findNotebookById(widget.bookId);
              if (!context.mounted || book == null) return;
              await showShareExportSheet(
                context,
                OfficeExportService.fromNote(book, _currentNote),
              );
            },
          ),
          IconButton(
            tooltip: '删除笔记',
            icon: const Icon(Icons.delete_outline_rounded, size: 21),
            onPressed: _deleteAndExit,
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '更新于 ${formatRelativeTime(_currentNote.updatedAt)}',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                      Text(
                        '$_wordCount 字',
                        style: TextStyle(fontSize: 12, color: muted),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _titleCtrl,
                    readOnly: _previewMode,
                    onChanged: (_) => _onChanged(),
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                    ),
                    decoration: const InputDecoration(
                      hintText: '无标题笔记',
                      filled: false,
                      border: InputBorder.none,
                      contentPadding: EdgeInsets.symmetric(vertical: 6),
                    ),
                  ),
                  Divider(height: 20, color: Theme.of(context).dividerColor),
                  if (_currentNote.imagePaths.isNotEmpty) ...[
                    SizedBox(
                      height: 76,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: _currentNote.imagePaths.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 8),
                        itemBuilder: (context, idx) {
                          final path = _currentNote.imagePaths[idx];
                          return Stack(
                            children: [
                              GestureDetector(
                                onTap: () => _previewImage(path),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: kIsWeb
                                      ? Image.network(
                                          path,
                                          width: 76,
                                          height: 76,
                                          fit: BoxFit.cover,
                                        )
                                      : Image.file(
                                          File(path),
                                          width: 76,
                                          height: 76,
                                          fit: BoxFit.cover,
                                        ),
                                ),
                              ),
                              Positioned(
                                top: 3,
                                right: 3,
                                child: GestureDetector(
                                  onTap: () => _removeImageAt(idx),
                                  child: Container(
                                    width: 18,
                                    height: 18,
                                    decoration: const BoxDecoration(
                                      color: Color(0xB8111827),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.close_rounded,
                                      size: 12,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_previewMode)
                    _SimpleMarkdownBody(content: _contentCtrl.text)
                  else
                    TextField(
                      controller: _contentCtrl,
                      onChanged: (_) => _onChanged(),
                      maxLines: null,
                      minLines: 14,
                      keyboardType: TextInputType.multiline,
                      style: const TextStyle(fontSize: 16, height: 1.75),
                      decoration: const InputDecoration(
                        hintText: '从这里开始记录你的想法……',
                        filled: false,
                        border: InputBorder.none,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                ],
              ),
            ),
          ),
          if (!_previewMode)
            _KeyboardFormatBar(
              onInsert: _insertAtLineStart,
              onScanPhoto: _scanPhotoIntoNote,
            ),
        ],
      ),
    );
  }
}

class _KeyboardFormatBar extends StatelessWidget {
  const _KeyboardFormatBar({
    required this.onInsert,
    required this.onScanPhoto,
  });

  final ValueChanged<String> onInsert;
  final VoidCallback onScanPhoto;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final border = Theme.of(context).dividerColor;

    return Container(
      decoration: BoxDecoration(
        color: surface,
        border: Border(top: BorderSide(color: border, width: 0.8)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            children: [
              _FormatChip(
                label: '识图',
                icon: Icons.document_scanner_outlined,
                onTap: onScanPhoto,
              ),
              _FormatChip(label: 'H1', onTap: () => onInsert('# ')),
              _FormatChip(label: 'H2', onTap: () => onInsert('## ')),
              _FormatChip(label: '清单', onTap: () => onInsert('- [ ] ')),
              _FormatChip(label: '列表', onTap: () => onInsert('- ')),
              _FormatChip(label: '引用', onTap: () => onInsert('> ')),
              _FormatChip(label: '分割线', onTap: () => onInsert('---')),
            ],
          ),
        ),
      ),
    );
  }
}

class _FormatChip extends StatelessWidget {
  const _FormatChip({required this.label, required this.onTap, this.icon});

  final String label;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: ActionChip(
        avatar: icon == null ? null : Icon(icon, size: 15),
        label: Text(label, style: const TextStyle(fontSize: 12)),
        visualDensity: VisualDensity.compact,
        side: BorderSide.none,
        onPressed: onTap,
      ),
    );
  }
}

/// 轻量阅读预览渲染（标题、清单、引用、分割线、列表）
class _SimpleMarkdownBody extends StatelessWidget {
  const _SimpleMarkdownBody({required this.content});

  final String content;

  @override
  Widget build(BuildContext context) {
    final lines = content.split('\n');
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(140);
    final accent = Theme.of(context).colorScheme.primary;

    if (content.trim().isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text('暂无内容', style: TextStyle(color: muted, fontSize: 15)),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines.map((rawLine) {
        final line = rawLine.trimRight();
        if (line.trim().isEmpty) return const SizedBox(height: 10);
        if (line.trim() == '---') {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(color: Theme.of(context).dividerColor),
          );
        }
        if (line.startsWith('# ')) {
          return Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Text(
              line.substring(2),
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w600),
            ),
          );
        }
        if (line.startsWith('## ')) {
          return Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 4),
            child: Text(
              line.substring(3),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          );
        }
        if (line.startsWith('> ')) {
          return Container(
            margin: const EdgeInsets.symmetric(vertical: 6),
            padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: accent, width: 3)),
            ),
            child: Text(
              line.substring(2),
              style: TextStyle(
                fontSize: 15.5,
                height: 1.65,
                color: Theme.of(context).colorScheme.onSurface.withAlpha(185),
              ),
            ),
          );
        }
        if (line.startsWith('- [x] ') || line.startsWith('- [X] ')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_box_rounded, size: 18, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    line.substring(6),
                    style: TextStyle(
                      fontSize: 15.5,
                      color: muted,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        if (line.startsWith('- [ ] ')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.check_box_outline_blank_rounded, size: 18, color: muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    line.substring(6),
                    style: const TextStyle(fontSize: 15.5, height: 1.55),
                  ),
                ),
              ],
            ),
          );
        }
        if (line.startsWith('- ')) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('  •  ', style: TextStyle(fontSize: 15.5)),
                Expanded(
                  child: Text(
                    line.substring(2),
                    style: const TextStyle(fontSize: 15.5, height: 1.65),
                  ),
                ),
              ],
            ),
          );
        }

        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Text(
            line,
            style: const TextStyle(fontSize: 16, height: 1.75),
          ),
        );
      }).toList(),
    );
  }
}
