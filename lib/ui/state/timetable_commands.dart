/// 课表周次导航命令。
class TimetableCommands {
  TimetableCommands({
    required int Function() selectedWeek,
    required void Function(int week) setSelectedWeek,
    required int Function() totalWeeks,
    required void Function() notify,
  }) : _selectedWeek = selectedWeek,
       _setSelectedWeek = setSelectedWeek,
       _totalWeeks = totalWeeks,
       _notify = notify;

  final int Function() _selectedWeek;
  final void Function(int week) _setSelectedWeek;
  final int Function() _totalWeeks;
  final void Function() _notify;

  void selectWeek(int week) {
    final w = week.clamp(1, _totalWeeks());
    if (w == _selectedWeek()) return;
    _setSelectedWeek(w);
    _notify();
  }

  void nextWeek() => selectWeek(_selectedWeek() + 1);

  void prevWeek() => selectWeek(_selectedWeek() - 1);
}
