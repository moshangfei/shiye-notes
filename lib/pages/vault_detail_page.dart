import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/notebook.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/notebook_form_sheet.dart';
import '../widgets/share_export_sheet.dart';

enum _VaultFilter { all, unused, used }

/// 密钥本详情页：表格行式管理（脱敏/全隐藏密钥 -> 复制按钮 -> √已用勾选 -> ...时间与更多）
class VaultDetailPage extends StatefulWidget {
  const VaultDetailPage({
    super.key,
    required this.store,
    required this.bookId,
  });

  final NotebookStore store;
  final String bookId;

  @override
  State<VaultDetailPage> createState() => _VaultDetailPageState();
}

class _VaultDetailPageState extends State<VaultDetailPage> {
  _VaultFilter _filter = _VaultFilter.all;
  bool _selecting = false;
  final Set<String> _selectedIds = {};

  void _toggleSelectMode() {
    setState(() {
      _selecting = !_selecting;
      _selectedIds.clear();
    });
  }

  Future<void> _openAddSecretSheet() async {
    final secretCtrl = TextEditingController();
    final labelCtrl = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        final bottomInset = MediaQuery.of(sheetCtx).viewInsets.bottom;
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
                const Text(
                  '添加密钥 / 卡密',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                Text(
                  '支持单条输入，或每行一条批量粘贴添加。',
                  style: TextStyle(
                    fontSize: 12,
                    color: Theme.of(sheetCtx).colorScheme.onSurface.withAlpha(140),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: secretCtrl,
                  autofocus: true,
                  maxLines: 4,
                  minLines: 2,
                  decoration: const InputDecoration(
                    labelText: '密钥内容',
                    hintText: '输入密钥、兑换码或账号密码（可多行）',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: labelCtrl,
                  maxLength: 20,
                  decoration: const InputDecoration(
                    labelText: '备注说明（可选）',
                    hintText: '如：测试 Key / 兑换码批次',
                    counterText: '',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    final lines = secretCtrl.text
                        .split(RegExp(r'\r?\n'))
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty)
                        .toList();
                    if (lines.isEmpty) return;

                    await widget.store.addSecretEntries(
                      bookId: widget.bookId,
                      secrets: lines,
                      label: labelCtrl.text.trim(),
                    );
                    if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('添加到表格'),
                ),
              ],
            ),
          ),
        );
      },
    );

    secretCtrl.dispose();
    labelCtrl.dispose();
  }

  Future<void> _copySecret(SecretEntry entry) async {
    await Clipboard.setData(ClipboardData(text: entry.secret));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('已复制密钥'),
          duration: Duration(seconds: 1),
        ),
      );
  }

  void _openRowMoreMenu(SecretEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        final muted = Theme.of(sheetCtx).colorScheme.onSurface.withAlpha(140);
        final border = Theme.of(sheetCtx).dividerColor;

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
                      color: border,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  entry.label.isNotEmpty ? entry.label : '密钥记录详情',
                  style: const TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                // 1. 放入时间
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(sheetCtx)
                        .colorScheme
                        .onSurface
                        .withAlpha(10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('放入时间', style: TextStyle(fontSize: 13, color: muted)),
                          Text(
                            formatFullDateTime(entry.createdAt),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      // 2. √ 选时间（代表已使用时间）
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('√ 选时间', style: TextStyle(fontSize: 13, color: muted)),
                          Text(
                            entry.used && entry.usedAt != null
                                ? formatFullDateTime(entry.usedAt!)
                                : '尚未使用（未勾选 √）',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: entry.used ? null : muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // 3. 更多操作
                Text('更多操作', style: TextStyle(fontSize: 12, color: muted)),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.visibility_outlined, size: 20),
                  title: const Text('查看完整密钥明文', style: TextStyle(fontSize: 14)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showPlainSecretDialog(entry);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.edit_outlined, size: 20),
                  title: const Text('修改密钥或备注', style: TextStyle(fontSize: 14)),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _openEditEntryDialog(entry);
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.delete_outline_rounded,
                    size: 20,
                    color: Theme.of(sheetCtx).colorScheme.error,
                  ),
                  title: Text(
                    '删除记录',
                    style: TextStyle(
                      fontSize: 14,
                      color: Theme.of(sheetCtx).colorScheme.error,
                    ),
                  ),
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    await widget.store.deleteSecretEntry(
                      bookId: widget.bookId,
                      entryId: entry.id,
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

  void _showPlainSecretDialog(SecretEntry entry) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(entry.label.isNotEmpty ? entry.label : '完整密钥'),
        content: SelectableText(
          entry.secret,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () {
              _copySecret(entry);
              Navigator.of(ctx).pop();
            },
            child: const Text('复制并关闭'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  Future<void> _openEditEntryDialog(SecretEntry entry) async {
    final secretCtrl = TextEditingController(text: entry.secret);
    final labelCtrl = TextEditingController(text: entry.label);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('编辑记录'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: secretCtrl,
              decoration: const InputDecoration(labelText: '密钥内容'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: labelCtrl,
              decoration: const InputDecoration(labelText: '备注'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              await widget.store.updateSecretEntry(
                bookId: widget.bookId,
                entryId: entry.id,
                secret: secretCtrl.text,
                label: labelCtrl.text,
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );

    secretCtrl.dispose();
    labelCtrl.dispose();
  }

  Future<void> _editBookMeta(Notebook book) async {
    final result = await showNotebookFormSheet(
      context,
      initial: book,
      extraBuilder: (ctx) => ListenableBuilder(
        listenable: widget.store,
        builder: (sheetCtx, _) {
          final scheme = Theme.of(sheetCtx).colorScheme;
          final border = Theme.of(sheetCtx).dividerColor;
          final muted = scheme.onSurface.withAlpha(140);
          return Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: border, width: 0.8)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '密钥本样式方案',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: Text(
                          '极简新版',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: !widget.store.vaultClassicStyle
                                ? scheme.onPrimary
                                : scheme.onSurface,
                          ),
                        ),
                        selected: !widget.store.vaultClassicStyle,
                        selectedColor: scheme.primary,
                        onSelected: (_) =>
                            widget.store.setVaultClassicStyle(false),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ChoiceChip(
                        label: Text(
                          '经典原版',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: widget.store.vaultClassicStyle
                                ? scheme.onPrimary
                                : scheme.onSurface,
                          ),
                        ),
                        selected: widget.store.vaultClassicStyle,
                        selectedColor: scheme.primary,
                        onSelected: (_) =>
                            widget.store.setVaultClassicStyle(true),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  widget.store.vaultClassicStyle
                      ? '当前：“复制”文字按钮 + 方框 √'
                      : '当前：双框图标 + 圆形绿 √',
                  style: TextStyle(fontSize: 11, color: muted),
                ),
              ],
            ),
          );
        },
      ),
    );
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
            body: const Center(child: Text('该密钥本已被删除')),
          );
        }

        final entries = book.secretEntries.where((e) {
          return switch (_filter) {
            _VaultFilter.all => true,
            _VaultFilter.unused => !e.used,
            _VaultFilter.used => e.used,
          };
        }).toList();

        final unusedCount = book.secretEntries.where((e) => !e.used).length;
        final usedCount = book.secretEntries.where((e) => e.used).length;
        final border = Theme.of(context).dividerColor;
        final surface = Theme.of(context).colorScheme.surface;
        final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);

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
                if (book.desc.isNotEmpty)
                  Text(
                    book.desc,
                    style: TextStyle(fontSize: 11, color: muted),
                  ),
              ],
            ),
            actions: [
              if (!_selecting)
                IconButton(
                  tooltip: '添加密钥',
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: _openAddSecretSheet,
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
                onPressed: _toggleSelectMode,
              ),
              IconButton(
                tooltip: '编辑本子名称与封面',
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
                    final picked = entries
                        .where((e) => _selectedIds.contains(e.id))
                        .map((e) => e.secret)
                        .toList();
                    if (picked.isEmpty) return;
                    await Clipboard.setData(
                      ClipboardData(text: picked.join('\n')),
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已复制 ${picked.length} 条密钥')),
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
                    final count = _selectedIds.length;
                    final ok = await confirmBatchDeleteDialog(
                      context,
                      count: count,
                      unit: '条密钥',
                    );
                    if (!ok) return;
                    await widget.store.deleteSecretsBatch(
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
              // 顶部状态筛选栏
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Row(
                  children: [
                    _VaultFilterChip(
                      label: '全部 (${book.secretEntries.length})',
                      selected: _filter == _VaultFilter.all,
                      onTap: () => setState(() {
                        _filter = _VaultFilter.all;
                        _selectedIds.clear();
                      }),
                    ),
                    const SizedBox(width: 8),
                    _VaultFilterChip(
                      label: '未使用 ($unusedCount)',
                      selected: _filter == _VaultFilter.unused,
                      onTap: () => setState(() {
                        _filter = _VaultFilter.unused;
                        _selectedIds.clear();
                      }),
                    ),
                    const SizedBox(width: 8),
                    _VaultFilterChip(
                      label: '已使用 ($usedCount)',
                      selected: _filter == _VaultFilter.used,
                      onTap: () => setState(() {
                        _filter = _VaultFilter.used;
                        _selectedIds.clear();
                      }),
                    ),
                  ],
                ),
              ),
              // 表格表头
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.onSurface.withAlpha(12),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(10),
                  ),
                  border: Border.all(color: border, width: 0.8),
                ),
                child: Row(
                  children: [
                    if (_selecting) const SizedBox(width: 34),
                    Expanded(
                      child: Text(
                        '密钥 / 号码',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: muted,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 52,
                      child: Center(
                        child: Text(
                          '复制',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      child: Center(
                        child: Text(
                          '已用',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 34,
                      child: Center(
                        child: Text(
                          '···',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: muted,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // 表格内容行
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '暂无密钥记录',
                              style: TextStyle(fontSize: 13.5, color: muted),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _openAddSecretSheet,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('添加密钥'),
                            ),
                          ],
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final isLast = index == entries.length - 1;

                          return InkWell(
                            onTap: _selecting
                                ? () => setState(() {
                                      if (_selectedIds.contains(entry.id)) {
                                        _selectedIds.remove(entry.id);
                                      } else {
                                        _selectedIds.add(entry.id);
                                      }
                                    })
                                : null,
                            onLongPress: _selecting
                                ? null
                                : () => setState(() {
                                      _selecting = true;
                                      _selectedIds
                                        ..clear()
                                        ..add(entry.id);
                                    }),
                            child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: surface,
                              border: Border(
                                left: BorderSide(color: border, width: 0.8),
                                right: BorderSide(color: border, width: 0.8),
                                bottom: BorderSide(color: border, width: 0.8),
                              ),
                              borderRadius: isLast
                                  ? const BorderRadius.vertical(
                                      bottom: Radius.circular(10),
                                    )
                                  : null,
                            ),
                            child: Row(
                              children: [
                                if (_selecting)
                                  SizedBox(
                                    width: 34,
                                    child: Checkbox(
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
                                  ),
                                // 1. 前面：用户输入（未使用仅部分显示；√ 勾选后隐藏所有字符）
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        entry.maskedDisplay,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w500,
                                          color: entry.used ? muted : null,
                                          letterSpacing: entry.used ? 1.5 : 0.2,
                                        ),
                                      ),
                                      if (entry.label.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          entry.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                // 2. √ 和前面密钥之间：复制按钮（支持设置切换图标 / 原版文字）
                                SizedBox(
                                  width: 52,
                                  child: Center(
                                    child: Tooltip(
                                      message: '复制密钥',
                                      child: InkWell(
                                        onTap: () => _copySecret(entry),
                                        borderRadius: BorderRadius.circular(7),
                                        child: widget.store.vaultClassicStyle
                                            ? Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 4,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withAlpha(14),
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                ),
                                                child: const Text(
                                                  '复制',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              )
                                            : Container(
                                                width: 28,
                                                height: 28,
                                                alignment: Alignment.center,
                                                decoration: BoxDecoration(
                                                  color: Theme.of(context)
                                                      .colorScheme
                                                      .onSurface
                                                      .withAlpha(14),
                                                  borderRadius:
                                                      BorderRadius.circular(7),
                                                ),
                                                child: Icon(
                                                  Icons.content_copy_rounded,
                                                  size: 14.5,
                                                  color: muted,
                                                ),
                                              ),
                                      ),
                                    ),
                                  ),
                                ),
                                // 3. √ 选择（支持设置切换圆形绿色 / 原版方形深色）
                                SizedBox(
                                  width: 44,
                                  child: Center(
                                    child: InkWell(
                                      onTap: () => widget.store.toggleSecretUsed(
                                        bookId: widget.bookId,
                                        entryId: entry.id,
                                      ),
                                      customBorder: widget.store.vaultClassicStyle
                                          ? RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            )
                                          : const CircleBorder(),
                                      child: Container(
                                        width: 23,
                                        height: 23,
                                        decoration: BoxDecoration(
                                          color: entry.used
                                              ? (widget.store.vaultClassicStyle
                                                  ? Theme.of(context)
                                                      .colorScheme
                                                      .primary
                                                  : const Color(0xFF16A34A))
                                              : Colors.transparent,
                                          shape: widget.store.vaultClassicStyle
                                              ? BoxShape.rectangle
                                              : BoxShape.circle,
                                          borderRadius:
                                              widget.store.vaultClassicStyle
                                                  ? BorderRadius.circular(6)
                                                  : null,
                                          border: Border.all(
                                            color: entry.used
                                                ? (widget.store.vaultClassicStyle
                                                    ? Theme.of(context)
                                                        .colorScheme
                                                        .primary
                                                    : const Color(0xFF16A34A))
                                                : border,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: entry.used
                                            ? Icon(
                                                Icons.check_rounded,
                                                size: 15,
                                                color: widget.store.vaultClassicStyle
                                                    ? Theme.of(context)
                                                        .colorScheme
                                                        .onPrimary
                                                    : Colors.white,
                                              )
                                            : null,
                                      ),
                                    ),
                                  ),
                                ),
                                // 4. 勾选后面 ...（点击显示：放入时间、√选时间、更多操作）
                                SizedBox(
                                  width: 34,
                                  child: IconButton(
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 32,
                                    ),
                                    tooltip: '记录详情与操作',
                                    icon: Icon(
                                      Icons.more_horiz_rounded,
                                      size: 20,
                                      color: muted,
                                    ),
                                    onPressed: () => _openRowMoreMenu(entry),
                                  ),
                                ),
                              ],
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

class _VaultFilterChip extends StatelessWidget {
  const _VaultFilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    final border = Theme.of(context).dividerColor;
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? primary : surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: selected ? primary : border, width: 0.8),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected ? onPrimary : null,
          ),
        ),
      ),
    );
  }
}
