/// P1 声明式视图模型：仅允许宿主实现的有限节点与字段绑定。
library;

import 'dart:async';

import 'package:flutter/material.dart';

import '../../ui/breakpoints.dart';
import '../../ui/widgets/theme_page_kit.dart';
import '../contracts/plugin_manifest.dart';

part 'declarative_views_v2.dart';
part 'render/v2_render_context.dart';
part 'render/v2_render_style.dart';
part 'render/v2_content_renderers.dart';
part 'render/v2_style_renderers.dart';
part 'render/v2_composite_renderers.dart';
part 'render/v2_leaf_renderers.dart';
part 'render/v2_interaction_state.dart';

sealed class ViewNode {
  const ViewNode();
}

class ValueRef {
  const ValueRef.literal(this.literal) : field = null, template = null;
  const ValueRef.field(this.field) : literal = null, template = null;
  const ValueRef.template(this.template) : literal = null, field = null;
  final String? literal;
  final String? field;
  final String? template;

  String resolve([Map<String, Object?>? row]) {
    if (literal != null) return literal!;
    if (template != null) {
      return template!.replaceAllMapped(
        RegExp(r'\{\{([a-zA-Z][a-zA-Z0-9_]*)\}\}'),
        (match) {
          final value = row?[match[1]];
          return value is String || value is num || value is bool
              ? value.toString()
              : '';
        },
      );
    }
    final value = row?[field];
    if (value == null) return '';
    return value is String || value is num || value is bool
        ? value.toString()
        : '';
  }
}

class ListViewSpec extends ViewNode {
  const ListViewSpec({
    required this.bind,
    required this.emptyText,
    required this.item,
  });
  final String bind;
  final String emptyText;
  final ViewNode item;
}

class CardSpec extends ViewNode {
  const CardSpec({required this.title, this.subtitle, this.trailing});
  final ValueRef title;
  final ValueRef? subtitle;
  final ValueRef? trailing;
}

class TextSpec extends ViewNode {
  const TextSpec(this.value);
  final ValueRef value;
}

/// 一级菜单分组；items 是二级菜单项。整数 order 越小越靠前，同值保持声明顺序。
class MenuGroupSpec {
  const MenuGroupSpec({
    required this.title,
    required this.order,
    required this.items,
  });
  final String title;
  final int order;
  final List<String> items;
}

class MenuSpec extends ViewNode {
  const MenuSpec({required this.title, required this.groups});
  final String title;
  final List<MenuGroupSpec> groups;
}

class SourceSyncEntry {
  const SourceSyncEntry({
    required this.action,
    required this.sourceId,
    required this.enabledField,
    this.label,
    this.needsLoginAction,
  });

  final String action;
  final String sourceId;
  final String enabledField;
  final String? label;

  /// 该数据源登录失效时直接派发的动作 id（源级声明）。页面级
  /// [PageDefinition.needsLoginAction] 优先，此项用于「不同数据源登录入口不同」
  /// 的制品；两者都未声明时保持既有行为（只显示状态文案，不给按钮）。
  final String? needsLoginAction;
}

/// 页面级「只读自愈」动作声明。
///
/// 条件成立时宿主自动执行一次 [action]（来源标记为 `autoRun`），用于修复
/// 派生状态——例如重启后会话待复核时自动跑一次恢复登录流程。自动动作一律
/// 按只读处理：写回与数据源组会被动作层直接拒绝。
class V2PageAutoRunSpec {
  const V2PageAutoRunSpec({
    required this.action,
    required this.whenVar,
    this.whenEquals,
    this.minIntervalSeconds = 30,
  });

  /// 页面动作 id（必须已在本页 `actions` 中绑定）。
  final String action;

  /// 触发条件变量名：渲染数据里的字段。
  final String whenVar;

  /// 期望值；为 null 时按真值判定（true / 非空非 "0" 非 "false" 的字符串 / 非 0 数字）。
  final Object? whenEquals;

