import '../data/vault.dart';

/// In-memory checkpoint for synchronous merge work that may fail to persist.
/// Restores the existing document object so repositories and UI references stay valid.
class SyncDocumentCheckpoint {
  SyncDocumentCheckpoint._(this._snapshot);

  final VaultDocument _snapshot;

  factory SyncDocumentCheckpoint.capture(VaultDocument document) =>
      SyncDocumentCheckpoint._(
        VaultDocument.fromJson(Map<String, dynamic>.from(document.toJson())),
      );

  void restore(VaultDocument document) {
    document.lastSuccessfulSyncAt = _snapshot.lastSuccessfulSyncAt;
    document.adjustmentHistory
      ..clear()
      ..addAll(_snapshot.adjustmentHistory);
    document.profile = _snapshot.profile;
    document.pdfPlan = _snapshot.pdfPlan;
    document.pdfPlanIssue = _snapshot.pdfPlanIssue;
    document.campus = _snapshot.campus;
    document.sources
      ..clear()
      ..addAll(_snapshot.sources);
    document.semesters
      ..clear()
      ..addAll(_snapshot.semesters);
    document.courses
      ..clear()
      ..addAll(_snapshot.courses);
    document.sessions
      ..clear()
      ..addAll(_snapshot.sessions);
    document.grades
      ..clear()
      ..addAll(_snapshot.grades);
    document.exams
      ..clear()
      ..addAll(_snapshot.exams);
    document.planCourses
      ..clear()
      ..addAll(_snapshot.planCourses);
    document.planRequirements
      ..clear()
      ..addAll(_snapshot.planRequirements);
    document.profilesBySource
      ..clear()
      ..addAll(_snapshot.profilesBySource);
    document.calendarEvents
      ..clear()
      ..addAll(_snapshot.calendarEvents);
    document.settings = _snapshot.settings;
  }
}
