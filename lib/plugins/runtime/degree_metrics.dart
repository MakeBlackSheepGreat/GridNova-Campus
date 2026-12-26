library;

String normalizeDegreeKey(String value) =>
    value.replaceAll(RegExp(r'[\s\u3000]+'), '').trim();

String _textOf(Map<String, Object?> row, String field) =>
    (row[field] ?? '').toString().trim();

class DegreeCourseIndex {
  DegreeCourseIndex._(this._codes, this._namesWithoutCode, this._allNames);

  factory DegreeCourseIndex.build(
    List<Map<String, Object?>> degreeCourses, {
    String nameField = 'courseName',
    String codeField = 'courseCode',
  }) {
    final codes = <String>{};
    final namesWithoutCode = <String>{};
    final allNames = <String>{};
    for (final row in degreeCourses) {
      final code = _textOf(row, codeField);
      final name = normalizeDegreeKey(_textOf(row, nameField));
      if (code.isEmpty && name.isEmpty) continue;
      if (name.isNotEmpty) allNames.add(name);
      if (code.isEmpty) {
        if (name.isNotEmpty) namesWithoutCode.add(name);
      } else {
        codes.add(code);
      }
    }
    return DegreeCourseIndex._(codes, namesWithoutCode, allNames);
  }

  final Set<String> _codes;
  final Set<String> _namesWithoutCode;
  final Set<String> _allNames;

  bool matchesCourse(
    Map<String, Object?> course, {
    required String nameField,
    required String codeField,
  }) {
    final name = normalizeDegreeKey(_textOf(course, nameField));
    if (name.isEmpty) return false;
    final code = _textOf(course, codeField);
    if (code.isNotEmpty) {
      return _codes.contains(code) || _namesWithoutCode.contains(name);
    }
    return _allNames.contains(name);
  }
}

bool isDegreeCourseRow(
  Map<String, Object?> course,
  List<Map<String, Object?>> degreeCourses, {
  String nameField = 'courseName',
  String codeField = 'courseCode',
}) => DegreeCourseIndex.build(
  degreeCourses,
  nameField: nameField,
  codeField: codeField,
).matchesCourse(course, nameField: nameField, codeField: codeField);

List<Map<String, Object?>> flagDegreeCourses(
  List<Map<String, Object?>> courses,
  List<Map<String, Object?>> degreeCourses, {
  String nameField = 'courseName',
  String codeField = 'courseCode',
}) {
  final index = DegreeCourseIndex.build(
    degreeCourses,
    nameField: nameField,
    codeField: codeField,
  );
  return [
    for (final course in courses)
      {
        ...course,
        'isDegree': index.matchesCourse(
          course,
          nameField: nameField,
          codeField: codeField,
        ),
      },
  ];
}

class PlanLookupResult {
  const PlanLookupResult(this.plan, this.index, this.major);
  final Map<String, Object?>? plan;
  final int index;
  final String major;

  bool get hasPlan => plan != null;
}

PlanLookupResult lookupDegreePlan(
  String? major,
  List<Map<String, Object?>> plans, {
  String majorField = 'major',
}) {
  if (major == null) return const PlanLookupResult(null, -1, '');
  final target = normalizeDegreeKey(major);
  if (target.isEmpty) return const PlanLookupResult(null, -1, '');
  var bestIndex = -1;
  var bestLength = -1;
  for (var index = 0; index < plans.length; index++) {
    final rawMajor = _textOf(plans[index], majorField);
    final name = normalizeDegreeKey(rawMajor);
    if (name.isEmpty) continue;
    if (name == target) return PlanLookupResult(plans[index], index, rawMajor);
    if (!target.contains(name) && !name.contains(target)) continue;
    if (name.length > bestLength) {
      bestLength = name.length;
      bestIndex = index;
    }
  }
  if (bestIndex < 0) return const PlanLookupResult(null, -1, '');
  return PlanLookupResult(
    plans[bestIndex],
    bestIndex,
    _textOf(plans[bestIndex], majorField),
  );
}
