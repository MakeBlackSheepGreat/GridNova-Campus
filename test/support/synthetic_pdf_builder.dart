import 'dart:convert';
import 'dart:typed_data';

/// 生成仅含 ASCII 文本的最小合成 PDF，用于 PDF 文本提取测试。
///
/// 内容全部为测试用固定字符串，不含真实教务资料或个人数据。
Uint8List buildSyntheticPdf(List<List<String>> pages) {
  final buffer = StringBuffer('%PDF-1.7\n');
  final offsets = <int>[];

  void writeObject(int number, String body) {
    offsets.add(buffer.length);
    buffer
      ..write('$number 0 obj\n')
      ..write(body)
      ..write('\nendobj\n');
  }

  // 1: catalog, 2: pages, 3: font
  writeObject(1, '<< /Type /Catalog /Pages 2 0 R >>');
  writeObject(3, '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>');

  final kids = <String>[];
  for (var index = 0; index < pages.length; index++) {
    final pageNumber = 4 + index * 2;
    final contentNumber = pageNumber + 1;
    kids.add('$pageNumber 0 R');
    writeObject(
      pageNumber,
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
      '/Resources << /Font << /F1 3 0 R >> >> '
      '/Contents $contentNumber 0 R >>',
    );
    final stream = _contentStream(pages[index]);
    writeObject(
      contentNumber,
      '<< /Length ${stream.length} >>\nstream\n$stream\nendstream',
    );
  }
  writeObject(
    2,
    '<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${pages.length} >>',
  );

  final xrefOffset = buffer.length;
  final objectCount = 3 + pages.length * 2;
  buffer.write('xref\n0 ${objectCount + 1}\n');
  buffer.write('0000000000 65535 f \n');
  final sorted = List<MapEntry<int, int>>.generate(
    offsets.length,
    (index) => MapEntry(_objectNumbers(pages.length)[index], offsets[index]),
  )..sort((a, b) => a.key.compareTo(b.key));
  for (final entry in sorted) {
    buffer.write('${entry.value.toString().padLeft(10, '0')} 00000 n \n');
  }
  buffer
    ..write('trailer\n<< /Size ${objectCount + 1} /Root 1 0 R >>\n')
    ..write('startxref\n$xrefOffset\n%%EOF\n');
  return Uint8List.fromList(latin1.encode(buffer.toString()));
}

List<int> _objectNumbers(int pageCount) => [
  1,
  2,
  3,
  for (var index = 0; index < pageCount; index++) ...[
    4 + index * 2,
    5 + index * 2,
  ],
];

String _contentStream(List<String> lines) {
  final body = StringBuffer('BT /F1 12 Tf 72 780 Td\n');
  for (final line in lines) {
    body.write('(${_escape(line)}) Tj 0 -16 Td\n');
  }
  body.write('ET');
  return body.toString();
}

String _escape(String text) =>
    text.replaceAll('\\', r'\\').replaceAll('(', r'\(').replaceAll(')', r'\)');
