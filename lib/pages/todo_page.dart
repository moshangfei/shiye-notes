import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/share_export_sheet.dart';
import 'settings_page.dart';

/// 待办清单页面：用于记录作业截止、考试提醒与日常事项
class TodoPage extends StatefulWidget {
  const TodoPage({super.key, required this.store});

  final NotebookStore store;

  @override
  State<TodoPage> createState() => _TodoPageState();
}

class _TodoPageState extends State<TodoPage> {
  final TextEditingController _inputCtrl = TextEditingController();
  final TextEditingController _dueCtrl = TextEditingController();
  bool _selecting = false;
  final Set<String> _selectedIds = {};

  @override
  void dispose() {
    _inputCtrl.dispose();
    _dueCtrl.dispose();
    super.dispose();
  }

  Future<void> _submitTodo() async {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty) {
      await _openAddTodoSheet();
      return;
    }
    await widget.store.addTodo(text, dueLabel: _dueCtrl.text.trim());
    _inputCtrl.clear();
    _dueCtrl.clear();
  }

  String _formatDateLabel(DateTime dt) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '明天';
    return '${dt.month}月${dt.day}日';
  }

  String _fridayLabel() {
    final now = DateTime.now();
    final delta = (DateTime.friday - now.weekday + 7) % 7;
    final fri = now.add(Duration(days: delta));
    return '${fri.month}月${fri.day}日(周五)';
  }

  Future<void> _openAddTodoSheet({String initialTitle = ''}) async {
    final titleCtrl = TextEditingController(text: initialTitle);
    String dueLabel = '';
    String reminderLabel = '';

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
                Theme.of(sheetCtx).colorScheme.onSurface.withAlpha(150);
            final duePresets = ['', '今天', '明天', _fridayLabel()];
            final isCustomDue =
                dueLabel.isNotEmpty && !duePresets.contains(dueLabel);
            final remPresets = ['', '今晚20:00', '明早08:00', '课前1小时'];
            final isCustomRem =
                reminderLabel.isNotEmpty && !remPresets.contains(reminderLabel);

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
                          color: Theme.of(sheetCtx).dividerColor,
                          borderRadius: BorderRadius.circular(99),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          '添加待办',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.of(sheetCtx).pop(),
                          child: const Text('取消'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '待办内容',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleCtrl,
                      autofocus: true,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        hintText: '如：提交高数第三章作业、背诵四级词汇',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '截止时间（点击即选）',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...duePresets.map((opt) {
                          return ChoiceChip(
                            label: Text(opt.isEmpty ? '无截止' : opt),
                            selected: dueLabel == opt,
                            onSelected: (_) =>
                                setSheetState(() => dueLabel = opt),
                          );
                        }),
                        ActionChip(
                          avatar: const Icon(
                            Icons.calendar_today_outlined,
                            size: 15,
                          ),
                          label: Text(isCustomDue ? dueLabel : '自选日期/时间'),
                          backgroundColor: isCustomDue
                              ? Theme.of(sheetCtx)
                                  .colorScheme
                                  .primaryContainer
                              : null,
                          onPressed: () async {
                            final now = DateTime.now();
                            final pickedDate = await showDatePicker(
                              context: sheetCtx,
                              initialDate: now,
                              firstDate: now.subtract(const Duration(days: 1)),
                              lastDate: now.add(const Duration(days: 365 * 2)),
                            );
                            if (pickedDate == null || !sheetCtx.mounted) return;
                            final pickedTime = await showTimePicker(
                              context: sheetCtx,
                              initialTime: const TimeOfDay(hour: 18, minute: 0),
                            );
                            final datePart = _formatDateLabel(pickedDate);
                            final formatted = pickedTime == null
                                ? datePart
                                : '$datePart ${pickedTime.hour.toString().padLeft(2, '0')}:${pickedTime.minute.toString().padLeft(2, '0')}';
                            setSheetState(() => dueLabel = formatted);
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      '提醒时间（点击即选）',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ...remPresets.map((opt) {
                          return ChoiceChip(
                            label: Text(opt.isEmpty ? '不提醒' : opt),
                            selected: reminderLabel == opt,
                            onSelected: (_) =>
                                setSheetState(() => reminderLabel = opt),
                          );
                        }),
                        ActionChip(
                          avatar: const Icon(Icons.access_time_rounded, size: 15),
                          label:
                              Text(isCustomRem ? reminderLabel : '自选时间'),
                          backgroundColor: isCustomRem
                              ? Theme.of(sheetCtx)
                                  .colorScheme
                                  .primaryContainer
                              : null,
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: sheetCtx,
                              initialTime: const TimeOfDay(hour: 20, minute: 0),
                            );
                            if (picked == null) return;
                            final hh = picked.hour.toString().padLeft(2, '0');
                            final mm = picked.minute.toString().padLeft(2, '0');
                            setSheetState(() => reminderLabel = '$hh:$mm');
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    FilledButton(
                      onPressed: () async {
                        final t = titleCtrl.text.trim();
                        if (t.isEmpty) return;
                        await widget.store.addTodo(
                          t,
                          dueLabel: dueLabel,
                          reminderLabel: reminderLabel,
                        );
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                      },
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      child: const Text('确认添加'),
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
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final todos = widget.store.todos;
        final pendingCount = todos.where((t) => !t.done).length;
        final border = Theme.of(context).dividerColor;
        final baseSurface = Theme.of(context).colorScheme.surface;
        final surface =
            widget.store.hasWallpaper ? baseSurface.withAlpha(224) : baseSurface;
        final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);

        return Scaffold(
          backgroundColor: widget.store.hasWallpaper ? Colors.transparent : null,
          appBar: AppBar(
            backgroundColor: widget.store.hasWallpaper ? Colors.transparent : null,
            titleSpacing: 16,
            title: Row(
              children: [
                const Text(
                  '待办清单',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 8),
                Text(
                  '$pendingCount 项未完成',
                  style: TextStyle(fontSize: 12.5, color: muted),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '分享待办 (Word/Excel/PPT)',
                icon: const Icon(Icons.ios_share_outlined, size: 20),
                onPressed: () => showShareExportSheet(
                  context,
                  OfficeExportService.fromTodos(todos),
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
                tooltip: '设置',
                icon: const Icon(Icons.settings_outlined, size: 21),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => SettingsPage(store: widget.store),
                    ),
                  );
                },
              ),
              const SizedBox(width: 4),
            ],
          ),
          bottomNavigationBar: _selecting
              ? BatchSelectionBar(
                  selectedCount: _selectedIds.length,
                  totalCount: todos.length,
                  onToggleAll: () {
                    setState(() {
                      if (_selectedIds.length >= todos.length) {
                        _selectedIds.clear();
                      } else {
                        _selectedIds
                          ..clear()
                          ..addAll(todos.map((t) => t.id));
                      }
                    });
                  },
                  onCopy: () async {
                    final spec = OfficeExportService.fromTodos(
                      todos,
                      selectedIds: Set<String>.from(_selectedIds),
                    );
                    await Clipboard.setData(ClipboardData(text: spec.plainText));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('已复制 ${_selectedIds.length} 项待办')),
                      );
                    }
                  },
                  onShare: () => showShareExportSheet(
                    context,
                    OfficeExportService.fromTodos(
                      todos,
                      selectedIds: Set<String>.from(_selectedIds),
                    ),
                  ),
                  onDelete: () async {
                    final ok = await confirmBatchDeleteDialog(
                      context,
                      count: _selectedIds.length,
                      unit: '项待办',
                    );
                    if (!ok) return;
                    await widget.store.deleteTodosBatch(
                      Set<String>.from(_selectedIds),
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
              // 顶部快速输入区
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: border, width: 0.8),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputCtrl,
                          textInputAction: TextInputAction.done,
                          onSubmitted: (_) => _submitTodo(),
                          decoration: const InputDecoration(
                            hintText: '输入待办，右侧图标可选时间…',
                            filled: false,
                            contentPadding: EdgeInsets.symmetric(horizontal: 6),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: '设置截止与提醒时间',
                        icon: Icon(
                          Icons.schedule_rounded,
                          size: 20,
                          color: muted,
                        ),
                        onPressed: () {
                          final prefill = _inputCtrl.text.trim();
                          _inputCtrl.clear();
                          _openAddTodoSheet(initialTitle: prefill);
                        },
                      ),
                      const SizedBox(width: 4),
                      FilledButton(
                        onPressed: _submitTodo,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(54, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: const Text('添加'),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: todos.isEmpty
                    ? Center(
                        child: Text(
                          '暂无待办事项',
                          style: TextStyle(fontSize: 14, color: muted),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        itemCount: todos.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final item = todos[index];
                          return Dismissible(
                            key: ValueKey(item.id),
                            direction: DismissDirection.endToStart,
                            onDismissed: (_) => widget.store.deleteTodo(item.id),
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
                            child: Material(
                              color: surface,
                              borderRadius: BorderRadius.circular(12),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: _selecting
                                    ? () => setState(() {
                                          if (_selectedIds.contains(item.id)) {
                                            _selectedIds.remove(item.id);
                                          } else {
                                            _selectedIds.add(item.id);
                                          }
                                        })
                                    : () => widget.store.toggleTodo(item.id),
                                onLongPress: _selecting
                                    ? null
                                    : () => setState(() {
                                          _selecting = true;
                                          _selectedIds
                                            ..clear()
                                            ..add(item.id);
                                        }),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: border,
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      if (_selecting)
                                        Checkbox(
                                          value: _selectedIds.contains(item.id),
                                          visualDensity: VisualDensity.compact,
                                          onChanged: (_) => setState(() {
                                            if (_selectedIds.contains(item.id)) {
                                              _selectedIds.remove(item.id);
                                            } else {
                                              _selectedIds.add(item.id);
                                            }
                                          }),
                                        )
                                      else
                                        Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: item.done
                                              ? const Color(0xFF16A34A)
                                              : Colors.transparent,
                                          border: Border.all(
                                            color: item.done
                                                ? const Color(0xFF16A34A)
                                                : border,
                                            width: 1.5,
                                          ),
                                        ),
                                        child: item.done
                                            ? const Icon(
                                                Icons.check_rounded,
                                                size: 14,
                                                color: Colors.white,
                                              )
                                            : null,
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Text(
                                          item.title,
                                          style: TextStyle(
                                            fontSize: 14.5,
                                            color: item.done ? muted : null,
                                            decoration: item.done
                                                ? TextDecoration.lineThrough
                                                : null,
                                          ),
                                        ),
                                      ),
                                      if (item.reminderLabel.isNotEmpty) ...[
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 7,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .secondary
                                                .withAlpha(18),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '🔔 ${item.reminderLabel}',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .secondary,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      if (item.dueLabel.isNotEmpty)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                                .withAlpha(14),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            item.dueLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: muted,
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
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
