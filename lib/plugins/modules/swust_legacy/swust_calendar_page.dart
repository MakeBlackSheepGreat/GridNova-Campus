/// 西南科技大学校本工具（临时内置）：校历、放假与官网校历检查。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import 'calendar_fetcher.dart';
import 'campus_time_swust.dart';

class SwustCalendarPage extends StatefulWidget {
  const SwustCalendarPage({super.key});

  @override
  State<SwustCalendarPage> createState() => _SwustCalendarPageState();
}

class _SwustCalendarPageState extends State<SwustCalendarPage> {
  bool _checking = false;
  String? _status;
  List<CalendarTerm> _fetched = const [];

  @override
  void dispose() {
    super.dispose();
  }

  Future<void> _checkOfficial() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _status = null;
    });
    final fetcher = CalendarFetcher();
    try {
      final result = await fetcher.fetch().timeout(const Duration(seconds: 20));
      if (!mounted) return;
      setState(() {
        if (result == null) {
          _status = '官网校历暂时不可读，已保留内置校历。';
        } else if (result.updated && result.terms.isNotEmpty) {
          _fetched = result.terms;
          _status = '已读取官网校历 ${result.terms.length} 个学期（仅本次会话展示）。';
        } else {
          _status = '已检查官网校历，本次未发现新的学期条目。';
        }
      });
    } catch (_) {
      if (mounted) setState(() => _status = '检查失败，已保留内置校历；请检查网络后重试。');
    } finally {
      fetcher.dispose();
      if (mounted) setState(() => _checking = false);
    }
  }

  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final terms = swustCalendar.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    final holidays = List<SwustHoliday>.of(swustHolidays)
      ..sort((a, b) => a.start.compareTo(b.start));
    return Scaffold(
      appBar: AppBar(title: const Text('校历与放假（本地）')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: [
            const Text('以下为已核实的西南科技大学校历与节假日内置数据；仅记放假，不记教职工补班。'),
            const SizedBox(height: 8),
            for (final entry in terms)
              Card(
                child: ListTile(
                  title: Text(entry.key),
                  subtitle: Text(
                    '${entry.value.year}-${entry.value.month}-${entry.value.day} 起 · 共 ${entry.value.weeks} 周',
                  ),
                  leading: const Icon(Icons.event_available_outlined),
                ),
              ),
            const SizedBox(height: 10),
            Text('法定节假日', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            for (final h in holidays)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(h.name),
                trailing: Text(
                  h.start == h.end
                      ? _date(h.start)
                      : '${_date(h.start)} 至 ${_date(h.end)}',
                ),
              ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _checking ? null : _checkOfficial,
              icon: _checking
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.cloud_sync_outlined),
              label: Text(_checking ? '正在检查官网校历…' : '检查官网校历更新'),
            ),
            if (_status != null) ...[
              const SizedBox(height: 10),
              Text(_status!),
            ],
            if (_fetched.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('本次官网识别结果', style: Theme.of(context).textTheme.titleMedium),
              for (final t in _fetched)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(t.semesterId),
                  trailing: Text('${_date(t.startDate)} · ${t.weeks} 周'),
                ),
            ],
            const SizedBox(height: 12),
            const Text('官网校历来源：https://www.swust.edu.cn/11130/list.htm'),
          ],
        ),
      ),
    );
  }
}
