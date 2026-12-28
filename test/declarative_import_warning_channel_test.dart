import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/plugins/runtime/declarative_import.dart';

const String _sourceId = 'org.demo.warning.source';

Map<String, Object?> _course(String name) => {
  'semesterId': '2026-2027-1',
  'name': name,
};

void main() {
  test('合法空结果：confirmedEmpty 返回空 bundle 且不抛 IMPORT_EMPTY', () {
    final bundle = DeclarativeImportMapper.fromOutputs(const {
      'confirmedEmpty': true,
      'grades': <Object?>[],
    }, sourceId: _sourceId);
    expect(bundle.confirmedEmpty, isTrue);
    expect(bundle.isEmpty, isTrue);
    expect(bundle.warnings, isEmpty);
  });

  test('字符串 "true" 也认作 confirmedEmpty', () {
    final bundle = DeclarativeImportMapper.fromOutputs(const {
      'confirmedEmpty': 'true',
    }, sourceId: _sourceId);
    expect(bundle.confirmedEmpty, isTrue);
  });

  test('warning 通道：空结果 + warnings 不失败，文案按声明顺序进入 bundle', () {
    final bundle = DeclarativeImportMapper.fromOutputs(const {
      'courses': <Object?>[],
      'warnings': ['实验课表访问失败：已保留本地记录', '培养方案页面读取失败，请稍后全量同步'],
    }, sourceId: _sourceId);
    expect(bundle.isEmpty, isTrue);
    expect(bundle.confirmedEmpty, isFalse);
    expect(bundle.warnings, ['实验课表访问失败：已保留本地记录', '培养方案页面读取失败，请稍后全量同步']);
  });

  test('既没有记录也没有任何说明时仍然抛 IMPORT_EMPTY', () {
    expect(
      () => DeclarativeImportMapper.fromOutputs(const {
        'courses': <Object?>[],
      }, sourceId: _sourceId),
      throwsA(
        isA<DeclarativeImportException>().having(
          (error) => error.code,
          'code',
          'IMPORT_EMPTY',
        ),
      ),
    );
  });

  test('warnings 去空、去重、截断超长条目且有条数上限', () {
    final long = 'x' * 300;
    final warnings = DeclarativeImportMapper.warningsFrom({
      'warnings': [
        '  重复  ',
        '',
        42,
        '重复',
        long,
        for (var i = 0; i < 30; i++) '第 $i 条',
      ],
    });
    expect(warnings.first, '重复');
    expect(warnings[1].length, DeclarativeImportMapper.maxWarningLength + 1);
    expect(warnings[1].endsWith('…'), isTrue);
    expect(warnings.length, DeclarativeImportMapper.maxWarnings);
    expect(warnings.where((item) => item == '重复').length, 1);
  });

  test('单个字符串形式的 warnings 也接受', () {
    expect(
      DeclarativeImportMapper.warningsFrom(const {'warnings': '越权访问，已保留本地记录'}),
      ['越权访问，已保留本地记录'],
    );
  });

  test('planIssue 同时落入 pdfPlanIssue 与 warnings，供预览展示', () {
    final bundle = DeclarativeImportMapper.fromOutputs(const {
      'planIssue': '教务培养方案页面读取失败，请稍后全量同步',
      'courses': [
        {'semesterId': '2026-2027-1', 'name': '高等数学'},
      ],
    }, sourceId: _sourceId);
    expect(bundle.pdfPlanIssue, '教务培养方案页面读取失败，请稍后全量同步');
    expect(bundle.warnings, ['教务培养方案页面读取失败，请稍后全量同步']);
    expect(bundle.courses.single.name, '高等数学');
  });

  test('记录与 warning 并存：记录照常写回，warning 不吞掉数据', () {
    final bundle = DeclarativeImportMapper.fromOutputs({
      'courses': [_course('线性代数')],
      'warnings': ['矩阵成绩单入口读取失败：已保留上次成绩'],
    }, sourceId: _sourceId);
    expect(bundle.courses.single.name, '线性代数');
    expect(bundle.warnings.single, '矩阵成绩单入口读取失败：已保留上次成绩');
    expect(bundle.confirmedEmpty, isFalse);
  });

  test('declaresRecords 区分空结果与有记录', () {
    expect(DeclarativeImportMapper.declaresRecords(const {}), isFalse);
    expect(
      DeclarativeImportMapper.declaresRecords(const {
        'courses': <Object?>[],
        'grades': <Object?>[],
      }),
      isFalse,
    );
    expect(
      DeclarativeImportMapper.declaresRecords(const {
        'grades': [
          {'semesterId': '2026-2027-1', 'courseName': '高等数学'},
        ],
      }),
      isTrue,
    );
    expect(
      DeclarativeImportMapper.declaresRecords(const {
        'profile': {'name': '示例同学'},
      }),
      isTrue,
    );
  });
}
