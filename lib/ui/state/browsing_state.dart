import 'package:flutter/widgets.dart';

import '../../data/models.dart';

/// Short-lived navigation and filter state kept only for the current process.
class BrowsingState {
  final bucket = PageStorageBucket();

  int _tab = 0;

  /// 旧版可见页序号；直接写入时清除旧 id，按默认顺序解析，兼容旧入口与测试。
  int get tab => _tab;
  set tab(int value) {
    if (value != _tab) {
      _tab = value;
      tabId = null;
    }
  }

  /// 主导航贡献的稳定 id，例如 timetable / academics / hub / settings。
  String? tabId;
  String gradeQuery = '';
  int segment = 0;
  String? semesterId, gradeScope, examScope, typeFilter, sortBy;
  bool onlyFailed = false, collapsed = false, hideGrades = false;
}

typedef UpcomingClass = ({
  Course course,
  CourseSession session,
  Semester semester,
  int week,
  DateTime startsAt,
});
