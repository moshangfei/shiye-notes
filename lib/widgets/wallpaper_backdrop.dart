import 'dart:io';
import 'dart:ui';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/notebook_store.dart';

/// 克制柔和的内置渐变壁纸预设
class WallpaperPreset {
  const WallpaperPreset({
    required this.id,
    required this.label,
    required this.colors,
    required this.darkInk,
  });

  final String id;
  final String label;
  final List<Color> colors;
  final bool darkInk;
}

const List<WallpaperPreset> kWallpaperPresets = [
  WallpaperPreset(
    id: 'mist',
    label: '晨雾',
    colors: [Color(0xFFE8F1FB), Color(0xFFF7FAFD), Color(0xFFDCE9F7)],
    darkInk: false,
  ),
  WallpaperPreset(
    id: 'sand',
    label: '暖杏',
    colors: [Color(0xFFFBF3E6), Color(0xFFFAF8F4), Color(0xFFF1E4D1)],
    darkInk: false,
  ),
  WallpaperPreset(
    id: 'sage',
    label: '淡青',
    colors: [Color(0xFFE7F4EF), Color(0xFFF6FBF9), Color(0xFFD8EBE3)],
    darkInk: false,
  ),
  WallpaperPreset(
    id: 'lavender',
    label: '丁香',
    colors: [Color(0xFFEFEAFD), Color(0xFFFAF8FD), Color(0xFFE4DCF5)],
    darkInk: false,
  ),
  WallpaperPreset(
    id: 'ink',
    label: '星夜',
    colors: [Color(0xFF1B222C), Color(0xFF12161C), Color(0xFF202938)],
    darkInk: true,
  ),
];

WallpaperPreset findWallpaperPreset(String id) {
  return kWallpaperPresets.firstWhere(
    (p) => p.id == id,
    orElse: () => kWallpaperPresets.first,
  );
}

/// 全局个性壁纸底层容器：支持预设渐变或本地图片 + 虚化 + 蒙层遮罩
class WallpaperBackdrop extends StatelessWidget {
  const WallpaperBackdrop({
    super.key,
    required this.store,
    this.isPreview = false,
  });

  final NotebookStore store;
  final bool isPreview;

  @override
  Widget build(BuildContext context) {
    if (!store.hasWallpaper) {
      return ColoredBox(color: Theme.of(context).scaffoldBackgroundColor);
    }

    Widget bgLayer;
    if (store.wallpaperMode == 'image' && store.wallpaperImagePath.isNotEmpty) {
      bgLayer = kIsWeb
          ? Image.network(
              store.wallpaperImagePath,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
            )
          : Image.file(
              File(store.wallpaperImagePath),
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) =>
                  ColoredBox(color: Theme.of(context).scaffoldBackgroundColor),
            );
    } else {
      final preset = findWallpaperPreset(store.wallpaperPreset);
      bgLayer = DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: preset.colors,
          ),
        ),
      );
    }

    if (store.wallpaperBlur > 0.2) {
      bgLayer = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: store.wallpaperBlur,
          sigmaY: store.wallpaperBlur,
        ),
        child: Transform.scale(scale: 1.06, child: bgLayer),
      );
    }

    final veilColor = store.isDarkMode
        ? const Color(0xFF111315)
        : const Color(0xFFF6F7F9);

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          bgLayer,
          ColoredBox(
            color: veilColor.withAlpha(
              (store.wallpaperOpacity.clamp(0.0, 0.85) * 255).round(),
            ),
          ),
        ],
      ),
    );
  }
}
