import 'package:flutter/material.dart';

import '../models/notebook.dart';
import '../services/notebook_store.dart';
import '../widgets/book_cover_tile.dart';
import '../widgets/notebook_form_sheet.dart';
import 'account_book_page.dart';
import 'ledger_detail_page.dart';
import 'notebook_detail_page.dart';
import 'reminder_book_page.dart';
import 'vault_detail_page.dart';
import 'vocab_book_page.dart';

/// 首页书架：3 列紧凑书架排布（网格末尾提供新建入口）
class BookshelfPage extends StatefulWidget {
  const BookshelfPage({super.key, required this.store});

  final NotebookStore store;

  @override
  State<BookshelfPage> createState() => _BookshelfPageState();
}

class _BookshelfPageState extends State<BookshelfPage> {
  bool _showSearch = false;
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _handleCreateNotebook() async {
    final result = await showNotebookFormSheet(context);
    if (result == null) return;
    await widget.store.createNotebook(
      type: result.type,
      title: result.title,
      tag: result.tag,
      desc: result.desc,
      coverTheme: result.coverTheme,
    );
  }

  Future<void> _handleEditNotebook(Notebook book) async {
    final result = await showNotebookFormSheet(
      context,
      initial: book,
      onDelete: () => _confirmDeleteNotebook(book),
    );
    if (result == null) return;
    await widget.store.updateNotebook(
      bookId: book.id,
      title: result.title,
      tag: result.tag,
      desc: result.desc,
      coverTheme: result.coverTheme,
    );
  }

