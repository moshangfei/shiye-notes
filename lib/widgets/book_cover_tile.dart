import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import '../models/notebook.dart';

/// 极简哑光书封组件（1px 细边框 + 左侧书脊色条 + 类型角标 + 支持自定义图片/颜色）
class BookCoverCard extends StatelessWidget {
  const BookCoverCard({
    super.key,
    required this.title,
    required this.tag,
    required this.desc,
    required this.coverTheme,
    this.type = NotebookType.note,
    this.pinned = false,
    this.compact = false,
    this.coverImagePath = '',
    this.customColorValue,
  });

  final String title;
  final String tag;
  final String desc;
  final BookCoverTheme coverTheme;
  final NotebookType type;
  final bool pinned;
  final bool compact;
  final String coverImagePath;
  final int? customColorValue;

  IconData get _typeIcon => switch (type) {
        NotebookType.note => Icons.notes_rounded,
        NotebookType.ledger => Icons.account_balance_wallet_outlined,
        NotebookType.vault => Icons.key_outlined,
        NotebookType.account => Icons.person_outline_rounded,
        NotebookType.reminder => Icons.notifications_none_rounded,
        NotebookType.vocab => Icons.volume_up_outlined,
      };

  @override
  Widget build(BuildContext context) {
    final hasImage = coverImagePath.isNotEmpty &&
        (kIsWeb || File(coverImagePath).existsSync());
    final customBg = customColorValue != null ? Color(customColorValue!) : null;
    final Color effectiveInk;
    final List<Color> gradientColors;
    if (hasImage) {
      effectiveInk = Colors.white;
      gradientColors = [coverTheme.bgColor, coverTheme.accentBarColor];
    } else if (customBg != null) {
      final isDark =
          ThemeData.estimateBrightnessForColor(customBg) == Brightness.dark;
      effectiveInk = isDark ? const Color(0xFFF3F4F6) : const Color(0xFF1A1D21);
      gradientColors = [
        customBg,
        Color.lerp(
          customBg,
          isDark ? Colors.black : const Color(0xFF9CA3AF),
          0.14,
        )!,
      ];
    } else {
      effectiveInk = coverTheme.textColor;
      gradientColors = [coverTheme.bgColor, coverTheme.accentBarColor];
    }

    const radius = BorderRadius.only(
      topLeft: Radius.circular(4),
      bottomLeft: Radius.circular(4),
      topRight: Radius.circular(10),
      bottomRight: Radius.circular(10),
    );

    return AspectRatio(
      aspectRatio: 3 / 4,
      child: Container(
        decoration: BoxDecoration(
          gradient: hasImage
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: gradientColors,
                ),
          image: hasImage
              ? DecorationImage(
                  image: kIsWeb
                      ? NetworkImage(coverImagePath) as ImageProvider
                      : FileImage(File(coverImagePath)),
                  fit: BoxFit.cover,
                )
              : null,
          borderRadius: radius,
          border: Border.all(color: const Color(0x10000000), width: 0.9),
          boxShadow: const [
            BoxShadow(
              color: Color(0x14111827),
              blurRadius: 10,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: Container(
          decoration: hasImage
              ? const BoxDecoration(
                  borderRadius: radius,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x52000000),
                      Color(0x28000000),
                      Color(0xA6000000),
                    ],
                  ),
                )
              : null,
          child: Row(
          children: [
            Container(
              width: 8,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [
                    Color(0x14000000),
                    Color(0x05000000),
                    Colors.transparent,
                  ],
                ),
                borderRadius: BorderRadius.only(
                  topLeft: Radius.circular(3),
                  bottomLeft: Radius.circular(3),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  compact ? 9 : 11,
                  compact ? 9 : 11,
                  compact ? 8 : 10,
                  compact ? 9 : 11,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        if (tag.isNotEmpty)
                          Flexible(
                            child: Text(
                              tag,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w500,
                                color: effectiveInk.withAlpha(180),
                              ),
                            ),
                          )
                        else
                          const SizedBox.shrink(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (type != NotebookType.note)
                              Icon(
                                _typeIcon,
                                size: 12,
                                color: effectiveInk.withAlpha(180),
                              ),
                            if (pinned) ...[
                              const SizedBox(width: 3),
                              Icon(
                                Icons.push_pin_rounded,
                                size: 12,
                                color: effectiveInk.withAlpha(195),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                    const Spacer(),
                    Text(
                      title.isEmpty ? '未命名' : title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: compact ? 13 : 14,
                        fontWeight:
                            title.isEmpty ? FontWeight.w400 : FontWeight.w600,
                        height: 1.28,
                        color: title.isEmpty
                            ? effectiveInk.withAlpha(120)
                            : effectiveInk,
                      ),
                    ),
                    if (desc.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        desc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          height: 1.3,
                          color: effectiveInk.withAlpha(175),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
        ),
      ),
    );
  }
}

/// 手机书架 3 列单元（书封 + 下方书名与数量）
class BookShelfTile extends StatelessWidget {
  const BookShelfTile({
    super.key,
    required this.notebook,
    required this.onTap,
    required this.onLongPress,
  });

  final Notebook notebook;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final mutedColor = Theme.of(context).colorScheme.onSurface.withAlpha(130);

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BookCoverCard(
              title: notebook.title,
              tag: notebook.tag,
              desc: notebook.desc,
              coverTheme: notebook.coverTheme,
              type: notebook.type,
              pinned: notebook.pinned,
              compact: true,
              coverImagePath: notebook.coverImagePath,
              customColorValue: notebook.customColorValue,
            ),
            const SizedBox(height: 7),
            Text(
              notebook.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodyMedium?.copyWith(
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 1),
            Text(
              '${notebook.countLabel} · ${formatRelativeTime(notebook.updatedAt)}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: mutedColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 书架末尾虚线新建书位
class AddNotebookTile extends StatelessWidget {
  const AddNotebookTile({
    super.key,
    required this.onTap,
  });

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final borderColor = Theme.of(context).dividerColor;
    final mutedColor = Theme.of(context).colorScheme.onSurface.withAlpha(135);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 3 / 4,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: onTap,
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(3),
                bottomLeft: Radius.circular(3),
                topRight: Radius.circular(8),
                bottomRight: Radius.circular(8),
              ),
              child: CustomPaint(
                painter: _DashedCoverPainter(color: borderColor),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_rounded, size: 26, color: mutedColor),
                      const SizedBox(height: 4),
                      Text(
                        '新建本子',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: mutedColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DashedCoverPainter extends CustomPainter {
  const _DashedCoverPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const rrect = Radius.circular(8);
    final path = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Offset.zero & size,
          topLeft: const Radius.circular(3),
          bottomLeft: const Radius.circular(3),
          topRight: rrect,
          bottomRight: rrect,
        ),
      );

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    const dashWidth = 5.0;
    const dashSpace = 4.0;
    for (final metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = distance + dashWidth;
        canvas.drawPath(
          metric.extractPath(distance, next.clamp(0, metric.length)),
          paint,
        );
        distance += dashWidth + dashSpace;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedCoverPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
