import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/notebook_store.dart';
import '../widgets/wallpaper_backdrop.dart';

/// 通用软件设置页（外观、个性化壁纸、提醒、备份恢复、清理与关于）
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key, required this.store});

  final NotebookStore store;

  Future<void> _pickWallpaperImage(BuildContext context) async {
    final picker = ImagePicker();
    final file = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1600,
    );
    if (file == null) return;
    await store.setWallpaperImage(file.path);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('已设为自定义壁纸')),
      );
    }
  }

  Future<void> _exportBackup(BuildContext context) async {
    final json = store.exportAllAsJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已将全部备份 JSON 复制到剪贴板')),
    );
  }

  Future<void> _restoreBackup(BuildContext context) async {
    final ctrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('恢复备份'),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          decoration: const InputDecoration(hintText: '粘贴之前导出的 JSON 备份内容'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认恢复'),
          ),
        ],
      ),
    );
    if (ok == true) {
      final success = await store.importAllFromJson(ctrl.text);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(success ? '数据恢复成功' : '备份格式无效')),
        );
      }
    }
    ctrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final border = Theme.of(context).dividerColor;
        final surface = Theme.of(context).colorScheme.surface;
        final muted = Theme.of(context).colorScheme.onSurface.withAlpha(135);
        final doneTodosCount = store.todos.where((t) => t.done).length;

        return Scaffold(
          appBar: AppBar(
            titleSpacing: 4,
            title: const Text(
              '设置',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              _SectionTitle(title: '外观与课表显示', color: muted),
              _SettingsGroup(
                surface: surface,
                border: border,
                children: [
                  SwitchListTile(
                    title: const Text('深色模式'),
                    subtitle: const Text('切换夜间暗色护眼外观'),
                    value: store.isDarkMode,
                    onChanged: (_) => store.toggleDarkMode(),
                  ),
                  Divider(height: 1, color: border),
                  SwitchListTile(
                    title: const Text('课表显示周末'),
                    subtitle: const Text('在周视图展示周六、周日课程'),
                    value: store.showWeekend,
                    onChanged: store.setShowWeekend,
                  ),
                  Divider(height: 1, color: border),
                  SwitchListTile(
                    title: const Text('显示非本周或停课课程'),
                    value: store.showNonCurrentWeek,
                    onChanged: store.setShowNonCurrentWeek,
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SectionTitle(title: '自定义壁纸', color: muted),
              _SettingsGroup(
                surface: surface,
                border: border,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          height: 84,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: border, width: 0.8),
                          ),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              WallpaperBackdrop(store: store, isPreview: true),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          '书架与课表背景预览',
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          switch (store.wallpaperMode) {
                                            'image' => '已启用自定义相册图片',
                                            'preset' =>
                                              '预设：${findWallpaperPreset(store.wallpaperPreset).label}',
                                            _ => '默认纯色背景',
                                          },
                                          style: TextStyle(fontSize: 11.5, color: muted),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Container(
                                          width: 24,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: Colors.white.withAlpha(230),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(
                                              color: const Color(0x14000000),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Container(
                                          width: 24,
                                          height: 32,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFE1EBF5).withAlpha(235),
                                            borderRadius: BorderRadius.circular(4),
                                            border: Border.all(
                                              color: const Color(0x14000000),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 46,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              _WallpaperChip(
                                label: '默认',
                                selected: store.wallpaperMode == 'none',
                                backgroundColor:
                                    Theme.of(context).scaffoldBackgroundColor,
                                textColor: muted,
                                onTap: store.clearWallpaper,
                              ),
                              ...kWallpaperPresets.map(
                                (p) => _WallpaperChip(
                                  label: p.label,
                                  selected: store.wallpaperMode == 'preset' &&
                                      store.wallpaperPreset == p.id,
                                  gradientColors: p.colors,
                                  textColor: p.darkInk
                                      ? const Color(0xFFF3F4F6)
                                      : const Color(0xFF1F2328),
                                  onTap: () => store.setWallpaperPreset(
                                    p.id,
                                    darkModeHint: p.darkInk,
                                  ),
                                ),
                              ),
                              _WallpaperChip(
                                label: '相册',
                                selected: store.wallpaperMode == 'image',
                                backgroundColor:
                                    Theme.of(context).colorScheme.surfaceContainerHighest,
                                textColor:
                                    Theme.of(context).colorScheme.onSurface,
                                onTap: () => _pickWallpaperImage(context),
                              ),
                            ],
                          ),
                        ),
                        if (store.hasWallpaper) ...[
                          const SizedBox(height: 10),
                          Divider(height: 1, color: border),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('表面蒙层（保证文字清晰）', style: TextStyle(fontSize: 12.5)),
                              Text(
                                '${(store.wallpaperOpacity * 100).round()}%',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                          Slider(
                            value: store.wallpaperOpacity,
                            min: 0.0,
                            max: 0.85,
                            onChanged: store.setWallpaperOpacity,
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text('壁纸虚化', style: TextStyle(fontSize: 12.5)),
                              Text(
                                '${store.wallpaperBlur.toStringAsFixed(0)}px',
                                style: TextStyle(fontSize: 12, color: muted),
                              ),
                            ],
                          ),
                          Slider(
                            value: store.wallpaperBlur,
                            min: 0.0,
                            max: 12.0,
                            onChanged: store.setWallpaperBlur,
                          ),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(top: 10),
                            child: Text(
                              '选择上方柔和渐变，或点击“相册”上传你喜欢的图片作为背景。',
                              style: TextStyle(fontSize: 12, color: muted),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SectionTitle(title: '密钥本样式方案', color: muted),
              _SettingsGroup(
                surface: surface,
                border: border,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('选择密钥列表的操作栏风格', style: TextStyle(fontSize: 14)),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: _SchemeOptionCard(
                                title: '方案一 · 极简新版',
                                subtitle: '双框图标 + 圆形绿 √',
                                selected: !store.vaultClassicStyle,
                                onTap: () => store.setVaultClassicStyle(false),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _SchemeOptionCard(
                                title: '方案二 · 经典原版',
                                subtitle: '“复制”按钮 + 方框 √',
                                selected: store.vaultClassicStyle,
                                onTap: () => store.setVaultClassicStyle(true),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SectionTitle(title: '提醒设置', color: muted),
              _SettingsGroup(
                surface: surface,
                border: border,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('课前默认提醒', style: TextStyle(fontSize: 15)),
                            Text(
                              store.defaultReminderMinutes == 0
                                  ? '已关闭'
                                  : '提前 ${store.defaultReminderMinutes} 分钟',
                              style: TextStyle(fontSize: 12.5, color: muted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          children: [0, 10, 15, 30].map((m) {
                            return ChoiceChip(
                              label: Text(m == 0 ? '关闭' : '提前$m分'),
                              selected: store.defaultReminderMinutes == m,
                              onSelected: (_) =>
                                  store.setDefaultReminderMinutes(m),
                            );
                          }).toList(),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SectionTitle(title: '数据与存储', color: muted),
              _SettingsGroup(
                surface: surface,
                border: border,
                children: [
                  ListTile(
                    leading: const Icon(Icons.cleaning_services_outlined, size: 20),
                    title: const Text('清理已完成待办'),
                    trailing: Text(
                      '$doneTodosCount 项',
                      style: TextStyle(fontSize: 12.5, color: muted),
                    ),
                    onTap: doneTodosCount == 0
                        ? null
                        : () async {
                            await store.clearCompletedTodos();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('已清理完成事项')),
                              );
                            }
                          },
                  ),
                  Divider(height: 1, color: border),
                  ListTile(
                    leading: const Icon(Icons.upload_outlined, size: 20),
                    title: const Text('导出全部数据备份'),
                    subtitle: const Text('复制 JSON 备份到剪贴板'),
                    onTap: () => _exportBackup(context),
                  ),
                  Divider(height: 1, color: border),
                  ListTile(
                    leading: const Icon(Icons.download_outlined, size: 20),
                    title: const Text('从备份恢复数据'),
                    onTap: () => _restoreBackup(context),
                  ),
                  Divider(height: 1, color: border),
                  ListTile(
                    leading: const Icon(Icons.auto_awesome_outlined, size: 20),
                    title: const Text('载入示例体验数据'),
                    subtitle: const Text('填入演示用的示例本子与课表（仅测试体验）'),
                    onTap: () async {
                      await store.loadSampleDemoData();
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已载入示例体验数据')),
                        );
                      }
                    },
                  ),
                  Divider(height: 1, color: border),
                  ListTile(
                    leading: Icon(
                      Icons.delete_sweep_outlined,
                      size: 20,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    title: Text(
                      '清空全部本地数据',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    onTap: () async {
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          title: const Text('清空全部本地数据'),
                          content: const Text('确定清空当前所有记事本、课表和待办吗？此操作不可撤销。'),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(false),
                              child: const Text('取消'),
                            ),
                            TextButton(
                              onPressed: () => Navigator.of(ctx).pop(true),
                              style: TextButton.styleFrom(
                                foregroundColor: Theme.of(ctx).colorScheme.error,
                              ),
                              child: const Text('确认清空'),
                            ),
                          ],
                        ),
                      );
                      if (ok == true) {
                        await store.clearAllLocalData();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('已清空全部本地数据')),
                          );
                        }
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 18),
              _SectionTitle(title: '关于软件', color: muted),
              _SettingsGroup(
                surface: surface,
                border: border,
                children: [
                  ListTile(
                    title: const Text('书架笔记'),
                    subtitle: const Text('所有数据仅保存于本地设备，不上传云端'),
                    trailing: Text('v1.0.2', style: TextStyle(color: muted)),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, required this.color});

  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        title,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: color),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({
    required this.surface,
    required this.border,
    required this.children,
  });

  final Color surface;
  final Color border;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border, width: 0.8),
      ),
      child: Column(children: children),
    );
  }
}

class _WallpaperChip extends StatelessWidget {
  const _WallpaperChip({
    required this.label,
    required this.selected,
    required this.textColor,
    required this.onTap,
    this.backgroundColor,
    this.gradientColors,
  });

  final String label;
  final bool selected;
  final Color textColor;
  final VoidCallback onTap;
  final Color? backgroundColor;
  final List<Color>? gradientColors;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    final border = Theme.of(context).dividerColor;

    return Padding(
      padding: const EdgeInsets.only(right: 10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: backgroundColor,
            gradient: gradientColors == null
                ? null
                : LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: gradientColors!,
                  ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? primary : border,
              width: selected ? 2.2 : 1.0,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ),
      ),
    );
  }
}

class _SchemeOptionCard extends StatelessWidget {
  const _SchemeOptionCard({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = Theme.of(context).dividerColor;
    final muted = scheme.onSurface.withAlpha(140);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? scheme.primary : scheme.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? scheme.primary : border,
            width: 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? scheme.onPrimary : scheme.onSurface,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: TextStyle(
                fontSize: 10.5,
                color: selected ? scheme.onPrimary.withAlpha(200) : muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
