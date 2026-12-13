import '../../platform/platform_bridge.dart';
import '../../sync/sync_engine.dart';
import 'browsing_state.dart';

/// Navigation, filters, and selected academic week for timetable-oriented pages.
class ScheduleUiState {
  BrowsingState browsing = BrowsingState();
  int selectedWeek = 1;
  int selectedDay = DateTime.now().weekday;
}

/// In-flight activity and its latest result for sync and account operations.
class SyncUiState {
  bool busy = false;
  SyncOutcome? lastSync;
  SyncProgress? progress;
}

/// Snapshot of reminder registration reported by Android.
class ReminderUiState {
  ReminderScheduleStatus scheduleStatus = ReminderScheduleStatus.unavailable;
}

/// Status shown while exporting or refreshing the device calendar.
class CalendarUiState {
  String? warning;
}

/// Short-lived account/authentication feedback.
class AccountUiState {
  String? statusMessage;
}

/// Transient presentation mode, intentionally kept outside the vault.
class AppearanceUiState {
  bool immersive = false;
}
