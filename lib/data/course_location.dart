import '../fetch/parsers.dart' show normalizeText;
import 'models.dart';

extension CourseLocation on CourseSession {
  bool get _isManualEntry =>
      adjustedFrom != null ||
      id == 'custom' ||
      id.startsWith('custom-') ||
      id.startsWith('adj-') ||
      (provenance != null && _manualSourceIds.contains(provenance!.sourceId));

  bool get _looksLikeLabPlace {
    final raw = location;
    if (raw == null) return false;
    final cleaned = cleanLabPlace(raw);
    if (cleaned == null) return false;
    return _labHint.hasMatch(raw) || _room.hasMatch(cleaned);
  }

  bool get _isLab => !_isManualEntry && _looksLikeLabPlace;

  // 旧课表也按同一规则展示，不改写持久化记录和用户手动填写的地点。
  String? get displayLocation =>
      _isLab ? cleanLabPlace(location) ?? location : location;

  String? get compactLocation {
    final text = displayLocation;
    if (!_isLab || text == null) return text;
    final match = _room.firstMatch(text);
    if (match == null) return text;
    return '${match[1]} ${match[2]}';
  }
}

const Set<String> _manualSourceIds = {'custom', 'local-adjust'};

final _labHint = RegExp(r'实验室|实验楼|实训|车间|工坊');

final _room = RegExp(
  r'^([东西南北中](?:\d{1,2}(?!\d)|[一二三四五六七八九十]+)[A-Za-z]?)座?\s*([A-Za-z]?\d{1,2}-\d{1,3}|\d{3,4})(?!\d)',
);

/// 折叠重复楼名，保留实验室名称和房号。
String? cleanLabPlace(String? raw) {
  if (raw == null) return null;
  var t = normalizeText(raw);
  if (t.isEmpty) return null;

  // 去掉方位前缀。「西区西九…」的「西区」对认路没有帮助，
  // 楼栋名（西九）本身已经带方位了。
  t = t.replaceFirst(RegExp(r'^[东南西北中]区'), '');

  // 同一楼栋在楼名、分区和教室字段中经常重复出现。兼容旧版已去掉“教学楼”的文本。
  t = t.replaceFirstMapped(
    RegExp(r'^([东西南北中](?:\d+|[一二三四五六七八九十]+))(?:教学楼|综合楼|实验楼)?([A-Za-z])\1\2座'),
    (m) => '${m[1]}${m[2]}座',
  );
  t = t.replaceFirstMapped(
    RegExp(r'^([东西南北中]\d+)综合(?:实验楼)?[东西南北中]区综合(?:实验楼)?(?=\d+-\d+)'),
    (m) => '${m[1]} ',
  );

  // 去掉紧跟在楼栋后面的冗余「综合楼 / 教学楼 / 实验楼」——
  // 「西九综合楼西九3-10」说了两遍西九，读起来像结巴。
  t = t.replaceAll(RegExp(r'(综合楼|教学楼|实验楼)(?=[\u4e00-\u9fa5]*\d)'), '');

  // 最后再折叠一遍重复——上一步去掉「综合楼」之后可能露出
  // 「西九西九3-10」这种相邻重复。
  //
  // 折叠放在最后而不是最前，是因为前面的清洗会制造新的重复：
  //   西区西九综合楼西九3-10… → 去「西区」→ 西九综合楼西九3-10…
  //   → 去「综合楼」→ 西九西九3-10… → 折叠 → 西九3-10…
  // 顺序反过来的话最后会留下「西九西九」。
  final dup = RegExp(r'(.{2,}?)\1');
  for (var i = 0; i < 4; i++) {
    final next = t.replaceAllMapped(
      dup,
      (m) => RegExp(r'^\d+$').hasMatch(m[1]!) ? m[0]! : m[1]!,
    );
    if (next == t) break;
    t = next;
  }

  return t.isEmpty ? null : t;
}
