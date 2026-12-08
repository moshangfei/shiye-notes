import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/notebook.dart';
import '../services/notebook_store.dart';
import '../services/office_export_service.dart';
import '../widgets/batch_selection_bar.dart';
import '../widgets/notebook_form_sheet.dart';
import '../widgets/share_export_sheet.dart';

/// 账号本详情页：
/// 第一行：软件名称 / 网址（+ 加账号按钮，支持同一软件下多开多行账号密码）
/// 第二行起：每条账号与密码并列一行（脱敏展示，各自配复制按钮，末尾 ... 菜单含更新账号/更新密码/删除）
class AccountBookPage extends StatefulWidget {
  const AccountBookPage({
    super.key,
    required this.store,
    required this.bookId,
  });

  final NotebookStore store;
  final String bookId;

  @override
  State<AccountBookPage> createState() => _AccountBookPageState();
}

class _AccountBookPageState extends State<AccountBookPage> {
  bool _searching = false;
  bool _selecting = false;
  final Set<String> _selectedCredIds = {};
  String _query = '';
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('已复制$label'),
          duration: const Duration(seconds: 1),
        ),
      );
  }

  /// 添加新的软件/网址分组 + 首条账号密码
  Future<void> _openAddGroupSheet() async {
    final platformCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();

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
                  '添加软件 / 网站账号',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: platformCtrl,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '软件或平台名称',
                    hintText: '如：GitHub、微信、教务系统',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: urlCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '网址（可选）',
                    hintText: '如：github.com',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: userCtrl,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '账号',
                    hintText: '用户名 / 邮箱 / 手机号',
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(
                    labelText: '密码',
                    hintText: '输入对应密码',
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (platformCtrl.text.trim().isEmpty ||
                        userCtrl.text.trim().isEmpty ||
                        passCtrl.text.trim().isEmpty) {
                      return;
                    }
                    await widget.store.addAccountGroup(
                      bookId: widget.bookId,
                      platform: platformCtrl.text,
                      siteUrl: urlCtrl.text,
                      username: userCtrl.text,
                      password: passCtrl.text,
                    );
                    if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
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

    platformCtrl.dispose();
    urlCtrl.dispose();
    userCtrl.dispose();
    passCtrl.dispose();
  }

  /// 给同一个软件/网址多开一行账号和密码
  Future<void> _openAddCredentialToGroupSheet(AccountGroup group) async {
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();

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
                Text(
                  '为「${group.platform}」添加账号',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: userCtrl,
                  autofocus: true,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(labelText: '账号'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passCtrl,
                  textInputAction: TextInputAction.done,
                  decoration: const InputDecoration(labelText: '密码'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () async {
                    if (userCtrl.text.trim().isEmpty ||
                        passCtrl.text.trim().isEmpty) {
                      return;
                    }
                    await widget.store.addCredentialToGroup(
                      bookId: widget.bookId,
                      groupId: group.id,
                      username: userCtrl.text,
                      password: passCtrl.text,
                    );
                    if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                  },
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: const Text('添加一行'),
                ),
              ],
            ),
          ),
        );
      },
    );

    userCtrl.dispose();
    passCtrl.dispose();
  }

  /// 点击每一行后面的 ... ：三个选项（更新账号、更新密码、删除）
  void _openCredentialMoreSheet(
    AccountGroup group,
    AccountCredential cred,
  ) {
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
                    group.headerText,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.person_outline_rounded),
                title: const Text('更新账号'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openSingleFieldUpdateDialog(
                    title: '更新账号',
                    label: '新账号',
                    initialValue: cred.username,
                    onSave: (val) => widget.store.updateAccountCredential(
                      bookId: widget.bookId,
                      groupId: group.id,
                      credentialId: cred.id,
                      username: val,
                    ),
                  );
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline_rounded),
                title: const Text('更新密码'),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  _openSingleFieldUpdateDialog(
                    title: '更新密码',
                    label: '新密码',
                    initialValue: cred.password,
                    onSave: (val) => widget.store.updateAccountCredential(
                      bookId: widget.bookId,
                      groupId: group.id,
                      credentialId: cred.id,
                      password: val,
                    ),
                  );
                },
              ),
              ListTile(
                leading: Icon(
                  Icons.delete_outline_rounded,
                  color: Theme.of(sheetCtx).colorScheme.error,
                ),
                title: Text(
                  '删除',
                  style: TextStyle(
                    color: Theme.of(sheetCtx).colorScheme.error,
                  ),
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await widget.store.deleteAccountCredential(
                    bookId: widget.bookId,
                    groupId: group.id,
                    credentialId: cred.id,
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

  Future<void> _openSingleFieldUpdateDialog({
    required String title,
    required String label,
    required String initialValue,
    required Future<void> Function(String) onSave,
  }) async {
    final ctrl = TextEditingController(text: initialValue);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: InputDecoration(labelText: label),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () async {
              final next = ctrl.text.trim();
              if (next.isEmpty) return;
              await onSave(next);
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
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
            body: const Center(child: Text('该账号本已被删除')),
          );
        }

        final q = _query.trim().toLowerCase();
        final groups = q.isEmpty
            ? book.accountGroups
            : book.accountGroups
                .where(
                  (g) =>
                      g.platform.toLowerCase().contains(q) ||
                      g.siteUrl.toLowerCase().contains(q),
                )
                .toList();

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
                  tooltip: '添加软件账号',
                  icon: const Icon(Icons.add_rounded, size: 22),
                  onPressed: _openAddGroupSheet,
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
                  _selectedCredIds.clear();
                }),
              ),
              IconButton(
                tooltip: '搜索软件或网址',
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
              IconButton(
                tooltip: '编辑账号本',
                icon: const Icon(Icons.tune_rounded),
                onPressed: () => _editBookMeta(book),
              ),
            ],
          ),
          bottomNavigationBar: _selecting
              ? BatchSelectionBar(
                  selectedCount: _selectedCredIds.length,
                  totalCount: groups.fold<int>(
                    0,
                    (sum, g) => sum + g.credentials.length,
                  ),
                  onToggleAll: () {
                    final allIds = groups
                        .expand((g) => g.credentials.map((c) => c.id))
                        .toList();
                    setState(() {
                      if (_selectedCredIds.length >= allIds.length) {
                        _selectedCredIds.clear();
                      } else {
                        _selectedCredIds
                          ..clear()
                          ..addAll(allIds);
                      }
                    });
                  },
                  onCopy: () async {
                    final spec = OfficeExportService.fromNotebook(
                      book,
                      selectedIds: Set<String>.from(_selectedCredIds),
                    );
                    await Clipboard.setData(ClipboardData(text: spec.plainText));
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('已复制 ${_selectedCredIds.length} 条账号'),
                        ),
                      );
                    }
                  },
                  onShare: () => showShareExportSheet(
                    context,
                    OfficeExportService.fromNotebook(
                      book,
                      selectedIds: Set<String>.from(_selectedCredIds),
                    ),
                  ),
                  onDelete: () async {
                    final ok = await confirmBatchDeleteDialog(
                      context,
                      count: _selectedCredIds.length,
                      unit: '条账号',
                    );
                    if (!ok) return;
                    await widget.store.deleteAccountCredentialsBatch(
                      bookId: book.id,
                      credentialIds: Set<String>.from(_selectedCredIds),
                    );
                    if (mounted) {
                      setState(() {
                        _selectedCredIds.clear();
                        _selecting = false;
                      });
                    }
                  },
                  onDone: () => setState(() {
                    _selecting = false;
                    _selectedCredIds.clear();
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
                    onChanged: (v) => setState(() => _query = v),
                    decoration: const InputDecoration(
                      hintText: '搜索软件名或网址…',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                    ),
                  ),
                ),
              Expanded(
                child: groups.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              q.isEmpty ? '暂无账号记录' : '没有匹配的软件或网址',
                              style: TextStyle(fontSize: 13.5, color: muted),
                            ),
                            if (q.isEmpty) ...[
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                onPressed: _openAddGroupSheet,
                                icon: const Icon(Icons.add_rounded, size: 18),
                                label: const Text('添加软件账号'),
                              ),
                            ],
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(14, 6, 14, 24),
                        itemCount: groups.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final group = groups[index];
                          return Container(
                            decoration: BoxDecoration(
                              color: surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: border, width: 0.8),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // 第一行：软件名称 / 网址 + 多开账号按钮
                                Container(
                                  padding: const EdgeInsets.fromLTRB(
                                    12,
                                    9,
                                    8,
                                    9,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurface
                                        .withAlpha(8),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(11),
                                    ),
                                    border: Border(
                                      bottom: BorderSide(
                                        color: border,
                                        width: 0.8,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          group.headerText,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: _selecting
                                            ? () {
                                                final ids = group.credentials
                                                    .map((c) => c.id)
                                                    .toList();
                                                final allIn = ids.isNotEmpty &&
                                                    ids.every(
                                                      _selectedCredIds.contains,
                                                    );
                                                setState(() {
                                                  if (allIn) {
                                                    _selectedCredIds.removeAll(ids);
                                                  } else {
                                                    _selectedCredIds.addAll(ids);
                                                  }
                                                });
                                              }
                                            : () =>
                                                _openAddCredentialToGroupSheet(
                                                  group,
                                                ),
                                        borderRadius: BorderRadius.circular(6),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          child: Text(
                                            _selecting ? '全选本组' : '+ 加账号',
                                            style: TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .secondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // 第二行及多开行：账号 + 复制 | 密码 + 复制 | ...
                                ...List.generate(group.credentials.length, (cIdx) {
                                  final cred = group.credentials[cIdx];
                                  final isLast =
                                      cIdx == group.credentials.length - 1;
                                  return InkWell(
                                    onTap: _selecting
                                        ? () => setState(() {
                                              if (_selectedCredIds
                                                  .contains(cred.id)) {
                                                _selectedCredIds.remove(cred.id);
                                              } else {
                                                _selectedCredIds.add(cred.id);
                                              }
                                            })
                                        : null,
                                    onLongPress: _selecting
                                        ? null
                                        : () => setState(() {
                                              _selecting = true;
                                              _selectedCredIds
                                                ..clear()
                                                ..add(cred.id);
                                            }),
                                    child: Container(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      10,
                                      4,
                                      10,
                                    ),
                                    decoration: BoxDecoration(
                                      border: isLast
                                          ? null
                                          : Border(
                                              bottom: BorderSide(
                                                color: border,
                                                width: 0.7,
                                              ),
                                            ),
                                    ),
                                    child: Row(
                                      children: [
                                        if (_selecting)
                                          Checkbox(
                                            value: _selectedCredIds
                                                .contains(cred.id),
                                            visualDensity: VisualDensity.compact,
                                            onChanged: (_) => setState(() {
                                              if (_selectedCredIds
                                                  .contains(cred.id)) {
                                                _selectedCredIds.remove(cred.id);
                                              } else {
                                                _selectedCredIds.add(cred.id);
                                              }
                                            }),
                                          ),
                                        // 账号列 + 复制按钮
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  cred.maskedUsername,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              _MiniCopyChip(
                                                onTap: () => _copyText(
                                                  cred.username,
                                                  '账号',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Container(
                                          width: 1,
                                          height: 16,
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          color: border,
                                        ),
                                        // 密码列 + 复制按钮
                                        Expanded(
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  cred.maskedPassword,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontFamily: 'monospace',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              _MiniCopyChip(
                                                onTap: () => _copyText(
                                                  cred.password,
                                                  '密码',
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        // 密码后面 ... （更新账号 / 更新密码 / 删除）
                                        IconButton(
                                          padding: EdgeInsets.zero,
                                          constraints: const BoxConstraints(
                                            minWidth: 30,
                                            minHeight: 30,
                                          ),
                                          tooltip: '账号操作',
                                          icon: Icon(
                                            Icons.more_horiz_rounded,
                                            size: 19,
                                            color: muted,
                                          ),
                                          onPressed: () =>
                                              _openCredentialMoreSheet(
                                            group,
                                            cred,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  );
                                }),
                              ],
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

class _MiniCopyChip extends StatelessWidget {
  const _MiniCopyChip({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(150);

    return Tooltip(
      message: '复制',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          width: 26,
          height: 26,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.onSurface.withAlpha(14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Icon(
            Icons.content_copy_rounded,
            size: 13.5,
            color: muted,
          ),
        ),
      ),
    );
  }
}
