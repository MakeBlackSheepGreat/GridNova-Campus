/// AI 指令解析与执行。
///
/// ## 设计取舍
///
/// 这里**不用大模型**。原因：
///
///   1. 需求是「结构化数据处理」——新建日历、查考试，意图空间很小；
///   2. 纯本地规则能做到 100% 离线、零延迟、零内存占用；
///   3. Needle 那类模型（26M/45M）虽然小，但要接原生推理引擎，
///      四端都要各自适配，收益不抵成本。
///
/// 所以：**规则解析为主，留好接口**。将来要接 Needle，只需替换
/// [AiCommand.parse] 的内部实现，上层 UI 不用动。
///
/// ## 支持的意图
///
///   * 新建日历事件：「明天下午三点开班会」
///   * 查最近考试：「下次考试是什么时候」
library;

import 'state/app_state.dart';

/// 意图类型。
enum AiKind {
  /// 新建日历事件。
  createEvent,

  /// 查最近考试。
  queryExam,

  /// 没听懂。
  unknown,
}

/// 一条解析好的指令。
class AiCommand {
  const AiCommand({
    required this.kind,
    this.title = '',
    this.detail = '',
    this.hint = '',
    this.eventTitle = '',
    this.startAt,
    this.endAt,
  });

  final AiKind kind;

  /// 卡片标题，如「新建日程」。
  final String title;

  /// 卡片正文，如「明天 15:00 · 开班会」。
  final String detail;

  /// 没听懂时的提示。
  final String hint;

  /// 事件标题。
  final String eventTitle;
  final DateTime? startAt;
  final DateTime? endAt;

  String get successText =>
      kind == AiKind.createEvent ? '已加入日历：$eventTitle' : '';
  String get failText => '没找到相关数据';

  /// 解析一句话。
  ///
  /// 规则按优先级匹配：先看是不是查询，再看是不是新建事件。
  static AiCommand parse(String raw, {DateTime? now}) {
    final text = raw.trim();
    if (text.isEmpty) return _unknown();

    final base = now ?? DateTime.now();

    // ── 查询类 ──
    if (_looksLikeExamQuery(text)) {
      return const AiCommand(
        kind: AiKind.queryExam,
        title: '查最近考试',
        detail: '点确认后显示下一次考试的时间地点',
      );
    }

    // ── 新建事件 ──
    final dt = _parseDateTime(text, base);
    if (dt != null) {
      final title = _extractEventTitle(text);
      final end = dt.add(const Duration(hours: 1));
      return AiCommand(
        kind: AiKind.createEvent,
        title: '新建日程',
        detail: '${_fmtDate(dt)} ${_fmtTime(dt)} – ${_fmtTime(end)}\n$title',
        eventTitle: title,
        startAt: dt,
        endAt: end,
      );
    }

    return _unknown();
  }

  static AiCommand _unknown() => const AiCommand(
        kind: AiKind.unknown,
        hint: '没听懂。试试「明天下午三点开班会」或「下次考试是什么时候」。\n'
            '目前只支持新建日程和查考试。',
      );

  // ── 意图识别 ──────────────────────────────────────────────

  static bool _looksLikeExamQuery(String t) {
    final hasExam = t.contains('考试') || t.contains('考') && t.contains('时间');
    final hasQuery = t.contains('什么时候') ||
        t.contains('几号') ||
        t.contains('哪天') ||
        t.contains('下次') ||
        t.contains('最近') ||
        t.contains('还有多久');
    return hasExam && hasQuery;
  }

  // ── 时间解析 ──────────────────────────────────────────────