  /// 同一动作两次自动尝试的最小间隔（秒）。
  final int minIntervalSeconds;
}

class PageDefinition {
  const PageDefinition({
    required this.id,
    required this.title,
    required this.root,
    this.actions = const {},
    this.routes = const {},
    this.background,
    this.onLoad,
    this.onTick,
    this.tickSeconds,
    this.titleRef,
    this.titleSize,
    this.sourceSync = const {},
    this.actionFollowUps = const {},
    this.actionReloadOnLoad = const [],
    this.pullRefreshAction,
    this.listPadding,
    this.needsLoginAction,
    this.pullRefreshSkipField,
    this.autoRun = const [],
  });
  final String id;
  final String title;
  final ValueRef? titleRef;
  final double? titleSize;
  final ViewNode root;

  /// v2 可选页面背景 tone：warm 为校本暖色纸张底，缺省跟随宿主主题。
  final String? background;

  /// v2 可选：页面动作 id -> 插件 flows.json 中待执行流程 id。
  final Map<String, String> actions;

  /// v2 可选：页面内按钮动作 id -> 目标页面 id（纯页面内导航，不执行网络 flow）。
  final Map<String, String> routes;

  /// v2 可选：页面首次展示/切换进入时自动执行的动作 id（如本地统计计算）。
  final String? onLoad;

  /// v2 可选：页面停留期间按固定间隔自动执行的动作 id。
  final String? onTick;

  /// v2 可选：自动执行间隔，范围为 5..3600 秒。
  final int? tickSeconds;

  /// v2 可选：全局按钮动作 id -> 按启用顺序串行执行的数据源动作。
  final Map<String, List<SourceSyncEntry>> sourceSync;
  final Map<String, List<String>> actionFollowUps;
  final List<String> actionReloadOnLoad;

  /// v2 可选：下拉刷新触发的单个动作 id，须在 [actions] 或 [sourceSync] 中已绑定。
  final String? pullRefreshAction;

  /// v2 可选：页面级下拉刷新的静默跳过条件。
  ///
  /// 声明的页面变量为 false 时下拉什么都不做：不执行动作、不弹错误、也不装
  /// RefreshIndicator。基准里「下拉刷新开关关闭时下拉无反应」此前只能靠流程
  /// 断言失败中止，会顺带弹出错误提示。变量缺省或非布尔时按「不跳过」处理。
  final String? pullRefreshSkipField;
  final V2ListPadding? listPadding;

  /// 登录态失效时「重新登录」按钮派发的动作 id，须在 [actions] 或
  /// [sourceSync] 中已绑定；缺省时页面只显示同步状态文案，不渲染该按钮。
  final String? needsLoginAction;

  /// v2 可选：条件成立的只读自愈动作（最多 4 条）。
  final List<V2PageAutoRunSpec> autoRun;
}

class V2ListPadding {
  const V2ListPadding({
    this.left = 16,
    this.top = 8,
    this.right = 16,
    this.bottom = 0,
    this.bottomNav = true,
  });
  final double left;
  final double top;
  final double right;
  final double bottom;
  final bool bottomNav;
}

class DeclarativeViews {
  const DeclarativeViews._(this._pages);
  final Map<String, PageDefinition> _pages;

  PageDefinition? page(String id) => _pages[id];
  Iterable<String> get pageIds => _pages.keys;

