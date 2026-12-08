import 'dart:convert';
import 'dart:io';

class VocabLookupResult {
  const VocabLookupResult({
    this.phonetic = '',
    this.meaning = '',
  });

  final String phonetic;
  final String meaning;

  bool get isEmpty => phonetic.isEmpty && meaning.isEmpty;
}

/// 英文自动查词与翻译服务：
/// 1) 优先命中内置高频离线词库（零延迟）
/// 2) 联网调用有道词典 JSONAPI / 联想词典（国内高速直连，自动返回 IPA 音标与中文词性释义）
/// 3) 兜底 FreeDictionaryAPI 与句段翻译
class VocabLookupService {
  static const Map<String, (String, String)> _builtinCore = {
    'many': ('/ˈmeni/', 'det./adj. 许多的；pron. 许多人或物'),
    'much': ('/mʌtʃ/', 'det./adv. 许多，大量'),
    'more': ('/mɔːr/', 'det./adv. 更多；更加'),
    'most': ('/məʊst/', 'det./adv. 最多；极其'),
    'substantial': ('/səbˈstænʃl/', 'adj. 大量的；实质性的'),
    'inevitably': ('/ɪnˈevɪtəbli/', 'adv. 不可避免地；必然地'),
    'efficient': ('/ɪˈfɪʃnt/', 'adj. 高效的；有能力的'),
    'significant': ('/sɪɡˈnɪfɪkənt/', 'adj. 显著的；重要的'),
    'potential': ('/pəˈtenʃl/', 'adj. 潜在的；n. 潜力'),
    'available': ('/əˈveɪləbl/', 'adj. 可获得的；有空的'),
    'essential': ('/ɪˈsenʃl/', 'adj. 必不可少的；本质的'),
    'maintain': ('/meɪnˈteɪn/', 'v. 维持；保持；维修'),
    'require': ('/rɪˈkwaɪər/', 'v. 需要；要求'),
    'achieve': ('/əˈtʃiːv/', 'v. 实现；达到'),
    'benefit': ('/ˈbenɪfɪt/', 'n. 益处；v. 受益'),
    'challenge': ('/ˈtʃælɪndʒ/', 'n./v. 挑战'),
    'develop': ('/dɪˈveləp/', 'v. 发展；开发；培养'),
    'improve': ('/ɪmˈpruːv/', 'v. 改善；提高'),
    'process': ('/ˈprəʊses/', 'n. 过程；v. 处理'),
    'provide': ('/prəˈvaɪd/', 'v. 提供；供给'),
    'research': ('/rɪˈsɜːtʃ/', 'n./v. 研究；调查'),
    'strategy': ('/ˈstrætədʒi/', 'n. 策略；战略'),
    'structure': ('/ˈstrʌktʃər/', 'n. 结构；v. 组织'),
    'understand': ('/ˌʌndəˈstænd/', 'v. 理解；明白'),
    'practice': ('/ˈpræktɪs/', 'n./v. 练习；实践'),
    'perfect': ('/ˈpɜːrfɪkt/', 'adj. 完美的；v. 使完善'),
    'example': ('/ɪɡˈzɑːmpl/', 'n. 例子；榜样'),
    'important': ('/ɪmˈpɔːtnt/', 'adj. 重要的'),
    'different': ('/ˈdɪfrənt/', 'adj. 不同的'),
    'possible': ('/ˈpɒsəbl/', 'adj. 可能的'),
    'necessary': ('/ˈnesəsəri/', 'adj. 必要的；必然的'),
    'experience': ('/ɪkˈspɪəriəns/', 'n./v. 经验；经历'),
    'environment': ('/ɪnˈvaɪrənmənt/', 'n. 环境'),
    'opportunity': ('/ˌɒpəˈtjuːnəti/', 'n. 机会；时机'),
    'technology': ('/tekˈnɒlədʒi/', 'n. 技术；科技'),
    'knowledge': ('/ˈnɒlɪdʒ/', 'n. 知识；学问'),
    'remember': ('/rɪˈmembər/', 'v. 记得；牢记'),
    'consider': ('/kənˈsɪdər/', 'v. 考虑；认为'),
    'continue': ('/kənˈtɪnjuː/', 'v. 继续'),
    'decision': ('/dɪˈsɪʒn/', 'n. 决定；抉择'),
    'increase': ('/ɪnˈkriːs/', 'v./n. 增加；提高'),
    'describe': ('/dɪˈskraɪb/', 'v. 描述；形容'),
    'analyze': ('/ˈænəlaɪz/', 'v. 分析'),
    'compare': ('/kəmˈpeər/', 'v. 比较；对比'),
    'confirm': ('/kənˈfɜːm/', 'v. 确认；证实'),
    'contain': ('/kənˈteɪn/', 'v. 包含；容纳'),
    'create': ('/kriˈeɪt/', 'v. 创造；创建'),
    'discover': ('/dɪˈskʌvər/', 'v. 发现；发觉'),
    'effective': ('/ɪˈfektɪv/', 'adj. 有效的'),
    'evidence': ('/ˈevɪdəns/', 'n. 证据；证明'),
    'feature': ('/ˈfiːtʃər/', 'n. 特征；特点'),
    'focus': ('/ˈfəʊkəs/', 'v./n. 专注；焦点'),
    'method': ('/ˈmeθəd/', 'n. 方法；办法'),
    'result': ('/rɪˈzʌlt/', 'n. 结果；v. 导致'),
    'simple': ('/ˈsɪmpl/', 'adj. 简单的'),
    'support': ('/səˈpɔːt/', 'v./n. 支持；支撑'),
    'usually': ('/ˈjuːʒuəli/', 'adv. 通常'),
    'various': ('/ˈveəriəs/', 'adj. 各种各样的'),
  };

