/// 把日程管理暴露成 MCP 工具，供应用外的 AI 调用。
///
/// ## 为什么是 MCP
///
/// 「让别的 AI 帮我校历排日程」这件事，缺的从来不是能力，是**接口**。
/// MCP（Model Context Protocol）就是那个接口：Claude Desktop、Cursor、
/// 以及各种支持 MCP 的客户端，只要填一个地址就能读写这里的日程。
///
/// ## 为什么走 HTTP 而不是 stdio
///
/// 标准 MCP 的桌面场景用 stdio：客户端启动一个子进程，通过标准输入输出
/// 通信。手机上做不到——没有「父进程给我一对管道」这种东西。
///
/// 所以用 Streamable HTTP：应用内起一个 HTTP 服务，客户端 POST 到 /mcp。
/// 桌面端同样适用（连 127.0.0.1）。
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:mcp_dart/mcp_dart.dart';

import '../core/campus_time.dart';
import '../data/models.dart';
import '../data/repository.dart';

/// 日程工具的 MCP 服务定义。
///
/// 只做数据操作，不含 UI、不含网络。上层 [McpHost] 负责把它挂到 HTTP 上。
class CalendarMcpServer {
  CalendarMcpServer({
    required this.repository,
    required this.schedule,
    required this.semester,
    required this.onChanged,
  });

  /// 数据源。每次工具调用都实时读，不缓存——外部 AI 刚写完就要能读到。
  final Repository Function() repository;

  /// 作息表，算空闲时段要用。
  final Schedule Function() schedule;

  /// 当前学期，用来把课程也算进「忙」的时间。
  final Semester? Function() semester;

  /// 数据被改动后的回调（落盘 + 通知 UI 刷新）。
  final Future<void> Function() onChanged;

  late final McpServer server = _build();

  /// 已注册的工具名。给测试用。
  @visibleForTesting
  static const List<String> toolNames = [
    'calendar_list',
    'calendar_create',
    'calendar_update',
    'calendar_delete',
    'calendar_free_slots',
  ];

  McpServer _build() {
    final s = McpServer(
      const Implementation(name: 'gridnova-campus', version: '1.0.0'),
      options: McpServerOptions(
        instructions: '格新校园的日程管理。可以创建、查询、修改、删除日程，'
            '也可以查某天有哪些空闲时段（已扣除课程）。',
      ),
    );

    _registerList(s);
    _registerCreate(s);
    _registerUpdate(s);
    _registerDelete(s);
    _registerFreeSlots(s);
    return s;
  }

  // ── 工具：查询 ────────────────────────────────────────────

  void _registerList(McpServer s) {
    s.registerTool(
      'calendar_list',
      title: '列出日程',
      description: '按时间范围列出日程。不传范围就返回最近 30 天。',
      inputSchema: ToolInputSchema(
        properties: {
          'from': JsonSchema.string(
            description: '起始日期，YYYY-MM-DD。可选。',
          ),
          'to': JsonSchema.string(
            description: '结束日期，YYYY-MM-DD。可选。',
          ),
        },
      ),
      callback: (args, extra) async {
        final now = DateTime.now();
        final from = _parseDay(args['from'] as String?) ??
            DateTime(now.year, now.month, now.day);
        final to = _parseDay(args['to'] as String?) ??
            from.add(const Duration(days: 30));

        final items = repository()
            .document
            .calendarEvents
            .where((e) =>
                !e.endAt.isBefore(from) &&
                !e.startAt.isAfter(DateTime(to.year, to.month, to.day, 23, 59)))
            .toList()
          ..sort((a, b) => a.startAt.compareTo(b.startAt));

        return _ok({
          'count': items.length,
          'events': items.map(_eventJson).toList(),
        });
      },
    );
  }

  // ── 工具：创建 ────────────────────────────────────────────

  void _registerCreate(McpServer s) {
    s.registerTool(
      'calendar_create',
      title: '新建日程',
      description: '创建一个日程。start 用 ISO 8601 本地时间，如 2026-12-09T11:00。',
      inputSchema: ToolInputSchema(
        properties: {
          'title': JsonSchema.string(description: '做什么'),
          'start': JsonSchema.string(description: '开始时间 YYYY-MM-DDTHH:mm'),
          'end': JsonSchema.string(description: '结束时间，可选，默认 1 小时后'),
          'location': JsonSchema.string(description: '地点，可选'),
          'remindBeforeMinutes': JsonSchema.integer(
            description: '提前多少分钟提醒。0 表示准时，不传则不提醒。',
          ),
        },
        required: ['title', 'start'],
      ),
      callback: (args, extra) async {
        final title = (args['title'] as String? ?? '').trim();
        if (title.isEmpty) return _err('title 不能为空');

        final start = _parseDateTime(args['start'] as String?);
        if (start == null) return _err('start 格式不对，应为 YYYY-MM-DDTHH:mm');

        final end = _parseDateTime(args['end'] as String?) ??
            start.add(const Duration(hours: 1));

        final repo = repository();
        final event = CalendarEvent(
          id: 'ce-${DateTime.now().microsecondsSinceEpoch}',
          title: title,
          startAt: start,
          endAt: end,
          location: _trimOrNull(args['location'] as String?),
          remindBeforeMinutes: (args['remindBeforeMinutes'] as num?)?.toInt(),
        );
        repo.document.calendarEvents.add(event);
        await onChanged();
        return _ok({'created': _eventJson(event)});
      },
    );
  }

