import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../models/notebook.dart';
import '../services/notebook_store.dart';
import 'book_cover_tile.dart';

class NotebookFormResult {
  const NotebookFormResult({
    required this.type,
    required this.title,
    required this.tag,
    required this.desc,
    required this.coverTheme,
    this.coverImagePath = '',
    this.customColorValue,
  });

  final NotebookType type;
  final String title;
  final String tag;
  final String desc;
  final BookCoverTheme coverTheme;
  final String coverImagePath;
  final int? customColorValue;
}

/// 统一将封面与元数据修改写入 NotebookStore
Future<void> applyNotebookFormResult(
  NotebookStore store,
  NotebookFormResult result, {
  Notebook? existing,
}) async {
  if (existing == null) {
    await store.createNotebook(
      type: result.type,
      title: result.title,
      tag: result.tag,
      desc: result.desc,
      coverTheme: result.coverTheme,
      coverImagePath: result.coverImagePath,
      customColorValue: result.customColorValue,
    );
  } else {
    await store.updateNotebook(
      bookId: existing.id,
      title: result.title,
      tag: result.tag,
      desc: result.desc,
      coverTheme: result.coverTheme,
      coverImagePath: result.coverImagePath,
      customColorValue: result.customColorValue,
      clearCustomColor: result.customColorValue == null,
    );
  }
}

Future<NotebookFormResult?> showNotebookFormSheet(
  BuildContext context, {
  Notebook? initial,
  VoidCallback? onDelete,
  WidgetBuilder? extraBuilder,
}) {
  return showModalBottomSheet<NotebookFormResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (context) => _NotebookFormSheet(
      initial: initial,
      onDelete: onDelete,
      extraBuilder: extraBuilder,
    ),
  );
}

class _NotebookFormSheet extends StatefulWidget {
  const _NotebookFormSheet({
    this.initial,
    this.onDelete,
    this.extraBuilder,
  });

  final Notebook? initial;
  final VoidCallback? onDelete;
  final WidgetBuilder? extraBuilder;

  @override
  State<_NotebookFormSheet> createState() => _NotebookFormSheetState();
}

