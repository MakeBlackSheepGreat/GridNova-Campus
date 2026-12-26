library;

import 'dart:convert';

String normalizeRowKeyText(String value) =>
    value.replaceAll(RegExp(r'[\s\u3000]+'), '').trim();

String formatNumberText(
  Object? raw, {
  int decimals = 2,
  bool trimZeros = true,
  String nullText = '—',
}) {
  final double? value = raw is num
      ? raw.toDouble()
      : double.tryParse((raw ?? '').toString().trim());
  if (value == null || value.isNaN || value.isInfinite) return nullText;
  var text = value.toStringAsFixed(decimals);
  if (trimZeros && text.contains('.')) {
    text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  }
  return text;
}

List<Object?> limitRows(List<Object?> rows, int max) =>
    List<Object?>.unmodifiable(rows.take(max));

String _textOf(Map<String, Object?> row, String field) =>
    (row[field] ?? '').toString().trim();

double? _numberOf(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw is String) return double.tryParse(raw.trim());
  return null;
}

List<Map<String, Object?>> groupRows(
  List<Map<String, Object?>> rows, {
  required List<String> keyFields,
  String? nameField,
  bool ignoreWhitespace = false,
  bool unifyHyphens = false,
  String countAs = 'count',
  Map<String, String> sumFields = const {},
  String firstRowAs = 'row',
}) {
  final groups = <String, List<Map<String, Object?>>>{};
  for (final row in rows) {
    final parts = <String>[];
    for (final field in keyFields) {
      var text = _textOf(row, field);
      final nameKey = nameField == null || field == nameField;
      if (nameKey && ignoreWhitespace) text = normalizeRowKeyText(text);
      if (nameKey && unifyHyphens) {
        text = text.replaceAll(RegExp(r"[—–－]"), "-");
      }
      parts.add(text);
    }
    while (parts.isNotEmpty && parts.last.isEmpty) {
      parts.removeLast();
    }
    groups.putIfAbsent(jsonEncode(parts), () => []).add(row);
  }
  return [
    for (final entries in groups.values)
      _groupedRow(
        entries,
        keyFields: keyFields,
        countAs: countAs,
        sumFields: sumFields,
        firstRowAs: firstRowAs,
      ),
  ];
}

Map<String, Object?> _groupedRow(
  List<Map<String, Object?>> entries, {
  required List<String> keyFields,
  required String countAs,
  required Map<String, String> sumFields,
  required String firstRowAs,
}) {
  final first = entries.first;
  final reserved = {firstRowAs, countAs, ...sumFields.values};
  final row = <String, Object?>{
    firstRowAs: first,
    countAs: entries.length,
    for (final field in keyFields)
      if (!reserved.contains(field)) field: _textOf(first, field),
    for (final entry in sumFields.entries)
      entry.value: entries.fold<double>(
        0,
        (sum, item) => sum + (_numberOf(item[entry.key]) ?? 0),
      ),
  };
  return row;
}