  // ── 工具：修改 ────────────────────────────────────────────

  void _registerUpdate(McpServer s) {
    s.registerTool(
      'calendar_update',
      title: '修改日程',
      description: '按 id 修改日程。只改传进来的字段，没传的保持原样。',
      inputSchema: ToolInputSchema(
        properties: {
          'id': JsonSchema.string(description: '日程 id，从 calendar_list 拿'),
          'title': JsonSchema.string(description: '新标题'),
          'start': JsonSchema.string(description: '新开始时间'),
          'end': JsonSchema.string(description: '新结束时间'),
          'location': JsonSchema.string(description: '新地点'),
          'remindBeforeMinutes': JsonSchema.integer(description: '新的提醒分钟数'),
        },
        required: ['id'],
      ),
      callback: (args, extra) async {
        final id = args['id'] as String?;
        if (id == null) return _err('缺 id');

        final repo = repository();
        final idx = repo.document.calendarEvents.indexWhere((e) => e.id == id);
        if (idx < 0) return _err('找不到 id=$id 的日程');

        final old = repo.document.calendarEvents[idx];
        final start = _parseDateTime(args['start'] as String?) ?? old.startAt;
        var end = _parseDateTime(args['end'] as String?) ?? old.endAt;
        if (!end.isAfter(start)) end = start.add(const Duration(hours: 1));

        final updated = CalendarEvent(
          id: old.id,
          title: _trimOrNull(args['title'] as String?) ?? old.title,
          startAt: start,
          endAt: end,
          location: args.containsKey('location')
              ? _trimOrNull(args['location'] as String?)
              : old.location,
          remindBeforeMinutes: args.containsKey('remindBeforeMinutes')
              ? (args['remindBeforeMinutes'] as num?)?.toInt()
              : old.remindBeforeMinutes,
          note: old.note,
        );
        repo.document.calendarEvents[idx] = updated;
        await onChanged();
        return _ok({'updated': _eventJson(updated)});
      },
    );
  }

  // ── 工具：删除 ────────────────────────────────────────────

  void _registerDelete(McpServer s) {
    s.registerTool(
      'calendar_delete',
      title: '删除日程',
      description: '按 id 删除日程。',
      inputSchema: ToolInputSchema(
        properties: {
          'id': JsonSchema.string(description: '日程 id'),
        },
        required: ['id'],
      ),
      callback: (args, extra) async {
        final id = args['id'] as String?;
        if (id == null) return _err('缺 id');

        final repo = repository();
        final before = repo.document.calendarEvents.length;
        repo.document.calendarEvents.removeWhere((e) => e.id == id);
        if (repo.document.calendarEvents.length == before) {
          return _err('找不到 id=$id 的日程');
        }
        await onChanged();
        return _ok({'deleted': id});
      },
    );
  }

  // ── 工具：空闲时段 ────────────────────────────────────────