class _NotebookFormSheetState extends State<_NotebookFormSheet> {
  static const List<Color> _extraColors = [
    Color(0xFF0F766E),
    Color(0xFF1D4ED8),
    Color(0xFF7C3AED),
    Color(0xFFBE185D),
    Color(0xFFB45309),
    Color(0xFF334155),
    Color(0xFFD9F99D),
  ];

  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late final TextEditingController _tagCtrl;
  late NotebookType _selectedType;
  late BookCoverTheme _selectedTheme;
  late String _coverImagePath;
  int? _customColorValue;
  bool _colorTouched = false;
  bool _tagTouched = false;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    _selectedType = widget.initial?.type ?? NotebookType.note;
    _titleCtrl = TextEditingController(text: widget.initial?.title ?? '');
    _descCtrl = TextEditingController(text: widget.initial?.desc ?? '');
    _tagCtrl = TextEditingController(
      text: widget.initial?.tag ?? _selectedType.defaultTag,
    );
    _selectedTheme = widget.initial?.coverTheme ?? BookCoverTheme.white;
    _coverImagePath = widget.initial?.coverImagePath ?? '';
    _customColorValue = widget.initial?.customColorValue;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _tagCtrl.dispose();
    super.dispose();
  }

  void _selectType(NotebookType type) {
    setState(() {
      _selectedType = type;
      if (!_tagTouched && !_isEditing) {
        _tagCtrl.text = type.defaultTag;
      }
      if (!_colorTouched) {
        _customColorValue = null;
        _selectedTheme = switch (type) {
          NotebookType.note => BookCoverTheme.white,
          NotebookType.ledger => BookCoverTheme.amber,
          NotebookType.vault => BookCoverTheme.slate,
          NotebookType.account => BookCoverTheme.violet,
          NotebookType.reminder => BookCoverTheme.rose,
          NotebookType.vocab => BookCoverTheme.teal,
        };
      }
    });
  }

  Future<void> _pickCoverImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 1080,
        imageQuality: 88,
      );
      if (picked != null && mounted) {
        setState(() => _coverImagePath = picked.path);
      }
    } catch (_) {}
  }

  void _submit() {
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请输入本子名称')),
      );
      return;
    }

    final customTag = _tagCtrl.text.trim();
    Navigator.of(context).pop(
      NotebookFormResult(
        type: _selectedType,
        title: title,
        tag: customTag.isEmpty ? _selectedType.defaultTag : customTag,
        desc: _descCtrl.text.trim(),
        coverTheme: _selectedTheme,
        coverImagePath: _coverImagePath,
        customColorValue: _customColorValue,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final primaryColor = Theme.of(context).colorScheme.primary;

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
                Text(
                  _isEditing ? '编辑本子' : '新建本子',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('取消'),
                ),
              ],
            ),
            if (!_isEditing) ...[
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: NotebookType.values.map((type) {
                  final selected = type == _selectedType;
                  return ChoiceChip(
                    label: Text(type.label),
                    selected: selected,
                    onSelected: (_) => _selectType(type),
                  );
                }).toList(),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 96,
                  child: BookCoverCard(
                    title: _titleCtrl.text.trim(),
                    tag: _tagCtrl.text.trim().isEmpty
                        ? _selectedType.defaultTag
                        : _tagCtrl.text.trim(),
                    desc: _descCtrl.text.trim(),
                    coverTheme: _selectedTheme,
                    type: _selectedType,
                    compact: true,
                    coverImagePath: _coverImagePath,
                    customColorValue: _customColorValue,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '本子名称',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Theme.of(context)
                                .colorScheme
                                .onSurface
                                .withAlpha(150),
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      TextField(
                        controller: _titleCtrl,
                        autofocus: !_isEditing,
                        maxLength: 20,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: switch (_selectedType) {
                            NotebookType.note => '如：高数笔记、随手记',
                            NotebookType.ledger => '如：日常记账、旅行开销',
                            NotebookType.vault => '如：API与卡密本',
                            NotebookType.account => '如：常用账号本',
                            NotebookType.reminder => '如：生活与签到提醒',
                            NotebookType.vocab => '如：英语四六级词汇',
                          },
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _descCtrl,
                        maxLength: 36,
                        textInputAction: TextInputAction.next,
                        onChanged: (_) => setState(() {}),
                        decoration: const InputDecoration(
                          hintText: '本子备注（可选）',
                          counterText: '',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _tagCtrl,
                        maxLength: 6,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) {
                          _tagTouched = true;
                          setState(() {});
                        },
                        onSubmitted: (_) => _submit(),
                        decoration: const InputDecoration(
                          hintText: '封面角标文字（如：课程/私密）',
                          counterText: '',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  '封面外观（颜色或自定义图片）',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                if (_coverImagePath.isNotEmpty)
                  TextButton(
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    onPressed: () => setState(() => _coverImagePath = ''),
                    child: const Text('清除图片', style: TextStyle(fontSize: 12)),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: () => _pickCoverImage(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined, size: 16),
                  label: Text(_coverImagePath.isEmpty ? '相册选封面' : '换封面图'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => _pickCoverImage(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined, size: 16),
                  label: const Text('拍照'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: BookCoverTheme.values.map((theme) {
                final selected =
                    _coverImagePath.isEmpty &&
                    _customColorValue == null &&
                    theme == _selectedTheme;
                return GestureDetector(
                  onTap: () {
                    _colorTouched = true;
                    setState(() {
                      _coverImagePath = '';
                      _customColorValue = null;
                      _selectedTheme = theme;
                    });
                  },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: theme.swatchColor,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? primaryColor
                            : const Color(0x28000000),
                        width: selected ? 2.2 : 1,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: theme.textColor,
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: _extraColors.map((col) {
                final val = col.toARGB32();
                final selected =
                    _coverImagePath.isEmpty && _customColorValue == val;
                final isDark = ThemeData.estimateBrightnessForColor(col) ==
                    Brightness.dark;
                return GestureDetector(
                  onTap: () {
                    _colorTouched = true;
                    setState(() {
                      _coverImagePath = '';
                      _customColorValue = val;
                    });
                  },
                  child: Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: col,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? primaryColor
                            : const Color(0x28000000),
                        width: selected ? 2.2 : 1,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: isDark ? Colors.white : Colors.black87,
                          )
                        : null,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            if (widget.extraBuilder != null) ...[
              widget.extraBuilder!(context),
              const SizedBox(height: 16),
            ],
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(_isEditing ? '保存' : '创建${_selectedType.label}'),
            ),
            if (_isEditing && widget.onDelete != null) ...[
              const SizedBox(height: 14),
              Center(
                child: TextButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    widget.onDelete!();
                  },
                  style: TextButton.styleFrom(
                    minimumSize: Size.zero,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: Theme.of(context)
                        .colorScheme
                        .error
                        .withAlpha(190),
                  ),
                  child: const Text(
                    '删除本子',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