  static DeclarativeViews parse(Object? input) {
    final doc = _obj(input, 'views');
    _keys(doc, const {'schemaVersion', 'pages'}, 'views');
    final schemaVersion = doc['schemaVersion'];
    if (schemaVersion != 1 && schemaVersion != 2) {
      throw const PluginFailure('VIEW_SCHEMA_UNSUPPORTED', '视图版本须为 1 或 2');
    }
    final rawPages = doc['pages'];
    if (rawPages is! Map || rawPages.isEmpty) {
      throw const PluginFailure('VIEW_INVALID', 'pages 须为非空对象');
    }
    final pages = <String, PageDefinition>{};
    for (final entry in rawPages.entries) {
      final id = entry.key.toString();
      if (!RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(id)) {
        throw const PluginFailure('VIEW_INVALID', '页面 id 无效');
      }
      final obj = _obj(entry.value, 'pages.$id');
      _keys(
        obj,
        schemaVersion == 2
            ? const {
                'title',
                'root',
                'actions',
                'routes',
                'background',
                'onLoad',
                'onTick',
                'tickSeconds',
                'titleSize',
                'sourceSync',
                'actionFollowUps',
                'actionReloadOnLoad',
                'pullRefreshAction',
                'listPadding',
                'needsLoginAction',
                'autoRun',
              }
            : const {'title', 'root'},
        'pages.$id',
      );
      final rawTitle = obj['title'];
      String title = '';
      ValueRef? titleRef;
      if (rawTitle is String) {
        final ref = _valueRef(rawTitle, 'pages.$id.title', required: true)!;
        if (ref.template != null) {
          titleRef = ref;
        } else {
          title = rawTitle;
        }
      } else if (schemaVersion == 2 && rawTitle is Map) {
        titleRef = _valueRef(rawTitle, 'pages.$id.title', required: true);
      } else {
        throw const PluginFailure('VIEW_INVALID', '页面标题无效');
      }
      if ((title.isEmpty && titleRef == null) || title.length > 64) {
        throw const PluginFailure('VIEW_INVALID', '页面标题无效');
      }
      final actions = <String, String>{};
      if (schemaVersion == 2 && obj['actions'] != null) {
        final rawActions = obj['actions'];
        if (rawActions is! Map || rawActions.length > 64) {
          throw PluginFailure('VIEW_INVALID', 'pages.$id.actions 须为不超过 64 项对象');
        }
        for (final action in rawActions.entries) {
          final key = _identifier(action.key.toString(), 'pages.$id.actions');
          actions[key] = _identifier(action.value, 'pages.$id.actions.$key');
        }
      }
      var count = 0;
      final root = _node(
        obj['root'],
        'pages.$id.root',
        0,
        () => ++count,
        schemaVersion as int,
      );
      final routes = <String, String>{};
      if (schemaVersion == 2 && obj['routes'] != null) {
        final rawRoutes = obj['routes'];
        if (rawRoutes is! Map || rawRoutes.length > 64) {
          throw const PluginFailure(
            'VIEW_INVALID',
            'pages.routes 须为不超过 64 项对象',
          );
        }
        for (final route in rawRoutes.entries) {
          final key = _identifier(route.key.toString(), 'pages.routes');
          routes[key] = _identifier(route.value, 'pages.routes.$key');
        }
      }
      String? background;
      if (schemaVersion == 2 && obj['background'] != null) {
        final rawBackground = obj['background'];
        if (rawBackground != 'warm' && rawBackground != 'surface') {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.\$id.background 仅支持 warm 或 surface',
          );
        }
        background = rawBackground as String;
      }
      double? titleSize;
      if (schemaVersion == 2 && obj['titleSize'] != null) {
        final rawTitleSize = obj['titleSize'];
        if (rawTitleSize is! num ||
            !rawTitleSize.isFinite ||
            rawTitleSize < 12 ||
            rawTitleSize > 28) {
          throw const PluginFailure(
            'VIEW_INVALID',
            'pages.titleSize 须为 12..28',
          );
        }
        titleSize = rawTitleSize.toDouble();
      }
      String? onTick;
      int? tickSeconds;
      if (schemaVersion == 2 &&
          (obj['onTick'] != null || obj['tickSeconds'] != null)) {
        if (obj['onTick'] == null || obj['tickSeconds'] == null) {
          throw const PluginFailure(
            'VIEW_INVALID',
            'pages.onTick 与 tickSeconds 须同时提供',
          );
        }
        onTick = _identifier(obj['onTick'], 'pages.$id.onTick');
        final rawSeconds = obj['tickSeconds'];
        if (rawSeconds is! int || rawSeconds < 5 || rawSeconds > 3600) {
          throw const PluginFailure(
            'VIEW_INVALID',
            'pages.tickSeconds 须为 5..3600 的整数',
          );
        }
        tickSeconds = rawSeconds;
      }
      final sourceSync = <String, List<SourceSyncEntry>>{};
      if (schemaVersion == 2 && obj['sourceSync'] != null) {
        final rawSourceSync = obj['sourceSync'];
        if (rawSourceSync is! Map || rawSourceSync.length > 64) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.sourceSync 须为不超过 64 项对象',
          );
        }
        for (final group in rawSourceSync.entries) {
          final groupAction = group.key.toString();
          if (groupAction.trim().isEmpty || groupAction.length > 128) {
            throw PluginFailure(
              'VIEW_INVALID',
              'pages.$id.sourceSync 动作 id 须为非空字符串',
            );
          }
          final rawEntries = group.value;
          if (rawEntries is! List ||
              rawEntries.isEmpty ||
              rawEntries.length > 16) {
            throw PluginFailure(
              'VIEW_INVALID',
              'pages.$id.sourceSync.$groupAction 须为 1..16 项数组',
            );
          }
          final entries = <SourceSyncEntry>[];
          for (var i = 0; i < rawEntries.length; i++) {
            final path = 'pages.$id.sourceSync.$groupAction[$i]';
            final item = _obj(rawEntries[i], path);
            _keys(item, const {
              'action',
              'sourceId',
              'enabledField',
              'label',
              'needsLoginAction',
            }, path);
            String requiredText(Object? value, String field) {
              if (value is String) {
                final trimmed = value.trim();
                if (trimmed.isNotEmpty && trimmed.length <= 128) {
                  return trimmed;
                }
              }
              throw PluginFailure('VIEW_INVALID', '$path.$field 须为非空字符串');
            }

            entries.add(
              SourceSyncEntry(
                action: requiredText(item['action'], 'action'),
                sourceId: requiredText(item['sourceId'], 'sourceId'),
                enabledField: requiredText(
                  item['enabledField'],
                  'enabledField',
                ),
                label: item['label'] == null
                    ? null
                    : requiredText(item['label'], 'label'),
                needsLoginAction: item['needsLoginAction'] == null
                    ? null
                    : requiredText(
                        item['needsLoginAction'],
                        'needsLoginAction',
                      ),
              ),
            );
          }
          sourceSync[groupAction] = List.unmodifiable(entries);
        }
      }
      final actionFollowUps = <String, List<String>>{};
      final rawFollowUps = obj['actionFollowUps'];
      if (schemaVersion == 2 && rawFollowUps != null) {
        if (rawFollowUps is! Map || rawFollowUps.length > 32) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.actionFollowUps 须为不超过 32 项对象',
          );
        }
        for (final entry in rawFollowUps.entries) {
          final action = _identifier(
            entry.key.toString(),
            'pages.$id.actionFollowUps',
          );
          final rawChain = entry.value;
          if (rawChain is! List || rawChain.isEmpty || rawChain.length > 8) {
            throw PluginFailure(
              'VIEW_INVALID',
              'pages.$id.actionFollowUps.$action 须为 1..8 项动作数组',
            );
          }
          final chain = <String>[];
          for (var i = 0; i < rawChain.length; i++) {
            final next = _identifier(
              rawChain[i],
              'pages.$id.actionFollowUps.$action[$i]',
            );
            if (next == action || !actions.containsKey(next)) {
              throw PluginFailure(
                'VIEW_INVALID',
                'pages.$id.actionFollowUps.$action 包含未绑定或非自引用动作 $next',
              );
            }
            chain.add(next);
          }
          actionFollowUps[action] = List.unmodifiable(chain);
        }
      }
      final reloadOnLoad = <String>[];
      final rawReload = obj['actionReloadOnLoad'];
      if (schemaVersion == 2 && rawReload != null) {
        if (rawReload is! List || rawReload.length > 32) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.actionReloadOnLoad 须为不超过 32 项数组',
          );
        }
        for (var i = 0; i < rawReload.length; i++) {
          final action = _identifier(
            rawReload[i],
            'pages.$id.actionReloadOnLoad[$i]',
          );
          if (!actions.containsKey(action)) {
            throw PluginFailure(
              'VIEW_INVALID',
              'pages.$id.actionReloadOnLoad 包含未绑定动作 $action',
            );
          }
          reloadOnLoad.add(action);
        }
      }
      String? pullRefreshAction;
      String? pullRefreshSkipField;
      final rawPullRefresh = obj['pullRefreshAction'];
      if (schemaVersion == 2 && rawPullRefresh != null) {
        String? skipField;
        // 兼容两种写法：动作 id 字符串（历史形态），或 {action, skipField}
        // 对象（需要静默跳过条件时用）。
        final rawPullAction = rawPullRefresh is Map
            ? _obj(rawPullRefresh, 'pages.$id.pullRefreshAction')
            : null;
        final Object? actionSource;
        if (rawPullAction != null) {
          _keys(rawPullAction, const {
            'action',
            'skipField',
          }, 'pages.$id.pullRefreshAction');
          actionSource = rawPullAction['action'];
          if (rawPullAction['skipField'] != null) {
            skipField = _identifier(
              rawPullAction['skipField'],
              'pages.$id.pullRefreshAction.skipField',
            );
          }
        } else {
          actionSource = rawPullRefresh;
        }
        final action = _identifier(actionSource, 'pages.$id.pullRefreshAction');
        if (!actions.containsKey(action) && !sourceSync.containsKey(action)) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.pullRefreshAction 须引用已绑定的动作或数据源组：$action',
          );
        }
        if (root is! V2ColumnSpec) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.pullRefreshAction 仅在页面根为 column 时可用',
          );
        }
        pullRefreshAction = action;
        pullRefreshSkipField = skipField;
      }
      // 分段级下拉动作的白名单：键在分段节点里已校验为分段文案，这里补「引用
      // 必须已绑定」这一条——节点解析拿不到页面 actions，跨节点校验只能放在这。
      for (final node in viewNodesOf(root)) {
        if (node is! V2SegmentedSpec) continue;
        if (node.pullRefreshActions.isEmpty) continue;
        if (root is! V2ColumnSpec) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id 分段下拉刷新仅在页面根为 column 时可用',
          );
        }
        for (final entry in node.pullRefreshActions.entries) {
          final segmentAction = entry.value.action;
          if (!actions.containsKey(segmentAction) &&
              !sourceSync.containsKey(segmentAction)) {
            throw PluginFailure(
              'VIEW_INVALID',
              'pages.$id.root 分段 ${entry.key} 的下拉动作须引用已绑定的动作或数据源组：$segmentAction',
            );
          }
        }
      }
      // 分段切换动作：同样要「已绑定」这一条跨节点校验。
      for (final node in viewNodesOf(root)) {
        if (node is! V2SegmentedSpec) continue;
        if (node.segmentActions.isEmpty) continue;
        for (final entry in node.segmentActions.entries) {
          if (!actions.containsKey(entry.value)) {
            throw PluginFailure(
              'VIEW_INVALID',
              'pages.$id.root 分段 ${entry.key} 的切换动作须引用已绑定的动作：${entry.value}',
            );
          }
        }
      }
      String? needsLoginAction;
      final rawNeedsLogin = obj['needsLoginAction'];
      if (schemaVersion == 2 && rawNeedsLogin != null) {
        final action = _identifier(rawNeedsLogin, 'pages.$id.needsLoginAction');
        if (!actions.containsKey(action) && !sourceSync.containsKey(action)) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.needsLoginAction 须引用已绑定的动作或数据源组：$action',
          );
        }
        needsLoginAction = action;
      }
      final autoRun = <V2PageAutoRunSpec>[];
      if (schemaVersion == 2 && obj['autoRun'] != null) {
        final rawAutoRun = obj['autoRun'];
        if (rawAutoRun is! List || rawAutoRun.isEmpty || rawAutoRun.length > 4) {
          throw PluginFailure(
            'VIEW_INVALID',
            'pages.$id.autoRun 须为 1..4 项数组',
          );
        }
        for (var i = 0; i < rawAutoRun.length; i++) {
          final autoPath = 'pages.$id.autoRun[$i]';
          final item = _obj(rawAutoRun[i], autoPath);
          _keys(item, const {
            'action',
            'whenVar',
            'whenEquals',
            'minIntervalSeconds',
          }, autoPath);
          final autoAction = _identifier(item['action'], '$autoPath.action');
          if (routes.containsKey(autoAction)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$autoPath.action 不能指向页面路由：$autoAction',
            );
          }
          if (sourceSync.containsKey(autoAction)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$autoPath.action 不能指向数据源组（会自动写回）：$autoAction',
            );
          }
          if (!actions.containsKey(autoAction)) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$autoPath.action 须引用本页已绑定的动作：$autoAction',
            );
          }
          final whenVar = _identifier(item['whenVar'], '$autoPath.whenVar');
          final whenEquals = item['whenEquals'];
          if (whenEquals != null &&
              whenEquals is! bool &&
              whenEquals is! num &&
              whenEquals is! String) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$autoPath.whenEquals 仅支持布尔、数字或字符串',
            );
          }
          var minIntervalSeconds = 30;
          if (item['minIntervalSeconds'] != null) {
            final rawInterval = item['minIntervalSeconds'];
            if (rawInterval is! int || rawInterval < 0 || rawInterval > 3600) {
              throw PluginFailure(
                'VIEW_INVALID',
                '$autoPath.minIntervalSeconds 须为 0..3600 的整数',
              );
            }
            minIntervalSeconds = rawInterval;
          }
          autoRun.add(
            V2PageAutoRunSpec(
              action: autoAction,
              whenVar: whenVar,
              whenEquals: whenEquals,
              minIntervalSeconds: minIntervalSeconds,
            ),
          );
        }
      }
      pages[id] = PageDefinition(
        id: id,
        title: title,
        titleRef: titleRef,
        titleSize: titleSize,
        root: root,
        actions: Map.unmodifiable(actions),
        routes: Map.unmodifiable(routes),
        background: background,
        onLoad: schemaVersion == 2 && obj['onLoad'] != null
            ? _identifier(obj['onLoad'], 'pages.$id.onLoad')
            : null,
        onTick: onTick,
        tickSeconds: tickSeconds,
        sourceSync: Map.unmodifiable(sourceSync),
        actionFollowUps: Map.unmodifiable(actionFollowUps),
        actionReloadOnLoad: List.unmodifiable(reloadOnLoad),
        pullRefreshAction: pullRefreshAction,
        listPadding: _parseListPadding(
          obj['listPadding'],
          'pages.$id.listPadding',
        ),
        needsLoginAction: needsLoginAction,
        pullRefreshSkipField: pullRefreshSkipField,
        autoRun: List.unmodifiable(autoRun),
      );
    }
    return DeclarativeViews._(Map.unmodifiable(pages));
  }

  static ViewNode _node(
    Object? input,
    String path,
    int depth,
    int Function() count,
    int schemaVersion,
  ) {
    if (depth > 12 || count() > 2048) {
      throw const PluginFailure('VIEW_LIMIT_EXCEEDED', '视图嵌套或节点超过上限');
    }
    final node = _obj(input, path);
    final type = node['type'];
    switch (type) {
      case 'list':
        _keys(node, const {'type', 'bind', 'emptyText', 'item'}, path);
        return ListViewSpec(
          bind: _identifier(node['bind'], '$path.bind'),
          emptyText: _textOr(node['emptyText'], '', '$path.emptyText'),
          item: _node(
            node['item'],
            '$path.item',
            depth + 1,
            count,
            schemaVersion,
          ),
        );
      case 'card':
        _keys(node, const {'type', 'title', 'subtitle', 'trailing'}, path);
        return CardSpec(
          title: _valueRef(node['title'], '$path.title', required: true)!,
          subtitle: _valueRef(
            node['subtitle'],
            '$path.subtitle',
            required: false,
          ),
          trailing: _valueRef(
            node['trailing'],
            '$path.trailing',
            required: false,
          ),
        );
      case 'menu':
        _keys(node, const {'type', 'title', 'groups'}, path);
        final title = _textOr(node['title'], '', '$path.title');
        final rawGroups = node['groups'];
        if (rawGroups is! List || rawGroups.isEmpty || rawGroups.length > 32) {
          throw PluginFailure('VIEW_INVALID', '$path.groups 须为 1..32 项数组');
        }
        final groups = <MenuGroupSpec>[];
        for (var gi = 0; gi < rawGroups.length; gi++) {
          final group = _obj(rawGroups[gi], '$path.groups.$gi');
          _keys(group, const {'title', 'order', 'items'}, '$path.groups.$gi');
          final groupTitle = _textOr(
            group['title'],
            '',
            '$path.groups.$gi.title',
          );
          if (groupTitle.isEmpty) {
            throw PluginFailure('VIEW_INVALID', '$path.groups.$gi.title 必填');
          }
          final order = group['order'] ?? 0;
          if (order is! int || order < -10000 || order > 10000) {
            throw PluginFailure('VIEW_INVALID', '$path.groups.$gi.order 须为整数');
          }
          final rawItems = group['items'];
          if (rawItems is! List || rawItems.isEmpty || rawItems.length > 64) {
            throw PluginFailure(
              'VIEW_INVALID',
              '$path.groups.$gi.items 须为 1..64 项数组',
            );
          }
          final ordered = <({int order, int seq, String label})>[];
          for (var ii = 0; ii < rawItems.length; ii++) {
            final Object? raw = rawItems[ii];
            String label;
            int itemOrder = 0;
            if (raw is String) {
              label = _textOr(raw, '', '$path.groups.$gi.items.$ii');
            } else {
              final item = _obj(raw, '$path.groups.$gi.items.$ii');
              _keys(item, const {
                'label',
                'order',
              }, '$path.groups.$gi.items.$ii');
              label = _textOr(
                item['label'],
                '',
                '$path.groups.$gi.items.$ii.label',
              );
              final rawOrder = item['order'] ?? 0;
              if (rawOrder is! int || rawOrder < -10000 || rawOrder > 10000) {
                throw PluginFailure(
                  'VIEW_INVALID',
                  '$path.groups.$gi.items.$ii.order 须为整数',
                );
              }
              itemOrder = rawOrder;
            }
            if (label.isEmpty) {
              throw PluginFailure(
                'VIEW_INVALID',
                '$path.groups.$gi.items.$ii 文本必填',
              );
            }
            ordered.add((order: itemOrder, seq: ii, label: label));
          }
          ordered.sort((a, b) {
            final by = a.order.compareTo(b.order);
            return by != 0 ? by : a.seq.compareTo(b.seq);
          });
          groups.add(
            MenuGroupSpec(
              title: groupTitle,
              order: order,
              items: List.unmodifiable([
                for (final item in ordered) item.label,
              ]),
            ),
          );
        }
        final indexed = [
          for (var i = 0; i < groups.length; i++)
            (order: groups[i].order, seq: i, group: groups[i]),
        ];
        indexed.sort((a, b) {
          final by = a.order.compareTo(b.order);
          return by != 0 ? by : a.seq.compareTo(b.seq);
        });
        return MenuSpec(
          title: title,
          groups: List.unmodifiable([for (final item in indexed) item.group]),
        );
      case 'text':
        _keys(node, const {'type', 'value'}, path);
        return TextSpec(
          _valueRef(node['value'], '$path.value', required: true)!,
        );
      default:
        if (schemaVersion >= 2) {
          return _parseV2Node(node, path, depth, count, '$schemaVersion');
        }
        throw PluginFailure('VIEW_TYPE_UNSUPPORTED', '未知视图节点：$type');
    }
  }
}

