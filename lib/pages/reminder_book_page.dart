import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/notebook.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/notebook_form_sheet.dart';
import '../widgets/share_export_sheet.dart';

enum _ReminderFilter { all, pending, done }

/// 生活提醒本详情页：软件每日签到、定期生活事项打卡、连续天数统计
class ReminderBookPage extends StatefulWidget {
  const ReminderBookPage({
    super.key,
    required this.store,
    required this.bookId,
  });

  final NotebookStore store;
  final String bookId;

  @override
  State<ReminderBookPage> createState() => _ReminderBookPageState();
}

class _ReminderBookPageState extends State<ReminderBookPage> {
  _ReminderFilter _filter = _ReminderFilter.all;
  bool _selecting = false;
  final Set<String> _selectedIds = {};

  Future<void> _openReminderForm({ReminderEntry? initial}) async {
    final titleCtrl = TextEditingController(text: initial?.title ?? '');
    final noteCtrl = TextEditingController(text: initial?.note ?? '');
    ReminderCycle cycle = initial?.cycle ?? ReminderCycle.daily;
    String remindTime = initial?.remindTime ?? '09:00';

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
                    Text(
                      initial == null ? '添加生活提醒 / 软件签到' : '编辑提醒',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      autofocus: initial == null,
                      decoration: const InputDecoration(
                        labelText: '提醒内容',
                        hintText: '如：B站签到、京东领京豆、交水电费',
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      '重复周期',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: ReminderCycle.values.map((c) {
                        return ChoiceChip(
                          label: Text(c.label),
                          selected: cycle == c,
                          onSelected: (_) => setSheetState(() => cycle = c),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 10),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('提醒时间', style: TextStyle(fontSize: 14)),
                      trailing: TextButton(
                        onPressed: () async {
                          final parts = remindTime.split(':');
                          final picked = await showTimePicker(
                            context: sheetCtx,
                            initialTime: TimeOfDay(
                              hour: int.tryParse(parts[0]) ?? 9,
                              minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0,
                            ),
                          );
                          if (picked != null) {
                            setSheetState(() {
                              remindTime =
                                  '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                            });
                          }
                        },
                        child: Text(remindTime.isEmpty ? '选择时间' : remindTime),
                      ),
                    ),
                    TextField(
                      controller: noteCtrl,
                      decoration: const InputDecoration(
                        labelText: '备注（可选）',
                        hintText: '如：打开我的页面领硬币',
                      ),
                    ),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () async {
                        final title = titleCtrl.text.trim();
                        if (title.isEmpty) return;
                        if (initial == null) {
                          await widget.store.addReminderEntry(
                            bookId: widget.bookId,
                            title: title,
                            cycle: cycle,
                            remindTime: remindTime,
                            note: noteCtrl.text.trim(),
                          );
                        } else {
                          await widget.store.updateReminderEntry(
                            bookId: widget.bookId,
                            entryId: initial.id,
                            title: title,
                            cycle: cycle,
                            remindTime: remindTime,
                            note: noteCtrl.text.trim(),
                          );
                        }
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: Text(initial == null ? '添加提醒' : '保存修改'),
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
    noteCtrl.dispose();
  }

  void _openEntryActions(ReminderEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(sheetCtx).dividerColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    entry.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('修改提醒与时间'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openReminderForm(initial: entry);
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  '删除提醒',
                  style: TextStyle(
                    color: Theme.of(sheetCtx).colorScheme.error,
                  ),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await widget.store.deleteReminderEntry(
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
            body: const Center(child: Text('该提醒本已被删除')),
          );
        }

        final allEntries = book.reminderEntries;
        final doneCount =
            allEntries.where((e) => e.isDoneForCurrentPeriod()).length;
        final pendingCount = allEntries.length - doneCount;

        final entries = allEntries.where((e) {
          final isDone = e.isDoneForCurrentPeriod();
          return switch (_filter) {
            _ReminderFilter.all => true,
            _ReminderFilter.pending => !isDone,
            _ReminderFilter.done => isDone,
          };
        }).toList();

        final border = Theme.of(context).dividerColor;
        final surface = Theme.of(context).colorScheme.surface;
        final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);
        final primary = Theme.of(context).colorScheme.primary;
        final onPrimary = Theme.of(context).colorScheme.onPrimary;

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
                  tooltip: '添加提醒',
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: () => _openReminderForm(),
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
                tooltip: '编辑提醒本',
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
                        SnackBar(content: Text('已复制 ${_selectedIds.length} 项提醒')),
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
                      unit: '项提醒',
                    );
                    if (!ok) return;
                    await widget.store.deleteRemindersBatch(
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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                child: Row(
                  children: [
                    _FilterTab(
                      label: '全部 (${allEntries.length})',
                      selected: _filter == _ReminderFilter.all,
                      onTap: () => setState(() => _filter = _ReminderFilter.all),
                    ),
                    const SizedBox(width: 8),
                    _FilterTab(
                      label: '待打卡 ($pendingCount)',
                      selected: _filter == _ReminderFilter.pending,
                      onTap: () =>
                          setState(() => _filter = _ReminderFilter.pending),
                    ),
                    const SizedBox(width: 8),
                    _FilterTab(
                      label: '已完成 ($doneCount)',
                      selected: _filter == _ReminderFilter.done,
                      onTap: () => setState(() => _filter = _ReminderFilter.done),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: entries.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '暂无提醒',
                              style: TextStyle(fontSize: 13.5, color: muted),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: () => _openReminderForm(),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('添加签到或生活提醒'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
                        itemCount: entries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          final isDone = entry.isDoneForCurrentPeriod();

                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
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
                            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: border, width: 0.8),
                            ),
                            child: Row(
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
                                      Text(
                                        entry.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w600,
                                          color: isDone ? muted : null,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        [
                                          entry.scheduleLabel,
                                          if (entry.streak > 0)
                                            '已连续 ${entry.streak} 次',
                                          if (entry.note.isNotEmpty) entry.note,
                                        ].join(' · '),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InkWell(
                                  onTap: () => widget.store.toggleReminderCheckIn(
                                    bookId: book.id,
                                    entryId: entry.id,
                                  ),
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 11,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: isDone
                                          ? Theme.of(context)
                                              .colorScheme
                                              .onSurface
                                              .withAlpha(14)
                                          : primary,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      isDone ? '✓ 已签' : '签到',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        color: isDone ? muted : onPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                                IconButton(
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: Icon(
                                    Icons.more_horiz_rounded,
                                    size: 19,
                                    color: muted,
                                  ),
                                  onPressed: () => _openEntryActions(entry),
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

class _FilterTab extends StatelessWidget {
  const _FilterTab({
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
