/// P8 只读取数会话的受控 CDP 实现：只发固定 Runtime.evaluate 只读脚本。
library;

import 'dart:convert';

import '../agent/agent_types.dart';
import 'browser_tools.dart';
import 'cdp_client.dart';

class CdpBrowserReadSession implements BrowserReadSession {
  CdpBrowserReadSession(this.client);
  final CdpClient client;

  static const _snapshotExpression = r'''(() => {
    const clean = (s) => (s || '').replace(/\s+/g, ' ').trim();
    const body = document.body;
    if (!body) return {title: document.title || '', url: location.href, text: '', headings: [], links: []};
    return {
      title: document.title || '',
      url: location.href,
      text: clean(body.innerText || body.textContent).slice(0, 12000),
      headings: [...document.querySelectorAll('h1,h2,h3')].slice(0, 40).map((e) => clean(e.innerText || e.textContent).slice(0, 200)),
      links: [...document.querySelectorAll('a[href]')].slice(0, 80).map((a) => ({text: clean(a.innerText || a.textContent).slice(0, 120), href: a.href}))
    };
  })()''';

  @override
  Future<Map<String, Object?>> snapshot() => _evaluate(_snapshotExpression);

  @override
  Future<Map<String, Object?>> queryText(String selector) async {
    final safe = BrowserReadOnlyTools.validateSelector(selector);
    final quoted = jsonEncode(safe);
    return _evaluate(
      '(() => {const el = document.querySelector($quoted); return el ? {found: true, text: String(el.innerText || el.textContent || "").replace(/\\s+/g, " ").trim().slice(0, 4000)} : {found: false, text: ""};})()',
    );
  }

  @override
  Future<Map<String, Object?>> readTable(String selector) async {
    final safe = BrowserReadOnlyTools.validateSelector(selector);
    final quoted = jsonEncode(safe);
    return _evaluate(
      '(() => {const table = document.querySelector($quoted); if (!table) return {found: false, headers: [], rows: []}; const clean = (s) => String(s || "").replace(/\\s+/g, " ").trim().slice(0, 200); const headers = [...table.querySelectorAll("thead th")].slice(0, 20).map(clean); const rows = [...table.querySelectorAll("tbody tr")].slice(0, 50).map((tr) => [...tr.querySelectorAll("td")].slice(0, 20).map(clean)); return {found: true, headers, rows};})()',
    );
  }

  Future<Map<String, Object?>> _evaluate(String expression) async {
    try {
      final result = await client.send('Runtime.evaluate', {
        'expression': expression,
        'returnByValue': true,
        'awaitPromise': false,
      });
      if (result['exceptionDetails'] != null) {
        throw const AgentException('BROWSER_TOOL_FAILED', '浏览器只读取数失败，原始错误已隐藏');
      }
      final remote = result['result'];
      final value = remote is Map ? remote['value'] : null;
      if (value is Map) return value.cast<String, Object?>();
      throw const AgentException('BROWSER_TOOL_FAILED', '浏览器只读取数失败，原始错误已隐藏');
    } on AgentException {
      rethrow;
    } catch (_) {
      throw const AgentException('BROWSER_TOOL_FAILED', '浏览器只读取数失败，原始错误已隐藏');
    }
  }
}