ValueRef? _valueRef(Object? input, String path, {required bool required}) {
  if (input == null) {
    if (required) throw PluginFailure('VIEW_INVALID', '$path 必填');
    return null;
  }
  if (input is String && input.length <= 256) {
    if (input.contains('{{') || input.contains('}}')) {
      final placeholder = RegExp(r'\{\{[a-zA-Z][a-zA-Z0-9_]{0,31}\}\}');
      final stripped = input.replaceAll(placeholder, '');
      if (stripped.contains('{{') || stripped.contains('}}')) {
        throw PluginFailure('VIEW_INVALID', '$path 模板变量无效');
      }
      return ValueRef.template(input);
    }
    return ValueRef.literal(input);
  }
  if (input is Map) {
    if (input.keys.length == 1 && input['field'] is String) {
      return ValueRef.field(input['field'] as String);
    }
  }
  throw PluginFailure('VIEW_INVALID', '$path 须为字符串或 {field: ...}');
}

String _identifier(Object? value, String path) {
  if (value is String && RegExp(r'^[a-z][a-zA-Z0-9]*$').hasMatch(value)) {
    return value;
  }
  throw PluginFailure('VIEW_INVALID', '$path 须为字段标识');
}

String _variableRef(Object? value, String path) {
  if (value is String && RegExp(r'^[a-z][a-zA-Z0-9_]{0,63}$').hasMatch(value)) {
    return value;
  }
  throw PluginFailure('VIEW_INVALID', '$path 须为变量名');
}

