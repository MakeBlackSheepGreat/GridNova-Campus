/// 真机调试记录器（**仅 debug 版生效**）。
///
/// ## 为什么需要它
///
/// 教务系统的页面结构只能靠真实账号进去才看得到。开发机上拿不到登录后的数据，
/// 所以要让手机上的 debug 版把「每一次 HTTP 往返」原样落盘，再用 adb 拉回来分析。
///
/// ## 落到哪里
///
/// Android：
/// ```
/// /storage/emulated/0/Android/data/cn.gridnova.campus.debug/files/debug/
/// ```
/// 这是应用外部私有目录，**不需要任何存储权限**，且 `adb pull` 可直接读取。
///
/// 拉取命令：
/// ```
/// adb pull /storage/emulated/0/Android/data/cn.gridnova.campus.debug/files/debug ./debug-dump
/// ```
///
/// ## 安全边界
///
/// - 只在 `kDebugMode` 下启用，`buildType { release }` 里永远不挂载；
/// - 记录的是**明文**响应与 Cookie，方便分析，但因此 debug 版的 debug 目录
///   等价于一份明文会话，测试完应执行「清空调试数据」。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../net/session.dart';
import '../plugins/app_plugins.dart';

/// 单次记录的元信息。
class DebugEntry {
  const DebugEntry({
    required this.index,
    required this.at,
    required this.url,
    required this.statusCode,
    required this.fileName,
    required this.bytes,
  });

  final int index;
  final DateTime at;
  final String url;
  final int statusCode;
  final String fileName;
  final int bytes;

  String get shortUrl {
    final u = Uri.tryParse(url);
    if (u == null) return url;
    final q = u.query.isEmpty
        ? ''
        : '?${u.query.length > 40 ? '${u.query.substring(0, 40)}…' : u.query}';
    return '${u.host}${u.path}$q';
  }
}

class DebugRecorder {
  DebugRecorder._();

  /// 仅 debug 构建且插件 debug.fetchCapture 启用时才录制；默认隐藏。
  static bool get enabled => kDebugMode && fetchCaptureEnabled;

  /// 单条记录最大保存字节数，防止把几百 KB 的页面全写进去。
  static const int maxBodyBytes = 512 * 1024;

  static Directory? _dir;
  static int _seq = 0;
  static final List<DebugEntry> _entries = [];
  static final StreamController<DebugEntry> _controller =
      StreamController<DebugEntry>.broadcast();

  static Stream<DebugEntry> get stream => _controller.stream;
  static List<DebugEntry> get entries => List.unmodifiable(_entries);
  static Directory? get directory => _dir;
  static int get count => _entries.length;

  /// 初始化。在应用启动时调用一次。
  static Future<void> init() async {
    if (!enabled) return;
    try {
      Directory base;
      try {
        final ext = await getExternalStorageDirectory();
        base = ext ?? await getApplicationSupportDirectory();
      } catch (_) {
        base = await getApplicationSupportDirectory();
      }
      final dir = Directory('${base.path}${Platform.pathSeparator}debug');
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      _dir = dir;
      await _writeSessionInfo(dir);
    } catch (_) {
      _dir = null;
    }
  }

  /// 把会话钩子挂到 HTTP 会话上。
  static void attach(AcademicSession session) {
    if (!enabled) return;
    session.onResponse = (url, status, body, headers) {
      // 忽略二进制与超小响应，保留有价值的 HTML/JSON。
      final ct = headers['content-type'] ?? '';
      if (ct.startsWith('image/') ||
          ct.startsWith('audio/') ||
          ct.startsWith('video/')) {
        return;
      }
      recordHttp(url, status, body, headers);
    };
  }

  /// 记录一次 HTTP 响应。
  static Future<void> recordHttp(
    Uri url,
    int statusCode,
    String body,
    Map<String, String> headers,
  ) async {
    if (!enabled || _dir == null) return;
    try {
      _seq++;
      final at = DateTime.now();
      final host = url.host.replaceAll('.', '_');
      final pathPart = url.path
          .replaceAll('/', '_')
          .replaceAll(RegExp(r'[^\w\-_.]'), '')
          .replaceAll(RegExp(r'_+'), '_');
      final name =
          '${_pad(_seq)}_${statusCode}_$host${pathPart.isEmpty ? "_root" : pathPart}'
          '${url.query.isEmpty ? "" : "_q"}.log';

      final buffer = StringBuffer()
        ..writeln('# URL      : $url')
        ..writeln('# STATUS   : $statusCode')
        ..writeln('# TIME     : ${at.toIso8601String()}')
        ..writeln('# CT       : ${headers['content-type'] ?? '-'}')
        ..writeln('# SERVER   : ${headers['server'] ?? '-'}')
        ..writeln('# LOCATION : ${headers['location'] ?? '-'}')
        ..writeln('# ---- body ----');

      final bodyBytes = utf8.encode(body);
      if (bodyBytes.length > maxBodyBytes) {
        buffer.write(
          utf8.decode(bodyBytes.sublist(0, maxBodyBytes), allowMalformed: true),
        );
        buffer.writeln('\n\n# [TRUNCATED] 原始长度 ${bodyBytes.length} 字节');
      } else {
        buffer.write(body);
      }

      final file = File('${_dir!.path}${Platform.pathSeparator}$name');
      await file.writeAsString(buffer.toString(), flush: false);

      final entry = DebugEntry(
        index: _seq,
        at: at,
        url: url.toString(),
        statusCode: statusCode,
        fileName: name,
        bytes: bodyBytes.length,
      );
      _entries.insert(0, entry);
      if (_entries.length > 300) _entries.removeLast();
      if (!_controller.isClosed) _controller.add(entry);
    } catch (_) {
      // 记录失败绝不影响业务流程。
    }
  }