  void _registerFreeSlots(McpServer s) {
    s.registerTool(
      'calendar_free_slots',
      title: '查空闲时段',
      description: '查某一天有哪些空闲时段。会把课程和已有日程都算成「忙」。',
      inputSchema: ToolInputSchema(
        properties: {
          'date': JsonSchema.string(
            description: '查哪天，YYYY-MM-DD。不传就是今天。',
          ),
          'minMinutes': JsonSchema.integer(
            description: '最短空闲时长（分钟），默认 30。',
          ),
        },
      ),
      callback: (args, extra) async {
        final now = DateTime.now();
        final day = _parseDay(args['date'] as String?) ??
            DateTime(now.year, now.month, now.day);
        final minMin = (args['minMinutes'] as num?)?.toInt() ?? 30;

        final busy = <({DateTime from, DateTime to, String label})>[];

        // 课程
        final sem = semester();
        final repo = repository();
        if (sem != null) {
          final week = sem.weekOf(day);
          if (week > 0 && week <= sem.totalWeeks) {
            for (final session in repo.sessionsOf(sem.id)) {
              if (session.weekday != day.weekday) continue;
              if (!session.inWeek(week)) continue;
              final course = repo.courseById(session.courseId);
              final a = schedule().slotAt(session.startSlot);
              final b = schedule().slotAt(session.endSlot);
              final from = _at(day, a.start);
              final to = _at(day, b.end);
              if (from == null || to == null) continue;
              busy.add((
                from: from,
                to: to,
                label: course?.name ?? '课程',
              ));
            }
          }
        }

        // 日程
        for (final e in repo.document.calendarEvents) {
          if (e.endAt.isBefore(DateTime(day.year, day.month, day.day, 0, 0))) {
            continue;
          }
          if (e.startAt.isAfter(DateTime(day.year, day.month, day.day, 23, 59))) {
            continue;
          }
          busy.add((from: e.startAt, to: e.endAt, label: e.title));
        }

        busy.sort((a, b) => a.from.compareTo(b.from));

        // 在 08:00–22:00 之间找空档
        final dayStart = DateTime(day.year, day.month, day.day, 8);
        final dayEnd = DateTime(day.year, day.month, day.day, 22);
        final free = <Map<String, Object?>>[];
        var cursor = dayStart;
        for (final b in busy) {
          if (b.to.isBefore(dayStart) || b.from.isAfter(dayEnd)) continue;
          if (b.from.isAfter(cursor)) {
            _addIfEnough(free, cursor, b.from, minMin);
          }
          if (b.to.isAfter(cursor)) cursor = b.to;
        }
        if (cursor.isBefore(dayEnd)) {
          _addIfEnough(free, cursor, dayEnd, minMin);
        }

        return _ok({
          'date': _isoDay(day),
          'busy': [
            for (final b in busy)
              {
                'title': b.label,
                'from': _iso(b.from),
                'to': _iso(b.to),
              },
          ],
          'free': free,
        });
      },
    );
  }

  static void _addIfEnough(
    List<Map<String, Object?>> out,
    DateTime from,
    DateTime to,
    int minMinutes,
  ) {
    if (to.difference(from).inMinutes < minMinutes) return;
    out.add({
      'from': _iso(from),
      'to': _iso(to),
      'minutes': to.difference(from).inMinutes,
    });
  }

  // ── 序列化 ────────────────────────────────────────────────

  static Map<String, Object?> _eventJson(CalendarEvent e) => {
        'id': e.id,
        'title': e.title,
        'start': _iso(e.startAt),
        'end': _iso(e.endAt),
        if (e.location != null) 'location': e.location,
        if (e.remindBeforeMinutes != null)
          'remindBeforeMinutes': e.remindBeforeMinutes,
      };

  static String _iso(DateTime d) =>
      '${_isoDay(d)}T${d.hour.toString().padLeft(2, '0')}:'
      '${d.minute.toString().padLeft(2, '0')}';

  static String _isoDay(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDay(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    final m = RegExp(r'(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (m == null) return null;
    final y = int.tryParse(m.group(1)!);
    final mo = int.tryParse(m.group(2)!);
    final d = int.tryParse(m.group(3)!);
    if (y == null || mo == null || d == null) return null;
    if (mo < 1 || mo > 12 || d < 1 || d > 31) return null;
    return DateTime(y, mo, d);
  }

  static DateTime? _parseDateTime(String? s) {
    if (s == null || s.trim().isEmpty) return null;
    final day = _parseDay(s);
    if (day == null) return null;
    final tm = RegExp(r'[T\s](\d{1,2}):(\d{2})').firstMatch(s);
    final h = tm == null ? 9 : int.tryParse(tm.group(1)!) ?? 9;
    final mi = tm == null ? 0 : int.tryParse(tm.group(2)!) ?? 0;
    return DateTime(day.year, day.month, day.day, h.clamp(0, 23),
        mi.clamp(0, 59));
  }

  /// 把作息里的 "08:00" 套到某一天上。
  static DateTime? _at(DateTime day, String hhmm) {
    final p = hhmm.split(':');
    if (p.length < 2) return null;
    final h = int.tryParse(p[0]);
    final m = int.tryParse(p[1]);
    if (h == null || m == null) return null;
    return DateTime(day.year, day.month, day.day, h, m);
  }

  static String? _trimOrNull(String? s) {
    final t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  static CallToolResult _ok(Object data) => CallToolResult(
        content: [
          TextContent(
            text: const JsonEncoder.withIndent('  ').convert(data),
          ),
        ],
      );

  static CallToolResult _err(String message) => CallToolResult(
        content: [TextContent(text: message)],
        isError: true,
      );
}
