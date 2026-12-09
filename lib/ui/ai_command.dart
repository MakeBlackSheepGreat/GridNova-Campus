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

  /// 时间太含糊，要问一句。
  ///
  /// 「明天下午去抽个签」这种：日期清楚、时段清楚，但具体几点不知道。
  /// 以前规则会硬塞一个 14:00 了事——用户没得选，也没被告知系统替他
  /// 做了决定。改成问一句，比猜准。
  clarify,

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
    this.location,
    this.remindBeforeMinutes,
    this.startAt,
    this.endAt,
    this.clarifyQuestion,
    this.clarifyOptions = const [],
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

  /// 地点。抽不到时为 null——不猜，让用户在编辑器里补。
  final String? location;

  /// 提前多少分钟提醒。
  ///
  /// 用户没说就默认 15 分钟——「记下来」的目的多半是别忘，
  /// 默认不提醒等于建了个不会响的备忘录。
  final int? remindBeforeMinutes;

  final DateTime? startAt;

  /// [AiKind.clarify] 时要问的话，如「下午几点去抽签？」。
  final String? clarifyQuestion;

  /// 追问时给的快捷选项，如 ['14:00', '15:00', '16:00']。
  final List<String> clarifyOptions;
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
      final place = _extractLocation(text);
      final title = _extractEventTitle(text, place: place);
      final remind = _parseRemind(text);
      final end = dt.add(const Duration(hours: 1));
      final where = place == null ? '' : ' @$place';
      final bell = remind == null ? '' : '\n🔔 ${_remindText(remind)}';
      return AiCommand(
        kind: AiKind.createEvent,
        title: '新建日程',
        detail:
            '${_fmtDate(dt)} ${_fmtTime(dt)} – ${_fmtTime(end)}$where$bell\n$title',
        eventTitle: title,
        location: place,
        remindBeforeMinutes: remind,
        startAt: dt,
        endAt: end,
      );
    }

    return _unknown();
  }

  static AiCommand _unknown() => const AiCommand(
    kind: AiKind.unknown,
    hint:
        '没听懂。试试「明天下午三点开班会」或「下次考试是什么时候」。\n'
        '目前只支持新建日程和查考试。',
  );

  // ── 意图识别 ──────────────────────────────────────────────

  static bool _looksLikeExamQuery(String t) {
    final hasExam = t.contains('考试') || t.contains('考') && t.contains('时间');
    final hasQuery =
        t.contains('什么时候') ||
        t.contains('几号') ||
        t.contains('哪天') ||
        t.contains('下次') ||
        t.contains('最近') ||
        t.contains('还有多久');
    return hasExam && hasQuery;
  }

  /// 把「明天」「下周三」「12月9日」这类说法换算成具体日期。
  ///
  /// 专门给模型引擎用：日期算术不交给 0.5B 模型。
  /// 实测它会把「下周三」算成明天、「这周五」算成今天——
  /// 相对日期的推算是小模型的弱项，而这段代码是确定性的。
  static DateTime? resolveDay(String text, {DateTime? now}) {
    final dt = AiCommand._parseDateTime(text, now ?? DateTime.now());
    return dt == null ? null : DateTime(dt.year, dt.month, dt.day);
  }

  /// 把「明天下午3点」整句换算成具体时刻（日期 + 钟点）。
  ///
  /// 和 [resolveDay] 一样是给模型引擎用的：日期和钟点的**算术**都不交给
  /// 小模型。实测 0.5B 会把「下午3点」写成 13:00（把「下午」当成固定
  /// 偏移，忽略了「3点」）。
  static DateTime? resolveWhen(String text, {DateTime? now}) =>
      AiCommand._parseDateTime(text, now ?? DateTime.now());

  /// 这句话的时间够不够明确到能直接建日程。
  ///
  /// 「明天下午去抽个签」→ 假：知道下午，但不知道几点。
  /// 「明天下午三点去抽个签」→ 真：钟点明确。
  /// 「明天去抽个签」→ 真：没提时段，就按全天最早的 09:00，这是合理默认。
  ///
  /// 判断只看有没有「X点」这种钟点词，不看日期——日期清不清楚是另一回事。
  static bool hasVagueTime(String text) {
    // 钟点可能是阿拉伯数字（15:00、3点），也可能是中文数字（三点、十点）。
    // 只认 \d 的话「明天下午三点开班会」会被判成含糊，白白多问一句。
    final hasClock = RegExp(
      r'(\d{1,2}|[一二两三四五六七八九十]{1,3})\s*[点:：时]',
    ).hasMatch(text);
    if (hasClock) return false;
    // 「明早」「今早」不含「上午」三个字，但意思就是上午。日程语境里
    // 单独一个「早」几乎都是这个意思，直接算进去。
    const slots = ['上午', '早', '下午', '中午', '傍晚', '晚上'];
    return slots.any(text.contains);
  }

  /// 按原话里的时段给一组钟点选项，供追问时用。
  static List<String> timeOptionsFor(String text) {
    if (text.contains('上午') || text.contains('早')) {
      return const ['08:00', '09:00', '10:00', '11:00'];
    }
    if (text.contains('中午')) return const ['11:30', '12:00', '12:30', '13:00'];
    if (text.contains('下午')) return const ['14:00', '15:00', '16:00', '17:00'];
    if (text.contains('傍晚') || text.contains('晚上')) {
      return const ['18:00', '19:00', '20:00', '21:00'];
    }
    return const ['09:00', '14:00', '15:00', '19:00'];
  }

  // ── 时间解析 ──────────────────────────────────────────────

  /// 从文本里解析出时间点。解析不出返回 null。
  ///
  /// 支持：今天/明天/后天/大后天、周一~周日/下周X、X月X日、
  ///      上午/下午/中午/晚上、X点/X点半/X点X分。
  /// 把「7」「七」「十二」「二十」这类数字串转成整数。
  ///
  /// 只处理 0-59 这个范围——钟点和小分钟够了，再大的数字在这里
  /// 没有意义（「一百点」不是时间）。
  static int _cnToInt(String s, Map<String, int> digits) {
    if (RegExp(r'^\d+$').hasMatch(s)) return int.parse(s);
    if (s.isEmpty) return 0;
    // 「十二」「二十」「二十一」
    final idx = s.indexOf('十');
    if (idx >= 0) {
      final tens = idx == 0 ? 1 : (digits[s[0]] ?? 0);
      final ones = idx == s.length - 1 ? 0 : (digits[s[idx + 1]] ?? 0);
      return tens * 10 + ones;
    }
    return digits[s] ?? 0;
  }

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
    } else if (t.contains('明天') ||
        t.contains('明日') ||
        t.contains('明早') ||
        t.contains('明晚')) {
      // 「明早」「明晚」是明天，前面那条「明天」匹配不到它们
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
          '一': 1,
          '二': 2,
          '三': 3,
          '四': 4,
          '五': 5,
          '六': 6,
          '日': 7,
          '天': 7,
        };
        final target = map[wm.group(2)]!;
        final isNext = wm.group(1) != null;

        // 以「本周一」为基准算，不能用 (target - weekday) % 7 求偏移。
        //
        // 原来那套错得很系统：今天周三说「下周一」，
        //   delta = (1 - 3) % 7 = 5        → 已经指向下周一了
        //   isNext 再 +7                    → 变成下下周一（12/21）
        // 而「周三」（就是今天）因为 delta==0 被改成 7，也错成下周。
        //
        // 用本周一当锚点，delta 直接就是自然天数差，正负都说得通：
        //   「这周五」target=5 → 本周一+4 → 12/11
        //   「下周一」target=1 → 差 -2，isNext 补 7 → 12/14
        //   「周三」  target=3 → 差 0，就是今天
        final monday = now.subtract(Duration(days: now.weekday - 1));
        final targetDay = DateTime(
          monday.year,
          monday.month,
          monday.day,
        ).add(Duration(days: target - 1));
        var delta = targetDay.difference(day).inDays;
        if (isNext) {
          delta += 7;
        } else if (delta < 0) {
          // 「这周三」但本周三已经过了，按口语习惯指下周
          delta += 7;
        }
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
    //
    // 除了阿拉伯数字，还要认中文数字——「七点半」「九点」「三点开会」
    // 在口语里太常见了。之前 hasVagueTime 认得出中文数字、这里认不出，
    // 结果就是「能判断出时间含糊，但解析不出具体时间」，前后矛盾。
    final cnDigits = {
      '零': 0,
      '一': 1,
      '二': 2,
      '两': 2,
      '三': 3,
      '四': 4,
      '五': 5,
      '六': 6,
      '七': 7,
      '八': 8,
      '九': 9,
    };

    final tm = RegExp(
      r'(\d{1,2}|[一二两三四五六七八九十]{1,3})\s*[点:：时]\s*(半|\d{1,2})?',
    ).firstMatch(t);
    if (tm == null) {
      if (!dayFound) return null;
      // 只有日期、没有具体钟点。
      //
      // 原来一律给 9:00，于是「下周三之前找个下午把材料交了」被排到
      // 早上 9 点——「下午」这个信息被丢掉了。这里按时段给个合理默认。
      if (t.contains('晚上') || t.contains('傍晚') || t.contains('夜')) {
        return DateTime(day.year, day.month, day.day, 19);
      }
      if (t.contains('下午')) {
        return DateTime(day.year, day.month, day.day, 14);
      }
      if (t.contains('中午')) {
        return DateTime(day.year, day.month, day.day, 12);
      }
      return DateTime(day.year, day.month, day.day, 9);
    }

    var hour = _cnToInt(tm.group(1)!, cnDigits);
    var minute = 0;
    final mm = tm.group(2);
    if (mm == '半') {
      minute = 30;
    } else if (mm != null) {
      minute = _cnToInt(mm, cnDigits);
    }

    // 上午/下午/晚上
    final isPm =
        t.contains('下午') ||
        t.contains('晚上') ||
        t.contains('傍黑') ||
        t.contains('傍晚') ||
        t.contains('晚') ||
        t.contains('夜');
    final isNoon = t.contains('中午');
    if (isPm && hour < 12) hour += 12;
    if (isNoon && hour < 12) hour += 12;

    // 一个字面判断不够：中文里「三点开会」「五点碰一下」默认指下午，
    // 说「凌晨三点」才会明确讲凌晨。1-6 点没说时段就按下午走，
    // 7-11 点按上午——这是日常排日程的实际习惯。
    if (!isPm && !isNoon && hour >= 1 && hour <= 6) {
      hour += 12;
    }
    if (hour > 23) hour = 23;
    if (minute > 59) minute = 0;

    return DateTime(day.year, day.month, day.day, hour, minute);
  }

  // ── 提醒解析 ──────────────────────────────────────────────

  /// 用户明确说了「提前 N 分钟/小时提醒」才返回对应分钟数。
  ///
  /// 没说就返回 null——由调用方决定默认值（编辑器里是 15 分钟）。
  /// 这里不替用户假设，因为「不用提醒」也是常见选择。
  static int? _parseRemind(String t) {
    // 明确说不要提醒
    if (RegExp(r'不(用|要|需)?提醒').hasMatch(t) || t.contains('别提醒')) {
      return null;
    }

    // 提前 N 分钟 / N 小时 / N 天
    final m = RegExp(r'提前\s*(\d{1,3}|半)\s*(分钟|分|小时|钟头|天)').firstMatch(t);
    if (m != null) {
      final raw = m.group(1)!;
      final unit = m.group(2)!;
      final n = raw == '半' ? 0.5 : double.tryParse(raw);
      if (n == null || n <= 0) return null;
      final minutes = unit == '天'
          ? (n * 1440).round()
          : (unit == '小时' || unit == '钟头')
          ? (n * 60).round()
          : n.round();
      return minutes > 0 && minutes <= 7 * 1440 ? minutes : null;
    }

    // 「开会前提醒我」这种没给具体数字的，用默认 15 分钟。
    if (t.contains('提醒')) return 15;

    return null;
  }

  /// 提醒时长的中文说法。和编辑器里的文案保持一致。
  static String _remindText(int m) {
    if (m <= 0) return '准时提醒';
    if (m < 60) return '提前 $m 分钟提醒';
    if (m % 60 == 0) return '提前 ${m ~/ 60} 小时提醒';
    return '提前 ${m ~/ 60} 小时 ${m % 60} 分提醒';
  }

  // ── 地点解析 ──────────────────────────────────────────────

  /// 从文本里抽地点。抽不到返回 null。
  ///
  /// 中文没有词边界，纯规则做不到「正确分词」，所以这里只认三种
  /// **有明确信号**的写法，其余一律返 null 交给用户补：
  ///
  ///   1. `@东八` / `＠东八`  —— 显式标记，无歧义
  ///   2. `东八` / `西三` / `南苑`  —— 校内楼栋命名：方位 + 数字
  ///   3. `图书馆` / `体育馆` / `一食堂` / `东1-101`  —— 已知地点后缀
  ///
  /// 不猜的好处：抽错地点比抽不到更糟——用户在日历里看到「集合」
  /// 配一个错教室，可能真跑去那儿。
  /// 去除文本中的时间表达，得到干净的语料用于抽取地点和标题。
  static String _stripTimeWords(String raw) {
    var s = raw;
    s = s.replaceAll(RegExp(r'(大后天|后天|明天|明日|明早|明晚|今天|今日|今早|今晚)'), ' ');
    s = s.replaceAll(RegExp(r'(下)?(?:周|星期|礼拜)[一二三四五六日天]'), ' ');
    s = s.replaceAll(RegExp(r'\d{1,2}月\d{1,2}[日号]'), ' ');
    s = s.replaceAll(RegExp(r'(上午|下午|中午|晚上|傍晚|凌晨|早上|早|晚)'), ' ');
    s = s.replaceAll(
      RegExp(r'(\d{1,2}|[一二两三四五六七八九十]{1,3})\s*[点:：时]\s*(半|\d{1,2})?'),
      ' ',
    );
    s = s.replaceAll(RegExp(r'\d{1,2}[:：]\d{2}'), ' ');
    return s;
  }

  /// 从文本里抽地点。抽不到返回 null。
  ///
  /// 必须在剥离掉时间词之后匹配，否则「三点去二食堂」会被误匹配成「三点去二食堂」
  /// 导致地点包含时间词，标题也被破坏。
  /// 供模型引擎兜底用：从原话里抽地点。
  ///
  /// 小模型（尤其 FunctionGemma 270M）经常只吐 title，把 location 漏掉。
  /// 规则这段是确定性的，被单元测试钉死，所以模型漏了就用它补。
  static String? locationOf(String text) => _extractLocation(text);

  static String? _extractLocation(String raw) {
    // 1. @ 显式标记，最可靠
    final at = RegExp(r'[@＠]\s*([^\s，,。；;]{1,12})').firstMatch(raw);
    if (at != null) {
      final v = at.group(1)!.trim();
      if (v.isNotEmpty) return v;
    }

    // 剔除时间表达后的纯净字符串
    final t = _stripTimeWords(raw);

    // 2. 带数字的教室号或楼栋编号：如东1-101 / 东9-348 / 西三-302 / 东9 3-48
    final room = RegExp(
      r'([东南西北][一二三四五六七八九十\d]{1,2}(?:\s*[-－]\s*|\s+)\d+)',
    ).firstMatch(t);
    if (room != null) return room.group(1)!.replaceAll(RegExp(r'\s+'), '');

    // 3. 常见校内建筑及服务场所后缀
    const suffix =
        '图书馆|体育馆|教学楼|实验楼|食堂|操场|体育场|活动中心|'
        '宿舍|公寓|医务室|办公楼|行政楼|大门|广场|中心|报告厅|研习室|机房';

    // 优先匹配带介词的明确地点：去二食堂 / 在老图书馆 / 到东八
    final withPrep = RegExp(
      '(?:去|在|到|往|从|至)\\s*([\\u4e00-\\u9fa50-9a-zA-Z]{1,10}?(?:$suffix|[东南西北][一二三四五六七八九十\\d]{1,2}))',
    ).firstMatch(t);
    if (withPrep != null) return withPrep.group(1);

    // 4. 校内楼栋：方位 + 数字（东八 / 西三 / 南苑 这种）
    final block = RegExp(
      r'([东南西北][一二三四五六七八九十\d]{1,2}(?:栋|号楼|苑)?)',
    ).firstMatch(t);
    if (block != null) return block.group(1);

    // 5. 不带介词但单独出现的已知地点名词
    final barePlace = RegExp(
      '([\\u4e00-\\u9fa50-9a-zA-Z]{0,6}?(?:$suffix))',
    ).firstMatch(t);
    if (barePlace != null) {
      var v = barePlace.group(1)!.trim();
      v = v.replaceFirst(RegExp(r'^(去|在|到|往|从|至)+'), '');
      if (v.isNotEmpty && v.length >= 2) return v;
    }

    return null;
  }

  /// 从文本里抽事件标题。
  ///
  /// 去掉时间词、地点词、以及「去/在/到」这类介词后剩下的就是标题；
  /// 剩不下就用「日程」。
  static String _extractEventTitle(String t, {String? place}) {
    var s = t;
    // 先把地点整段刨掉，否则「东八抽签」会把地点留在标题里
    if (place != null && place.isNotEmpty) {
      s = s.replaceFirst(place, ' ');
    }
    // 去掉时间词
    s = _stripTimeWords(s);

    // 提醒表达也不能留在标题里，否则会变成「抽签提前30分钟提醒」。
    s = s.replaceAll(
      RegExp(r'，?\s*提前\s*(\d{1,3}|半)\s*(分钟|分|小时|钟头|天)\s*(提醒我?|叫我)?'),
      ' ',
    );
    s = s.replaceAll(RegExp(r'[，,]?\s*(不(用|要|需)?提醒|别提醒)(我)?'), ' ');
    s = s.replaceAll(RegExp(r'[，,]?\s*(到时候)?提醒我?一下?'), ' ');
    s = s.replaceAll(RegExp(r'[@＠]'), ' ');
    s = s.replaceAll(
      RegExp(r'^(要|去|在|到|往|从|有|安排|添加|新建|加个|加一个|帮我|提醒我|给我)+'),
      ' ',
    );
    s = s.replaceAll(RegExp(r'\s+'), ' ');
    s = s.trim();
    // 清除开头的常见动词介词残余
    s = s.replaceFirst(RegExp(r'^(去|在|到|往|从)+'), '').trim();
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
          location: location,
          remindBeforeMinutes: remindBeforeMinutes,
        );
      case AiKind.queryExam:
        return state.hasAnyExam;
      case AiKind.clarify:
        // 追问本身不执行任何操作——用户选完选项会重新解析一次。
        return false;
      case AiKind.unknown:
        return false;
    }
  }
}
