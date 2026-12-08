import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/notebook.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/notebook_form_sheet.dart';
import '../widgets/share_export_sheet.dart';

/// 记账本详情页：收支汇总 + 流水列表 + 记一笔弹窗
class LedgerDetailPage extends StatefulWidget {
  const LedgerDetailPage({
    super.key,
    required this.store,
    required this.bookId,
  });

  final NotebookStore store;
  final String bookId;

  @override
  State<LedgerDetailPage> createState() => _LedgerDetailPageState();
}

class _LedgerDetailPageState extends State<LedgerDetailPage> {
  static const List<String> _expenseCategories = ['餐饮', '交通', '购物', '日用', '学习', '其他'];
  static const List<String> _incomeCategories = ['兼职', '工资', '生活费', '报销', '其他'];
  bool _selecting = false;
  final Set<String> _selectedIds = {};

  Future<void> _openAddEntrySheet() async {
    final amountCtrl = TextEditingController();
    final remarkCtrl = TextEditingController();
    bool isExpense = true;
    String category = _expenseCategories.first;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final bottomInset = MediaQuery.of(ctx).viewInsets.bottom;
            final categories = isExpense ? _expenseCategories : _incomeCategories;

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
                          color: Theme.of(ctx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '记一笔',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        SegmentedButton<bool>(
                          segments: const [
                            ButtonSegment(value: true, label: Text('支出')),
                            ButtonSegment(value: false, label: Text('收入')),
                          ],
                          selected: {isExpense},
                          onSelectionChanged: (set) {
                            setSheetState(() {
                              isExpense = set.first;
                              category = isExpense
                                  ? _expenseCategories.first
                                  : _incomeCategories.first;
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: amountCtrl,
                      autofocus: true,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(
                        labelText: '金额（元）',
                        prefixText: '¥ ',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: categories.map((cat) {
                        final selected = cat == category;
                        return ChoiceChip(
                          label: Text(cat),
                          selected: selected,
                          onSelected: (_) => setSheetState(() => category = cat),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: remarkCtrl,
                      decoration: const InputDecoration(
                        labelText: '备注（可选）',
                        hintText: '如：食堂午饭、买书',
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () async {
                        final amount = double.tryParse(amountCtrl.text.trim());
                        if (amount == null || amount <= 0) return;

                        await widget.store.addLedgerEntry(
                          bookId: widget.bookId,
                          amount: amount,
                          isExpense: isExpense,
                          category: category,
                          remark: remarkCtrl.text.trim(),
                        );
                        if (ctx.mounted) Navigator.of(ctx).pop();
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('保存'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    amountCtrl.dispose();
    remarkCtrl.dispose();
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
            body: const Center(child: Text('该记账本已被删除')),
          );
        }

        double totalExpense = 0;
        double totalIncome = 0;
        for (final entry in book.ledgerEntries) {
          if (entry.isExpense) {
            totalExpense += entry.amount;
          } else {
            totalIncome += entry.amount;
          }
        }
        final balance = totalIncome - totalExpense;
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
                  tooltip: '记一笔',
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: _openAddEntrySheet,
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
                tooltip: '编辑记账本',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _editBookMeta(book),
              ),
            ],
          ),
          bottomNavigationBar: _selecting
              ? BatchSelectionBar(
                  selectedCount: _selectedIds.length,
                  totalCount: book.ledgerEntries.length,
                  onToggleAll: () {
                    setState(() {
                      if (_selectedIds.length >= book.ledgerEntries.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(book.ledgerEntries.map((e) => e.id));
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
                        SnackBar(content: Text('已复制 ${_selectedIds.length} 笔流水')),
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
                      unit: '笔流水',
                    );
                    if (!ok) return;
                    await widget.store.deleteLedgerBatch(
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
              // 顶部汇总卡片
              Container(
                margin: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: border, width: 0.8),
                ),
                child: Row(
                  children: [
                    _SummaryCell(
                      label: '总支出',
                      value: '¥${totalExpense.toStringAsFixed(2)}',
                    ),
                    _SummaryCell(
                      label: '总收入',
                      value: '¥${totalIncome.toStringAsFixed(2)}',
                    ),
                    _SummaryCell(
                      label: '结余',
                      value: '¥${balance.toStringAsFixed(2)}',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: book.ledgerEntries.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '还没有收支记录',
                              style: TextStyle(fontSize: 13.5, color: muted),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _openAddEntrySheet,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('记一笔'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: book.ledgerEntries.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final entry = book.ledgerEntries[index];
                          return Dismissible(
                            key: ValueKey(entry.id),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => widget.store.deleteLedgerEntry(
                              bookId: book.id,
                              entryId: entry.id,
                            ),
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding: const EdgeInsets.only(right: 18),
                              decoration: BoxDecoration(
                                color: Theme.of(context)
                                    .colorScheme
                                    .error
                                    .withAlpha(28),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.delete_outline_rounded,
                                color: Theme.of(context).colorScheme.error,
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
                                horizontal: 14,
                                vertical: 12,
                              ),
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
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurface
                                          .withAlpha(14),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      entry.category,
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          entry.remark.isNotEmpty
                                              ? entry.remark
                                              : entry.category,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                        Text(
                                          formatRelativeTime(entry.createdAt),
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: muted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${entry.isExpense ? '-' : '+'}¥${entry.amount.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: entry.isExpense
                                          ? null
                                          : const Color(0xFF16A34A),
                                    ),
                                  ),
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

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: TextStyle(fontSize: 11.5, color: muted)),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}
