import 'package:flutter/material.dart';

/// 二次确认批量删除对话框
Future<bool> confirmBatchDeleteDialog(
  BuildContext context, {
  required int count,
  String unit = '条记录',
}) async {
  if (count <= 0) return false;
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('确认批量删除'),
      content: Text('确定删除已勾选的 $count $unit 吗？此操作不可撤销。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(ctx).colorScheme.error,
          ),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('删除'),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}

/// 统一底部多选操作栏：全选/取消全选 + 已选计数 + 复制 + 分享 + 删除 + 完成
class BatchSelectionBar extends StatelessWidget {
  const BatchSelectionBar({
    super.key,
    required this.selectedCount,
    required this.totalCount,
    required this.onToggleAll,
    required this.onCopy,
    required this.onShare,
    required this.onDelete,
    required this.onDone,
  });

  final int selectedCount;
  final int totalCount;
  final VoidCallback onToggleAll;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onDelete;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final allSelected = totalCount > 0 && selectedCount >= totalCount;
    final hasSelection = selectedCount > 0;
    final surface = Theme.of(context).colorScheme.surface;
    final border = Theme.of(context).dividerColor;
    final errorColor = Theme.of(context).colorScheme.error;

    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: surface,
          border: Border(top: BorderSide(color: border, width: 0.8)),
        ),
        child: Row(
          children: [
            TextButton(
              onPressed: totalCount > 0 ? onToggleAll : null,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 34),
              ),
              child: Text(allSelected ? '取消全选' : '全选'),
            ),
            Text(
              '$selectedCount/$totalCount',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurface.withAlpha(140),
              ),
            ),
            const Spacer(),
            IconButton(
              tooltip: '复制选中内容',
              onPressed: hasSelection ? onCopy : null,
              icon: const Icon(Icons.copy_all_outlined, size: 20),
            ),
            IconButton(
              tooltip: '导出分享选中内容',
              onPressed: hasSelection ? onShare : null,
              icon: const Icon(Icons.ios_share_outlined, size: 20),
            ),
            IconButton(
              tooltip: '删除选中内容',
              onPressed: hasSelection ? onDelete : null,
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 21,
                color: hasSelection ? errorColor : null,
              ),
            ),
            TextButton(
              onPressed: onDone,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: const Size(0, 34),
              ),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }
}
