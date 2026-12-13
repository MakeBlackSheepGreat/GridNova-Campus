import 'package:flutter/widgets.dart';

import '../../data/models.dart';

/// Short-lived navigation and filter state kept only for the current process.
class BrowsingState {
  final bucket = PageStorageBucket();
  int tab = 0;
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
