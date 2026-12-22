import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/core/campus_time.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/ui/widgets/timetable_image_export.dart';

final Uint8List _pngA = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);
final Uint8List _pngB = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

TimetableImageExportData _data({int selectedWeek = 9}) {
  return TimetableImageExportData(
    semester: Semester(
      id: 'term',
      name: '秋季学期',
      startDate: DateTime(2026, 9, 7),
      totalWeeks: 20,
    ),
    schedule: Schedule.defaults,
    courses: const {},
    sessions: const [],
    selectedWeek: selectedWeek,
  );
}

DateTime _clock() => DateTime(2026, 12, 15);

Future<void> _openDialog(
  WidgetTester tester,
  Widget dialog, {
  bool settle = true,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: ElevatedButton(
              onPressed: () =>
                  showDialog<void>(context: context, builder: (_) => dialog),
              child: const Text('打开预览'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('打开预览'));
  await tester.pump();
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 400));
  }
}

void main() {
  test('图片文件名在保存与分享间一致，并区分整学期与选中周', () {
    expect(
      timetableImageFileBaseName(
        semesterName: '秋季学期',
        scope: TimetableImageScope.semester,
        week: 9,
      ),
      '格新校园-秋季学期-整学期课表',
    );
    expect(
      timetableImageFileName(
        semesterName: '秋季学期',
        scope: TimetableImageScope.semester,
        week: 9,
        now: DateTime(2026, 12, 15),
      ),
      '格新校园-秋季学期-整学期课表-2026-12-15.png',
    );
    expect(
      timetableImageFileName(
        semesterName: '秋季学期',
        scope: TimetableImageScope.week,
        week: 9,
        now: DateTime(2026, 12, 15),
      ),
      '格新校园-秋季学期-第9周课表-2026-12-15.png',
    );
    expect(
      timetableImageFileName(
        semesterName: '2026/2027:第一学期',
        scope: TimetableImageScope.semester,
        week: 9,
        now: DateTime(2026, 12, 15),
      ),
      '格新校园-2026-2027-第一学期-整学期课表-2026-12-15.png',
    );
    expect(
      timetableImageShareText(
        semesterName: '秋季学期',
        scope: TimetableImageScope.semester,
        week: 9,
      ),
      '格新校园 · 秋季学期 · 整学期',
    );
    expect(
      timetableImageShareText(
        semesterName: '秋季学期',
        scope: TimetableImageScope.week,
        week: 9,
      ),
      '格新校园 · 秋季学期 · 第 9 周',
    );
  });

  testWidgets('横屏预览可滚动到保存和分享操作', (tester) async {
    await tester.binding.setSurfaceSize(const Size(740, 320));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _openDialog(
      tester,
      TimetableImageExportDialog(
        data: _data(selectedWeek: 9),
        renderer: (_, _, _, _) async => _pngA,
      ),
    );
    await tester.ensureVisible(find.text('系统分享'));
    await tester.pumpAndSettle();
    expect(find.text('系统分享').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('预览默认整学期，切到单周与显示选项后重新渲染', (tester) async {
    final calls = <(TimetableImageScope, bool, bool)>[];
    Future<Uint8List> render(
      TimetableImageScope scope,
      TimetableImageExportData data,
      bool showTeacher,
      bool showLocation,
    ) async {
      calls.add((scope, showTeacher, showLocation));
      return _pngA;
    }

    await _openDialog(
      tester,
      TimetableImageExportDialog(
        data: _data(selectedWeek: 9),
        renderer: render,
        clock: _clock,
      ),
    );

    expect(calls, [(TimetableImageScope.semester, false, false)]);
    expect(find.text('整学期'), findsOneWidget);
    expect(find.text('第 9 周'), findsOneWidget);

    await tester.tap(find.text('第 9 周'));
    await tester.pumpAndSettle();
    expect(calls.last, (TimetableImageScope.week, false, false));

    await tester.tap(find.text('显示教师姓名'));
    await tester.pumpAndSettle();
    expect(calls.last, (TimetableImageScope.week, true, false));

    await tester.tap(find.text('显示上课地点'));
    await tester.pumpAndSettle();
    expect(calls.last, (TimetableImageScope.week, true, true));
  });

  testWidgets('快速切换范围时丢弃过期渲染结果', (tester) async {
    final first = Completer<Uint8List>();
    final second = Completer<Uint8List>();
    var calls = 0;
    Future<Uint8List> render(
      TimetableImageScope scope,
      TimetableImageExportData data,
      bool showTeacher,
      bool showLocation,
    ) {
      calls++;
      return calls == 1 ? first.future : second.future;
    }

    await _openDialog(
      tester,
      TimetableImageExportDialog(data: _data(), renderer: render),
      settle: false,
    );
    expect(calls, 1);

    await tester.tap(find.text('第 9 周'));
    await tester.pump();
    expect(calls, 2);

    second.complete(_pngB);
    await tester.pump();
    await tester.pump();
    var image = tester.widget<Image>(find.byType(Image));
    expect((image.image as MemoryImage).bytes, same(_pngB));

    // 先发起的整学期渲染这时才返回，不应覆盖当前单周预览。
    first.complete(_pngA);
    await tester.pump();
    await tester.pump();
    image = tester.widget<Image>(find.byType(Image));
    expect((image.image as MemoryImage).bytes, same(_pngB));
  });

  testWidgets('保存取消保留预览，成功时关闭并提示，文件名随范围变化', (tester) async {
    final savedNames = <String>[];
    var attempts = 0;
    Future<String?> save({
      required String fileName,
      required Uint8List bytes,
    }) async {
      savedNames.add(fileName);
      attempts++;
      return attempts == 1 ? null : 'saved.png';
    }

    await _openDialog(
      tester,
      TimetableImageExportDialog(
        data: _data(selectedWeek: 9),
        renderer: (scope, data, teacher, location) async => _pngA,
        saver: save,
        clock: _clock,
      ),
    );

    await tester.tap(find.text('保存图片'));
    await tester.pumpAndSettle();
    expect(find.text('课表图片预览'), findsOneWidget);
    expect(find.text('课表图片已保存'), findsNothing);

    await tester.tap(find.text('第 9 周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('保存图片'));
    await tester.pumpAndSettle();

    expect(savedNames, [
      '格新校园-秋季学期-整学期课表-2026-12-15.png',
      '格新校园-秋季学期-第9周课表-2026-12-15.png',
    ]);
    expect(find.text('课表图片预览'), findsNothing);
    expect(find.text('课表图片已保存'), findsOneWidget);
  });

  testWidgets('保存异常时给出提示并可重试', (tester) async {
    var attempts = 0;
    Future<String?> save({
      required String fileName,
      required Uint8List bytes,
    }) async {
      attempts++;
      if (attempts == 1) throw StateError('disk full');
      return null;
    }

    await _openDialog(
      tester,
      TimetableImageExportDialog(
        data: _data(),
        renderer: (scope, data, teacher, location) async => _pngA,
        saver: save,
        clock: _clock,
      ),
    );

    await tester.tap(find.text('保存图片'));
    await tester.pumpAndSettle();
    expect(find.text('保存课表图片失败，请重试'), findsOneWidget);
    expect(find.text('课表图片预览'), findsOneWidget);

    await tester.tap(find.text('保存图片'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('保存课表图片失败，请重试'), findsNothing);
    expect(find.text('课表图片预览'), findsOneWidget);
  });

  testWidgets('分享取消与异常保留预览，成功时使用同一文件名和对应文案', (tester) async {
    final shared = <(String, String)>[];
    var step = 0;
    Future<TimetableImageShareOutcome> share({
      required Uint8List bytes,
      required String fileName,
      required String text,
    }) async {
      shared.add((fileName, text));
      step++;
      if (step == 1) return TimetableImageShareOutcome.dismissed;
      if (step == 2) throw StateError('share failed');
      return TimetableImageShareOutcome.success;
    }

    await _openDialog(
      tester,
      TimetableImageExportDialog(
        data: _data(selectedWeek: 9),
        renderer: (scope, data, teacher, location) async => _pngA,
        sharer: share,
        clock: _clock,
      ),
    );
    await tester.tap(find.text('第 9 周'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('系统分享'));
    await tester.pumpAndSettle();
    expect(find.text('课表图片预览'), findsOneWidget);
    expect(find.text('已打开系统分享面板'), findsNothing);

    await tester.tap(find.text('系统分享'));
    await tester.pumpAndSettle();
    expect(find.text('系统分享失败，可以保存 PNG 后通过其他应用发送'), findsOneWidget);
    expect(find.text('课表图片预览'), findsOneWidget);

    await tester.tap(find.text('系统分享'));
    await tester.pumpAndSettle();
    expect(shared.length, 3);
    for (final (fileName, text) in shared) {
      expect(fileName, '格新校园-秋季学期-第9周课表-2026-12-15.png');
      expect(text, '格新校园 · 秋季学期 · 第 9 周');
    }
    expect(find.text('课表图片预览'), findsNothing);
    expect(find.text('已打开系统分享面板'), findsOneWidget);
  });

  testWidgets('渲染中取消关闭对话框后，迟到的结果被忽略', (tester) async {
    final pending = Completer<Uint8List>();
    Future<Uint8List> render(
      TimetableImageScope scope,
      TimetableImageExportData data,
      bool showTeacher,
      bool showLocation,
    ) => pending.future;

    await _openDialog(
      tester,
      TimetableImageExportDialog(data: _data(), renderer: render),
      settle: false,
    );
    await tester.tap(find.text('取消'));
    await tester.pumpAndSettle();
    expect(find.text('课表图片预览'), findsNothing);

    pending.complete(_pngA);
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('课表图片预览'), findsNothing);
  });

  testWidgets('渲染异常显示错误并可重试', (tester) async {
    var calls = 0;
    Future<Uint8List> render(
      TimetableImageScope scope,
      TimetableImageExportData data,
      bool showTeacher,
      bool showLocation,
    ) async {
      calls++;
      if (calls == 1) throw StateError('render failed');
      return _pngA;
    }

    await _openDialog(
      tester,
      TimetableImageExportDialog(data: _data(), renderer: render),
    );

    expect(find.text('生成课表图片失败'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    await tester.tap(find.text('重试'));
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('生成课表图片失败'), findsNothing);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('窄屏下预览对话框不溢出且控件可用', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _openDialog(
      tester,
      TimetableImageExportDialog(
        data: _data(selectedWeek: 9),
        renderer: (scope, data, teacher, location) async => _pngA,
        clock: _clock,
      ),
    );

    expect(tester.takeException(), isNull);
    expect(find.text('课表图片预览'), findsOneWidget);
    expect(find.text('整学期'), findsOneWidget);
    expect(find.text('第 9 周'), findsOneWidget);
    expect(find.text('保存图片'), findsOneWidget);
    expect(find.text('系统分享'), findsOneWidget);

    await tester.tap(find.text('第 9 周'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('显示教师姓名'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