  /// 导出一份人类可读的会话摘要（含 Cookie，用于真机对联调）。
  static Future<File?> dumpSession(
    CookieJar jar, {
    String tag = 'session',
    Map<String, Object?>? extra,
  }) async {
    if (!enabled || _dir == null) return null;
    try {
      final buffer = StringBuffer()
        ..writeln('# $tag')
        ..writeln('# TIME: ${DateTime.now().toIso8601String()}')
        ..writeln()
        ..writeln('## Cookies (${jar.all.length})');
      for (final c in jar.all) {
        final exp = c.expires == null
            ? 'session'
            : c.expires!.toIso8601String();
        buffer.writeln(
          '- ${c.domain}${c.path}  ${c.name} = ${c.value}   [expires=$exp]',
        );
      }
      if (extra != null) {
        buffer
          ..writeln()
          ..writeln('## Extra')
          ..writeln(const JsonEncoder.withIndent('  ').convert(extra));
      }
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .substring(0, 19);
      final file = File(
        '${_dir!.path}${Platform.pathSeparator}000_${stamp}_$tag.txt',
      );
      await file.writeAsString(buffer.toString(), flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  /// 把一段结构化数据写成 JSON。
  static Future<void> recordJson(String tag, Object? value) async {
    if (!enabled || _dir == null) return;
    try {
      final stamp = DateTime.now()
          .toIso8601String()
          .replaceAll(':', '-')
          .substring(0, 19);
      final file = File(
        '${_dir!.path}${Platform.pathSeparator}000_${stamp}_$tag.json',
      );
      await file.writeAsString(
        const JsonEncoder.withIndent('  ').convert(value),
        flush: true,
      );
    } catch (_) {
      // 最佳努力：调试记录失败无所谓，忽略。
    }
  }

  /// 清空调试目录。
  static Future<void> clear() async {
    _entries.clear();
    _seq = 0;
    if (_dir == null) return;
    try {
      if (await _dir!.exists()) {
        await for (final e in _dir!.list()) {
          try {
            await e.delete(recursive: true);
          } catch (_) {
            // 最佳努力：失败不阻塞主流程，忽略。
          }
        }
      }
      await _writeSessionInfo(_dir!);
    } catch (_) {
      // 最佳努力：失败不阻塞主流程，忽略。
    }
  }

  /// 目录总大小（MB）。
  static Future<double> totalMegabytes() async {
    final d = _dir;
    if (d == null || !await d.exists()) return 0;
    var total = 0;
    await for (final e in d.list()) {
      if (e is File) {
        try {
          total += await e.length();
        } catch (_) {
          // 最佳努力：失败不阻塞主流程，忽略。
        }
      }
    }
    return total / (1024 * 1024);
  }

  static Future<void> _writeSessionInfo(Directory dir) async {
    try {
      final f = File('${dir.path}${Platform.pathSeparator}000_README.txt');
      await f.writeAsString(
        'GridNova Campus 调试快照\n'
        '==================\n\n'
        '目录：${dir.path}\n'
        '生成：${DateTime.now().toIso8601String()}\n\n'
        '拉取到开发机：\n'
        '  adb pull ${dir.path} ./debug-dump\n\n'
        '文件说明：\n'
        '  001_200_jwxt_xxx.log   一次 HTTP 往返的原始响应（含请求头元信息）\n'
        '  000_<时间>_session.txt  当前会话的全部 Cookie\n'
        '  000_<时间>_*.json       结构化调试数据\n\n'
        '注意：本目录包含明文会话信息，仅用于本地调试，测试完请清空。\n',
        flush: true,
      );
    } catch (_) {
      // 最佳努力：失败不阻塞主流程，忽略。
    }
  }

  static String _pad(int v) => v.toString().padLeft(4, '0');
}
