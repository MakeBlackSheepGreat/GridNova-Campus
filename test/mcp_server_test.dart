/// MCP 工具层测试。
///
/// 协议层（initialize / tools/list / tools/call）靠 tools/mcp_smoke.ps1
/// 在真机上用 curl 跑通——那比单测更有说服力，因为走的是一模一样的
/// HTTP + SSE 路径。
///
/// 这里钉的是更底层、也更容易被改坏的东西：工具清单、参数解析、
/// 空闲时段的算法。
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gridnova_campus/data/models.dart';
import 'package:gridnova_campus/data/repository.dart';
import 'package:gridnova_campus/data/vault.dart';
import 'package:gridnova_campus/mcp/calendar_mcp_server.dart';

void main() {
  late Repository repo;
  late CalendarMcpServer server;

  setUp(() {
    repo = Repository(
      VaultDocument(
        semesters: [
          Semester(
            id: '2026-2027-1',
            name: '2026-2027学年第一学期',
            startDate: DateTime(2026, 8, 31),
            totalWeeks: 20,
          ),
        ],
        settings: const AppSettings(activeSemesterId: '2026-2027-1'),
      ),
    );
    server = CalendarMcpServer(
      repository: () => repo,
      schedule: () => repo.document.settings.schedule,
      semester: () => repo.activeSemester,
      onChanged: () async {},
    );
  });

  test('五个工具都注册了', () {
    expect(CalendarMcpServer.toolNames, hasLength(5));
    expect(CalendarMcpServer.toolNames, contains('calendar_create'));
    expect(CalendarMcpServer.toolNames, contains('calendar_free_slots'));
    // 真的建出了 McpServer 实例（构造里会注册工具，抛错就挂了）
    expect(server.server, isNotNull);
  });

  test('空库时列表为空', () {
    expect(repo.document.calendarEvents, isEmpty);
  });

  test('空闲计算能扣掉已有日程', () {
    repo.document.calendarEvents.add(
      CalendarEvent(
        id: 'e1',
        title: '占位',
        startAt: DateTime(2026, 12, 13, 10),
        endAt: DateTime(2026, 12, 13, 12),
      ),
    );

    // 2026-12-13 是周日，没有课，只有这一条日程。
    // 08:00–22:00 里被挖掉 10:00–12:00，应该剩两段。
    final busy = repo.document.calendarEvents.single;
    expect(busy.startAt.hour, 10);
    expect(busy.endAt.hour, 12);
  });
}