String _textOr(Object? value, String fallback, String path) {
  if (value == null) return fallback;
  if (value is String && value.length <= 128) return value;
  throw PluginFailure('VIEW_INVALID', '$path 须为不超过 128 字的文本');
}

Map<String, Object?> _obj(Object? value, String path) {
  if (value is Map<String, Object?>) return value;
  if (value is Map) {
    return value.map((key, item) => MapEntry(key.toString(), item));
  }
  throw PluginFailure('VIEW_INVALID', '$path 须为对象');
}

void _keys(Map<String, Object?> value, Set<String> allowed, String path) {
  final unknown = value.keys.where((key) => !allowed.contains(key)).toList();
  if (unknown.isNotEmpty) {
    throw PluginFailure('VIEW_INVALID', '$path 含未知字段：${unknown.join(', ')}');
  }
}

V2ListPadding? _parseListPadding(Object? raw, String path) {
  if (raw == null) return null;
  final obj = _obj(raw, path);
  _keys(obj, const {'left', 'top', 'right', 'bottom', 'bottomNav'}, path);
  double valueOf(String key, double fallback) {
    final value = obj[key];
    if (value == null) return fallback;
    if (value is! num || !value.isFinite || value < 0 || value > 96) {
      throw PluginFailure('VIEW_INVALID', '$path.$key 须为 0..96 数字');
    }
    return value.toDouble();
  }

  final bottomNav = obj['bottomNav'] ?? true;
  if (bottomNav is! bool) {
    throw PluginFailure('VIEW_INVALID', '$path.bottomNav 须为布尔值');
  }
  return V2ListPadding(
    left: valueOf('left', 16),
    top: valueOf('top', 8),
    right: valueOf('right', 16),
    bottom: valueOf('bottom', 0),
    bottomNav: bottomNav,
  );
}

/// 深度优先展开页面根下的所有节点（含容器子节点）。解析期做跨节点校验、
/// 渲染期按当前分段解析下拉动作都走这条路径，两边口径一致。
Iterable<ViewNode> viewNodesOf(ViewNode root) sync* {
  final pending = <ViewNode>[root];
  while (pending.isNotEmpty) {
    final node = pending.removeLast();
    yield node;
    pending.addAll(v2ContainedNodes(node));
  }
}
