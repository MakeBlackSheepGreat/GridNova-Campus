part of 'app_state.dart';

extension AppStateImportPart on AppState {
  /// 将声明式插件输出的中性记录映射为 FetchBundle，并预览或事务式写回。
  ///
  /// [dryRun] 默认 true：仅在文档深拷贝上试算合并并返回计数，不修改状态。
  /// dryRun=false 时调用 Repository.merge 并按 sourceId 替换该源旧数据；
  /// 若保险库保存失败则恢复全部快照字段并抛出 IMPORT_SAVE_FAILED。
  Future<DeclarativeWritebackResult> _applyDeclarativeImportImpl({
    required String sourceId,
    required Map<String, Object?> outputs,
    bool dryRun = true,
  }) async {
    final repo = _repository;
    if (repo == null || semester == null) {
      throw const DeclarativeImportException(
        'IMPORT_NOT_READY',
        '保险库尚未解锁或学期数据未加载',
      );
    }
    final bundle = DeclarativeImportMapper.fromOutputs(
      outputs,
      sourceId: sourceId,
    );
    if (dryRun) {
      final snapshot = VaultDocument.fromJson(
        (jsonDecode(jsonEncode(repo.document.toJson())) as Map)
            .cast<String, dynamic>(),
      );
      final report = Repository(snapshot).merge(bundle, sourceId: sourceId);
      return DeclarativeWritebackResult(
        addedCourses: report.addedCourses,
        addedSessions: report.addedSessions,
        addedGrades: report.addedGrades,
        addedExams: report.addedExams,
        updated: report.updated,
        dryRun: true,
        saved: false,
      );
    }
    final doc = repo.document;
    final before = VaultDocument.fromJson(
      (jsonDecode(jsonEncode(doc.toJson())) as Map).cast<String, dynamic>(),
    );
    final MergeReport report;
    try {
      report = repo.merge(bundle, sourceId: sourceId);
      doc.lastSuccessfulSyncAt = DateTime.now();
      notifyStateChanged();
      await _vault?.save();
    } catch (_) {
      _restoreDocumentAfterImport(doc, before);
      repo.invalidateIndex();
      _repository = Repository(doc);
      notifyStateChanged();
      throw const DeclarativeImportException(
        'IMPORT_SAVE_FAILED',
        '写回保存失败，已回滚到导入前状态',
      );
    }
    await rescheduleReminders();
    await _refreshCalendar();
    notifyStateChanged();
    return DeclarativeWritebackResult(
      addedCourses: report.addedCourses,
      addedSessions: report.addedSessions,
      addedGrades: report.addedGrades,
      addedExams: report.addedExams,
      updated: report.updated,
      dryRun: false,
      saved: true,
    );
  }

  void _restoreDocumentAfterImport(VaultDocument doc, VaultDocument before) {
    doc.lastSuccessfulSyncAt = before.lastSuccessfulSyncAt;
    doc.profile = before.profile;
    doc.pdfPlan = before.pdfPlan;
    doc.pdfPlanIssue = before.pdfPlanIssue;
    doc.settings = before.settings;
    doc.adjustmentHistory
      ..clear()
      ..addAll(before.adjustmentHistory);
    doc.semesters
      ..clear()
      ..addAll(before.semesters);
    doc.courses
      ..clear()
      ..addAll(before.courses);
    doc.sessions
      ..clear()
      ..addAll(before.sessions);
    doc.grades
      ..clear()
      ..addAll(before.grades);
    doc.exams
      ..clear()
      ..addAll(before.exams);
    doc.planCourses
      ..clear()
      ..addAll(before.planCourses);
    doc.planRequirements
      ..clear()
      ..addAll(before.planRequirements);
    doc.calendarEvents
      ..clear()
      ..addAll(before.calendarEvents);
  }
}