  /// 从文本里解析出时间点。解析不出返回 null。
  ///
  /// 支持：今天/明天/后天/大后天、周一~周日/下周X、X月X日、
  ///      上午/下午/中午/晚上、X点/X点半/X点X分。
  static DateTime? _parseDateTime(String t, DateTime now) {
    var day = DateTime(now.year, now.month, now.day);
    var dayFound = false;

    // 相对日
    if (t.contains('大后天')) {
      day = day.add(const Duration(days: 3));
      dayFound = true;
    } else if (t.contains('后天')) {
      day = day.add(const Duration(days: 2));
      dayFound = true;
    } else if (t.contains('明天') || t.contains('明日')) {
      day = day.add(const Duration(days: 1));
      dayFound = true;
    } else if (t.contains('今天') || t.contains('今日')) {
      dayFound = true;
    }

    // 周几
    if (!dayFound) {
      final wm = RegExp(r'(下)?(?:周|星期|礼拜)([一二三四五六日天])').firstMatch(t);
      if (wm != null) {
        const map = {
          '一': 1, '二': 2, '三': 3, '四': 4, '五': 5, '六': 6, '日': 7, '天': 7
        };
        final target = map[wm.group(2)]!;
        final isNext = wm.group(1) != null;
        var delta = (target - now.weekday) % 7;
        if (delta == 0) delta = 7;
        if (isNext && delta < 7) delta += 7;
        day = day.add(Duration(days: delta));
        dayFound = true;
      }
    }

    // X月X日
    if (!dayFound) {
      final dm = RegExp(r'(\d{1,2})月(\d{1,2})[日号]').firstMatch(t);
      if (dm != null) {
        final m = int.parse(dm.group(1)!);
        final d = int.parse(dm.group(2)!);
        if (m >= 1 && m <= 12 && d >= 1 && d <= 31) {
          day = DateTime(now.year, m, d);
          // 已过的日期算明年
          if (day.isBefore(DateTime(now.year, now.month, now.day))) {
            day = DateTime(now.year + 1, m, d);
          }
          dayFound = true;
        }
      }
    }

    // 时间点
    final tm = RegExp(r'(\d{1,2})\s*[点:：时]\s*(半|\d{1,2})?').firstMatch(t);
    if (tm == null) {
      // 只有日期没有时间，默认早 9 点
      if (dayFound) return DateTime(day.year, day.month, day.day, 9);
      return null;
    }

    var hour = int.parse(tm.group(1)!);
    var minute = 0;
    final mm = tm.group(2);
    if (mm == '半') {
      minute = 30;
    } else if (mm != null) {
      minute = int.parse(mm);
    }

    // 上午/下午/晚上
    final isPm = t.contains('下午') ||
        t.contains('晚上') ||
        t.contains('傍晚') ||
        t.contains('夜');
    final isNoon = t.contains('中午');
    if (isPm && hour < 12) hour += 12;
    if (isNoon && hour < 12) hour += 12;
    if (hour > 23) hour = 23;
    if (minute > 59) minute = 0;

    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  /// 从文本里抽事件标题。
  ///
  /// 去掉时间词后剩下的就是标题；剩不下就用「日程」。
  static String _extractEventTitle(String t) {
    var s = t;
    // 去掉时间表达
    s = s.replaceAll(RegExp(r'(大后天|后天|明天|明日|今天|今日)'), '');
    s = s.replaceAll(RegExp(r'(下)?(?:周|星期|礼拜)[一二三四五六日天]'), '');
    s = s.replaceAll(RegExp(r'\d{1,2}月\d{1,2}[日号]'), '');
    s = s.replaceAll(RegExp(r'(上午|下午|中午|晚上|傍晚|凌晨|早上)'), '');
    s = s.replaceAll(RegExp(r'\d{1,2}\s*[点:：时]\s*(半|\d{1,2})?'), '');
    s = s.replaceAll(RegExp(r'^(要|去|有|安排|添加|新建|加个|加一个)+'), '');
    s = s.trim();
    if (s.isEmpty) return '日程';
    // 太长就截断
    return s.length > 20 ? '${s.substring(0, 20)}…' : s;
  }

  static String _fmtDate(DateTime d) {
    final today = DateTime.now();
    final t0 = DateTime(today.year, today.month, today.day);
    final d0 = DateTime(d.year, d.month, d.day);
    final diff = d0.difference(t0).inDays;
    if (diff == 0) return '今天';
    if (diff == 1) return '明天';
    if (diff == 2) return '后天';
    return '${d.month}/${d.day}';
  }

  static String _fmtTime(DateTime d) =>
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// 执行。
  Future<bool> execute(AppState state) async {
    switch (kind) {
      case AiKind.createEvent:
        return state.addCalendarEvent(
          title: eventTitle,
          startAt: startAt!,
          endAt: endAt!,
        );
      case AiKind.queryExam:
        return state.hasAnyExam;
      case AiKind.unknown:
        return false;
    }
  }
}
