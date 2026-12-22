/// 西南科技大学通识学分要求（从归档学校档案恢复）。
library;

class GeneralRequirement {
  const GeneralRequirement({
    required this.name,
    required this.credit,
    this.note = '',
    this.matchers = const [],
  });
  final String name;
  final double credit;
  final String note;
  final List<String> matchers;
  bool matches(String courseName, String? category) {
    if (matchers.isEmpty) return false;
    final haystack = '$courseName ${category ?? ''}';
    for (final m in matchers) {
      if (m.isNotEmpty && haystack.contains(m)) return true;
    }
    return false;
  }
}

const List<GeneralRequirement> swustGeneralRequirements = [
  GeneralRequirement(
    name: '国家安全教育',
    credit: 1,
    note: '必修通识，课程名含「国家安全」',
    matchers: ['国家安全'],
  ),
  GeneralRequirement(
    name: '美育通识课',
    credit: 2,
    note: '艺术鉴赏、音乐、美术类',
    matchers: ['美育', '艺术', '音乐', '美术', '鉴赏', '书画', '舞蹈', '戏剧'],
  ),
  GeneralRequirement(
    name: '其他任选通识课',
    credit: 2,
    note: '其余通识类任选课（合计 5 学分）',
    matchers: ['通识'],
  ),
];
