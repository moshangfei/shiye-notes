import 'package:flutter/material.dart';

import '../services/notebook_store.dart';
import '../widgets/wallpaper_backdrop.dart';
import 'bookshelf_page.dart';
import 'schedule_page.dart';
import 'todo_page.dart';

/// 手机主框架：底部导航切换「书架 / 课表 / 待办」+ 全局自定义壁纸底图
class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.store});

  final NotebookStore store;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> with WidgetsBindingObserver {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.store.syncAutoWeek();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final borderColor = Theme.of(context).dividerColor;
        final hasWp = widget.store.hasWallpaper;
        final navBg = hasWp
            ? Theme.of(context).colorScheme.surface.withAlpha(220)
            : null;

        return Stack(
          fit: StackFit.expand,
          children: [
            WallpaperBackdrop(store: widget.store),
            Scaffold(
              backgroundColor: Colors.transparent,
              body: IndexedStack(
                index: _tabIndex,
                children: [
                  BookshelfPage(store: widget.store),
                  SchedulePage(store: widget.store),
                  TodoPage(store: widget.store),
                ],
              ),
              bottomNavigationBar: Container(
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: borderColor, width: 0.8)),
                ),
                child: NavigationBar(
                  backgroundColor: navBg,
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (idx) {
                    setState(() => _tabIndex = idx);
                    if (idx == 1) {
                      widget.store.syncAutoWeek();
                    }
                  },
                  destinations: const [
                    NavigationDestination(
                      icon: Icon(Icons.auto_stories_outlined),
                      selectedIcon: Icon(Icons.auto_stories_rounded),
                      label: '书架',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.calendar_view_week_outlined),
                      selectedIcon: Icon(Icons.calendar_view_week_rounded),
                      label: '课表',
                    ),
                    NavigationDestination(
                      icon: Icon(Icons.check_box_outlined),
                      selectedIcon: Icon(Icons.check_box_rounded),
                      label: '待办',
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