  static String _formatPhonetic(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return '';
    if ((s.startsWith('/') && s.endsWith('/')) ||
        (s.startsWith('[') && s.endsWith(']'))) {
      return s;
    }
    return '/$s/';
  }

  static Future<String?> _getJsonText(Uri uri) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
    try {
      final req = await client.getUrl(uri).timeout(const Duration(seconds: 4));
      req.headers.set('Accept', 'application/json');
      req.headers.set('User-Agent', 'ShiyeNotes/1.0');
      final res = await req.close().timeout(const Duration(seconds: 4));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      return await utf8.decodeStream(res).timeout(const Duration(seconds: 4));
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static VocabLookupResult? _offlineLookup(String query) {
    final hit = _builtinCore[query.toLowerCase()];
    if (hit == null) return null;
    return VocabLookupResult(phonetic: hit.$1, meaning: hit.$2);
  }

  /// 查询英文单词或短句的音标 + 中文释义（失败时静默降级，不抛异常）
  static Future<VocabLookupResult> lookup(
    String rawText, {
    String accent = 'en-US',
  }) async {
    final query = rawText.trim();
    if (query.isEmpty) return const VocabLookupResult();

    // 1. 先检查离线高频词表（即时命中，但仍允许联网获取更全释义或跳过）
    final offline = _offlineLookup(query);

    var phonetic = '';
    var meaning = '';
    final isSingleWord = !query.contains(RegExp(r'\s'));

    // 2. 有道词典 jsonapi（单/短词组：含英美音标与分条中文释义）
    final youdaoRaw = await _getJsonText(
      Uri.https('dict.youdao.com', '/jsonapi', {'q': query}),
    );
    if (youdaoRaw != null) {
      try {
        final jsonMap = jsonDecode(youdaoRaw) as Map<String, dynamic>?;
        final ec = jsonMap?['ec'] as Map<String, dynamic>?;
        final words = ec?['word'] as List<dynamic>?;
        if (words != null && words.isNotEmpty) {
          final w = words.first as Map<String, dynamic>;
          final us = (w['usphone'] as String? ?? '').trim();
          final uk = (w['ukphone'] as String? ?? '').trim();
          final pickedPhone = accent == 'en-GB'
              ? (uk.isNotEmpty ? uk : us)
              : (us.isNotEmpty ? us : uk);
          if (pickedPhone.isNotEmpty) {
            phonetic = _formatPhonetic(pickedPhone.split(';').first);
          }

          final trs = w['trs'] as List<dynamic>? ?? const [];
          final meaningLines = <String>[];
          for (final item in trs.take(3)) {
            if (item is! Map<String, dynamic>) continue;
            final trList = item['tr'] as List<dynamic>? ?? const [];
            for (final tr in trList) {
              if (tr is! Map<String, dynamic>) continue;
              final lMap = tr['l'] as Map<String, dynamic>?;
              final iVal = lMap?['i'];
              if (iVal is String && iVal.trim().isNotEmpty) {
                meaningLines.add(iVal.trim());
              } else if (iVal is List && iVal.isNotEmpty) {
                final joined = iVal.whereType<String>().join('').trim();
                if (joined.isNotEmpty) meaningLines.add(joined);
              }
            }
          }
          if (meaningLines.isNotEmpty) {
            meaning = meaningLines.take(2).join('；');
          }
        }

        // 网络释义兜底
        if (meaning.isEmpty) {
          final webTrans = jsonMap?['web_trans'] as Map<String, dynamic>?;
          final wtList = webTrans?['web-translation'] as List<dynamic>?;
          if (wtList != null && wtList.isNotEmpty) {
            final trans = (wtList.first as Map<String, dynamic>)['trans']
                as List<dynamic>?;
            final vals = (trans ?? const [])
                .whereType<Map<String, dynamic>>()
                .map((e) => (e['value'] as String? ?? '').trim())
                .where((s) => s.isNotEmpty)
                .take(3)
                .toList();
            if (vals.isNotEmpty) meaning = vals.join('；');
          }
        }
      } catch (_) {}
    }

    // 3. 若中文仍为空，查有道联想接口（词组极快）
    if (meaning.isEmpty) {
      final suggestRaw = await _getJsonText(
        Uri.https('dict.youdao.com', '/suggest', {
          'num': '1',
          'ver': '3.0',
          'doctype': 'json',
          'cache': 'false',
          'le': 'en',
          'q': query,
        }),
      );
      if (suggestRaw != null) {
        try {
          final sMap = jsonDecode(suggestRaw) as Map<String, dynamic>?;
          final data = sMap?['data'] as Map<String, dynamic>?;
          final entries = data?['entries'] as List<dynamic>?;
          if (entries != null && entries.isNotEmpty) {
            final first = entries.first as Map<String, dynamic>;
            final exp = (first['explain'] as String? ?? '').trim();
            if (exp.isNotEmpty) {
              meaning = exp.replaceAll(RegExp(r'\.\.\.$'), '');
            }
          }
        } catch (_) {}
      }
    }

    // 4. 若音标仍为空且为单词，查 Free Dictionary API
    if (phonetic.isEmpty && isSingleWord) {
      final fdRaw = await _getJsonText(
        Uri.https(
          'api.dictionaryapi.dev',
          '/api/v2/entries/en/${Uri.encodeComponent(query)}',
        ),
      );
      if (fdRaw != null) {
        try {
          final arr = jsonDecode(fdRaw) as List<dynamic>?;
          if (arr != null && arr.isNotEmpty) {
            final entry = arr.first as Map<String, dynamic>;
            final direct = (entry['phonetic'] as String? ?? '').trim();
            if (direct.isNotEmpty) {
              phonetic = _formatPhonetic(direct);
            } else {
              final phonetics = entry['phonetics'] as List<dynamic>? ?? const [];
              for (final p in phonetics) {
                if (p is! Map<String, dynamic>) continue;
                final txt = (p['text'] as String? ?? '').trim();
                if (txt.isNotEmpty) {
                  phonetic = _formatPhonetic(txt);
                  break;
                }
              }
            }
          }
        } catch (_) {}
      }
    }

    // 5. 若为句子或中文仍为空，尝试谷歌免费翻译接口作为句子翻译兜底
    if (meaning.isEmpty) {
      final gRaw = await _getJsonText(
        Uri.https('translate.googleapis.com', '/translate_a/single', {
          'client': 'gtx',
          'sl': 'en',
          'tl': 'zh-CN',
          'dt': 't',
          'q': query,
        }),
      );
      if (gRaw != null) {
        try {
          final decoded = jsonDecode(gRaw) as List<dynamic>?;
          final chunks = decoded != null && decoded.isNotEmpty
              ? decoded.first as List<dynamic>?
              : null;
          if (chunks != null) {
            final translated = chunks
                .whereType<List<dynamic>>()
                .map((c) => c.isNotEmpty ? '${c.first ?? ''}' : '')
                .join('')
                .trim();
            if (translated.isNotEmpty) meaning = translated;
          }
        } catch (_) {}
      }
    }

    // 6. 用离线核心词库兜底未查到的部分
    if (offline != null) {
      if (phonetic.isEmpty) phonetic = offline.phonetic;
      if (meaning.isEmpty) meaning = offline.meaning;
    }

    return VocabLookupResult(
      phonetic: phonetic,
      meaning: meaning,
    );
  }
}
