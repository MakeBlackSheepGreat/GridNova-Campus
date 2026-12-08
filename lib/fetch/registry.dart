/// 适配器注册。
///
/// 新增一套教务系统只需在这里多一行 register，UI 与同步逻辑无需改动。
library;

import '../data/models.dart';
import 'adapter.dart';
import 'aexp.dart';
import 'jwglxt.dart';
import 'matrix.dart';

/// 注册本项目内置的全部适配器。重复调用是幂等的。
void registerBuiltinAdapters([AdapterRegistry? registry]) {
  final r = registry ?? AdapterRegistry.instance;
  if (!r.supports(SourceKind.jwglxt)) {
    r.register(SourceKind.jwglxt, JwglxtAdapter.new);
  }
  if (!r.supports(SourceKind.matrix)) {
    r.register(SourceKind.matrix, MatrixAdapter.new);
  }
  if (!r.supports(SourceKind.aexp)) {
    r.register(SourceKind.aexp, AexpAdapter.new);
  }
}

/// 新建数据源时的默认配置。凭据由统一身份认证统一管理，数据源只描述"抓哪个系统"。
SourceAccount defaultAccountFor(SourceKind kind, {String id = ''}) {
  return SourceAccount(
    id: id.isEmpty ? kind.name : id,
    kind: kind,
    label: kind.label,
    baseUrl: kind.defaultBaseUrl,
  );
}
