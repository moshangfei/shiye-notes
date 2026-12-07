import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

/// 离线书页识图结果（原图路径 + 整理后的中文/英文段落）
class NoteOcrResult {
  const NoteOcrResult({
    required this.text,
    required this.imagePath,
  });

  final String text;
  final String imagePath;
}

class NoteOcrOutcome {
  const NoteOcrOutcome({
    this.result,
    this.errorMessage,
    this.cancelled = false,
  });

  final NoteOcrResult? result;
  final String? errorMessage;
  final bool cancelled;
}

/// 学习笔记本免密钥离线识图服务（端侧 ML Kit 中文/英文 OCR）
class NoteOcrService {
  static Future<NoteOcrOutcome> pickAndRecognize({
    ImageSource source = ImageSource.camera,
  }) async {
    try {
      final picker = ImagePicker();
      final file = await picker.pickImage(
        source: source,
        imageQuality: 88,
        maxWidth: 1600,
      );
      if (file == null) return const NoteOcrOutcome(cancelled: true);

      final recognizer = TextRecognizer(script: TextRecognitionScript.chinese);
      try {
        final inputImage = InputImage.fromFilePath(file.path);
        final recognized = await recognizer.processImage(inputImage);

        final paragraphs = <String>[];
        for (final block in recognized.blocks) {
          final lines = block.lines
              .map((l) => _cleanCjkSpacing(l.text))
              .where((t) => t.isNotEmpty)
              .toList();
          if (lines.isNotEmpty) {
            paragraphs.add(lines.join('\n'));
          }
        }

        final combined = paragraphs.isNotEmpty
            ? paragraphs.join('\n\n').trim()
            : _cleanCjkSpacing(recognized.text);

        return NoteOcrOutcome(
          result: NoteOcrResult(
            text: combined,
            imagePath: file.path,
          ),
        );
      } finally {
        await recognizer.close();
      }
    } catch (e) {
      return NoteOcrOutcome(errorMessage: '拍照或识图失败：$e');
    }
  }

  static String _cleanCjkSpacing(String raw) {
    var s = raw.trim();
    s = s.replaceAllMapped(
      RegExp(r'([\u4e00-\u9fff])\s+([\u4e00-\u9fff])'),
      (m) => '${m[1]}${m[2]}',
    );
    s = s.replaceAllMapped(
      RegExp(r'([\u4e00-\u9fff])\s+([\u4e00-\u9fff])'),
      (m) => '${m[1]}${m[2]}',
    );
    s = s.replaceAllMapped(
      RegExp(r'([\u4e00-\u9fff])\s+([，。！？；：、（）])'),
      (m) => '${m[1]}${m[2]}',
    );
    s = s.replaceAllMapped(
      RegExp(r'([，。！？；：、（])\s+([\u4e00-\u9fff])'),
      (m) => '${m[1]}${m[2]}',
    );
    return s;
  }
}
