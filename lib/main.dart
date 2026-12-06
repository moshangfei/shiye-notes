import 'package:flutter/material.dart';

import 'pages/home_shell.dart';
import 'services/notebook_store.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final store = NotebookStore()..init();
  runApp(NotesApp(store: store));
}

class NotesApp extends StatelessWidget {
  const NotesApp({super.key, required this.store});

  final NotebookStore store;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return MaterialApp(
          title: '书架笔记',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          themeMode: store.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          home: HomeShell(store: store),
        );
      },
    );
  }
}
