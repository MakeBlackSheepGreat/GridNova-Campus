part of 'app_state.dart';

extension AppStateSemesterPart on AppState {
  /// 回到「本周」。
  ///
  /// 如果当前查看的不是今天所在的学期，先切回那个学期再跳周次——
  /// 否则在历史学期点「回本周」会落到那个学期的最后一周
  /// （因为 currentWeek 会把超范围的周次 clamp 到 totalWeeks）。
  Future<void> goToCurrentWeek() async {
    final repo = _repository;
    final today = _semesterOfToday;

    if (repo != null && today != null && today.id != semester?.id) {
      await setActiveSemester(today.id);
      // setActiveSemester 已经把 _selectedWeek 设成新学期的当前周
      return;
    }

    selectWeek(currentWeek);
  }

  Future<void> setActiveSemester(String id) async {
    final repo = _repository;
    if (repo == null) return;
    final week = repo.currentWeek();
    final previousWeek = _selectedWeek;
    // 走单一提交事务：原来这里只 save 不回滚，保存失败后内存与磁盘分叉。
    final ok = await runCommit(() {
      repo.setActiveSemester(id);
      _selectedWeek = week;
    });
    if (!ok) {
      // 周次是纯界面状态，不在文档里，回滚后得自己退回去。
      _selectedWeek = previousWeek;
      notifyStateChanged();
    }
  }

  Future<void> updateSemester(Semester updated) async {
    final repo = _repository;
    if (repo == null) return;
    await runCommit(
      () {
        final list = repo.document.semesters;
        final idx = list.indexWhere((e) => e.id == updated.id);
        if (idx >= 0) {
          list[idx] = updated;
        } else {
          list.add(updated);
        }
        repo.invalidateIndex();
      },
      afterSuccess: () async {
        await rescheduleReminders();
        await _refreshCalendar();
      },
    );
  }
}