  Future<void> _confirmDeleteNotebook(Notebook book) async {
    bool acknowledged = false;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('确认删除本子'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('将永久删除「${book.title}」及其全部内容，删除后无法恢复。'),
              const SizedBox(height: 12),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: acknowledged,
                title: const Text(
                  '我已知晓删除后无法找回',
                  style: TextStyle(fontSize: 13),
                ),
                onChanged: (v) =>
                    setDialogState(() => acknowledged = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: acknowledged
                  ? () => Navigator.of(context).pop(true)
                  : null,
              style: TextButton.styleFrom(
                foregroundColor: Theme.of(context).colorScheme.error,
              ),
              child: const Text('彻底删除'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true) {
      await widget.store.deleteNotebook(book.id);
    }
  }

  void _openBookActions(Notebook book) {
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(sheetContext).dividerColor,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    book.title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              ListTile(
                leading: Icon(
                  book.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded,
                ),
                title: Text(book.pinned ? '取消置顶' : '置顶本子'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  widget.store.togglePin(book.id);
                },
              ),
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('编辑名称与封面'),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _handleEditNotebook(book);
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _openNotebook(Notebook book) {
    final Widget page = switch (book.type) {
      NotebookType.note => NotebookDetailPage(
          store: widget.store,
          bookId: book.id,
        ),
      NotebookType.ledger => LedgerDetailPage(
          store: widget.store,
          bookId: book.id,
        ),
      NotebookType.vault => VaultDetailPage(
          store: widget.store,
          bookId: book.id,
        ),
      NotebookType.account => AccountBookPage(
          store: widget.store,
          bookId: book.id,
        ),
      NotebookType.reminder => ReminderBookPage(
          store: widget.store,
          bookId: book.id,
        ),
      NotebookType.vocab => VocabBookPage(
          store: widget.store,
          bookId: book.id,
        ),
    };
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final books = widget.store.visibleNotebooks;
        final showAddSlot =
            widget.store.filter == ShelfFilter.all &&
            widget.store.searchQuery.trim().isEmpty;

        return Scaffold(
          backgroundColor: widget.store.hasWallpaper ? Colors.transparent : null,
          appBar: AppBar(
            backgroundColor: widget.store.hasWallpaper ? Colors.transparent : null,
            titleSpacing: 16,
            title: Row(
              children: [
                const Text(
                  '我的书架',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${widget.store.totalCount}',
                  style: TextStyle(
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface.withAlpha(120),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: '搜索',
                icon: Icon(
                  _showSearch ? Icons.close_rounded : Icons.search_rounded,
                ),
                onPressed: () {
                  setState(() {
                    _showSearch = !_showSearch;
                    if (!_showSearch) {
                      _searchCtrl.clear();
                      widget.store.setSearchQuery('');
                    }
                  });
                },
              ),
              IconButton(
                tooltip: widget.store.isDarkMode ? '浅色模式' : '深色模式',
                icon: Icon(
                  widget.store.isDarkMode
                      ? Icons.light_mode_outlined
                      : Icons.dark_mode_outlined,
                ),
                onPressed: widget.store.toggleDarkMode,
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: Column(
            children: [
              if (_showSearch)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
                  child: TextField(
                    controller: _searchCtrl,
                    autofocus: true,
                    onChanged: widget.store.setSearchQuery,
                    decoration: InputDecoration(
                      hintText: '搜索记事本或内容',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                widget.store.setSearchQuery('');
                              },
                            )
                          : null,
                    ),
                  ),
                ),
              _ShelfFilterBar(store: widget.store),
              Expanded(
                child: !widget.store.loaded
                    ? const Center(child: CircularProgressIndicator())
                    : books.isEmpty && !showAddSlot
                        ? _EmptyShelfView(
                            isPinnedFilter:
                                widget.store.filter == ShelfFilter.pinned &&
                                widget.store.searchQuery.trim().isEmpty,
                          )
                        : GridView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 28),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 18,
                              crossAxisSpacing: 14,
                              childAspectRatio: 0.56,
                            ),
                            itemCount: books.length + (showAddSlot ? 1 : 0),
                            itemBuilder: (context, index) {
                              if (index < books.length) {
                                final book = books[index];
                                return BookShelfTile(
                                  notebook: book,
                                  onTap: () => _openNotebook(book),
                                  onLongPress: () => _openBookActions(book),
                                );
                              }
                              return AddNotebookTile(
                                onTap: _handleCreateNotebook,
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

class _ShelfFilterBar extends StatelessWidget {
  const _ShelfFilterBar({required this.store});

  final NotebookStore store;

  @override
  Widget build(BuildContext context) {
    final surfaceSubtle =
        Theme.of(context).colorScheme.onSurface.withAlpha(15);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 12, 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: surfaceSubtle,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _FilterChipTab(
                  label: '全部',
                  selected: store.filter == ShelfFilter.all,
                  onTap: () => store.setFilter(ShelfFilter.all),
                ),
                _FilterChipTab(
                  label: '置顶',
                  selected: store.filter == ShelfFilter.pinned,
                  onTap: () => store.setFilter(ShelfFilter.pinned),
                ),
              ],
            ),
          ),
          const Spacer(),
          PopupMenuButton<ShelfSort>(
            initialValue: store.sort,
            onSelected: store.setSort,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: ShelfSort.updated,
                child: Text('最近更新'),
              ),
              PopupMenuItem(
                value: ShelfSort.created,
                child: Text('创建时间'),
              ),
              PopupMenuItem(
                value: ShelfSort.title,
                child: Text('名称排序'),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    switch (store.sort) {
                      ShelfSort.updated => '最近更新',
                      ShelfSort.created => '创建时间',
                      ShelfSort.title => '名称排序',
                    },
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context)
                          .colorScheme
                          .onSurface
                          .withAlpha(150),
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    Icons.expand_more_rounded,
                    size: 16,
                    color:
                        Theme.of(context).colorScheme.onSurface.withAlpha(150),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipTab extends StatelessWidget {
  const _FilterChipTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: selected ? Theme.of(context).colorScheme.surface : null,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            color: selected
                ? Theme.of(context).colorScheme.onSurface
                : Theme.of(context).colorScheme.onSurface.withAlpha(150),
          ),
        ),
      ),
    );
  }
}

class _EmptyShelfView extends StatelessWidget {
  const _EmptyShelfView({required this.isPinnedFilter});

  final bool isPinnedFilter;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.menu_book_outlined, size: 38, color: muted),
          const SizedBox(height: 10),
          Text(
            isPinnedFilter ? '还没有置顶的本子' : '没有找到匹配的记事本',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          Text(
            isPinnedFilter ? '长按封面即可置顶常用本子' : '换个关键词试试',
            style: TextStyle(fontSize: 12.5, color: muted),
          ),
        ],
      ),
    );
  }
}
