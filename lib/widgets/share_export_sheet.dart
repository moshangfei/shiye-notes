import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../services/office_export_service.dart';

/// 通用导出与分享弹窗：支持 Word (.docx) / Excel (.xlsx) / PPT (.pptx) / 纯文本复制
Future<void> showShareExportSheet(
  BuildContext context,
  ExportDocumentSpec spec,
) async {
  Future<void> shareBinary({
    required String ext,
    required String mimeType,
    required Uint8List bytes,
  }) async {
    final filename = '${spec.filenameBase}.$ext';
    final box = context.findRenderObject() as RenderBox?;
    final origin = box != null ? (box.localToGlobal(Offset.zero) & box.size) : null;

    try {
      XFile file;
      if (kIsWeb) {
        file = XFile.fromData(bytes, name: filename, mimeType: mimeType);
      } else {
        final dir = await getTemporaryDirectory();
        final outFile = File('${dir.path}/$filename');
        await outFile.writeAsBytes(bytes, flush: true);
        file = XFile(outFile.path, name: filename, mimeType: mimeType);
      }
      await Share.shareXFiles(
        [file],
        subject: spec.title,
        sharePositionOrigin: origin,
      );
    } catch (err) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('分享导出失败：$err')),
      );
    }
  }

  await showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
    ),
    builder: (sheetCtx) {
      final muted = Theme.of(sheetCtx).colorScheme.onSurface.withAlpha(140);
      final border = Theme.of(sheetCtx).dividerColor;

      Widget optionCard({
        required String badge,
        required Color color,
        required String title,
        required String subtitle,
        required VoidCallback onTap,
      }) {
        return Material(
          color: Theme.of(sheetCtx).colorScheme.surfaceContainerHighest.withAlpha(90),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: border, width: 0.8),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () {
              Navigator.of(sheetCtx).pop();
              onTap();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      badge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(fontSize: 11, color: muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      return Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 34,
                height: 4,
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '分享 / 导出「${spec.title}」',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(),
                  child: const Text('取消'),
                ),
              ],
            ),
            Text(
              '${spec.subtitle} · 生成文件后可直接发给微信、QQ 或其他应用',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: optionCard(
                    badge: 'W',
                    color: const Color(0xFF2563EB),
                    title: 'Word 文档',
                    subtitle: '.docx 排版导出',
                    onTap: () => shareBinary(
                      ext: 'docx',
                      mimeType:
                          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
                      bytes: OfficeExportService.buildDocxBytes(spec),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: optionCard(
                    badge: 'X',
                    color: const Color(0xFF16A34A),
                    title: 'Excel 表格',
                    subtitle: '.xlsx 清单统计',
                    onTap: () => shareBinary(
                      ext: 'xlsx',
                      mimeType:
                          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                      bytes: OfficeExportService.buildXlsxBytes(spec),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: optionCard(
                    badge: 'P',
                    color: const Color(0xFFD97706),
                    title: 'PPT 演示稿',
                    subtitle: '.pptx 分页展示',
                    onTap: () => shareBinary(
                      ext: 'pptx',
                      mimeType:
                          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
                      bytes: OfficeExportService.buildPptxBytes(spec),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: optionCard(
                    badge: '文',
                    color: const Color(0xFF4B5563),
                    title: '复制纯文本',
                    subtitle: '直接粘贴发消息',
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: spec.plainText));
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('已复制分享文本到剪贴板')),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    },
  );
}
