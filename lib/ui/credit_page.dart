/// 学分修读进度。
///
/// ## 三种分类维度
///
/// 1. **课程性质**：必修 / 限选 / 任选
/// 2. **修读情况**：已修 / 在修 / 未修
/// 3. **建议修读学期**：2025-2026-1 … 2028-2029-2
///
/// 每个维度下面再挂一层筛选（比如选了「按性质」后，还能只筛必修）。
///
/// ## 数据来源
///
/// 全部课程来自教务系统「学业情况」页（gnmkdm=N105515）。
/// 建议修读学期取自 `JYXDXNMC` + `JYXDXQMC`——未修的课也有，
/// 所以能按学期铺开，而不是全堆在「未安排」里。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import 'breakpoints.dart';
import 'credit_model.dart';
import 'state/app_state.dart';
import '../fetch/adapter.dart' show SyncScope;
import 'theme.dart';
import 'widgets/captcha_dialog.dart';

Future<void> showCreditPage(BuildContext context) {
  return Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const CreditPage()));
}

/// 分类维度。
enum CreditGroupBy {
  /// 按课程性质：必修 / 限选 / 任选。
  nature('按性质'),

  /// 按修读情况：已修 / 在修 / 未修。
  status('按状态'),

  /// 按建议修读学期。
  semester('按学期');

  const CreditGroupBy(this.label);
  final String label;
}

class CreditPage extends StatefulWidget {
  const CreditPage({super.key});

  @override
  State<CreditPage> createState() => _CreditPageState();
}

class _CreditPageState extends State<CreditPage> {
  CreditGroupBy _groupBy = CreditGroupBy.nature;

  /// 二级筛选：具体选中哪一项。null = 全部。
  String? _filter;

  /// 切换分类维度时清掉二级筛选。
  void _setGroupBy(CreditGroupBy g) {
    if (g == _groupBy) return;
    setState(() {
      _groupBy = g;
      _filter = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('学分修读进度'),
        titleTextStyle: AppTheme.titleLarge.copyWith(fontSize: 19),
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: !state.hasPlan
          ? _buildEmpty()
          : ContentClamp(maxWidth: 760, child: _buildBody(state)),
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.school_outlined, size: 44, color: AppTheme.textTertiary),
            const SizedBox(height: 16),
            Text('还没有培养方案数据', style: AppTheme.title.copyWith(fontSize: 16)),
            const SizedBox(height: 8),
            Text(
              '在教务系统同步一次后，这里会显示培养方案的全部课程、\n'
              '已修学分与还差多少。',
              textAlign: TextAlign.center,
              style: AppTheme.caption.copyWith(
                height: 1.7,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(AppState state) {
    final all = state.planCourses;
    final summary = CreditSummary.from(all);

    // 当前维度下的分组
    final groups = _group(all);

    // 二级筛选选项
    final options = _filterOptions(groups);

    // 应用筛选后的列表
    final shown = _filter == null
        ? all
        : all.where((c) => _keyOf(c) == _filter).toList();

    // 按当前维度再分组显示
    final shownGroups = _group(shown);

    return ListView(
      padding: EdgeInsets.fromLTRB(
        Breakpoint.of(context).pagePadding,
        8,
        Breakpoint.of(context).pagePadding,
        40,
      ),
      children: [
        _OverviewCard(summary: summary),

        // 通识选修 5 学分。
        //
        // 这 5 学分不在培养方案的必修/选修统计里（教务系统只返回
        // 本专业计划课程），但毕业审核会查。之前模型写好了、界面
        // 一次没展示过，等于用户永远看不到自己还差这个。
        _GeneralRequirementCard(
          statuses: evaluateGeneralRequirements(
            state.school.generalRequirements,
            all,
          ),
        ),
        if (state.planRequirements.isNotEmpty) ...[
          const SizedBox(height: 10),
          _OfficialRequirementCard(requirements: state.planRequirements),
        ],
        const SizedBox(height: 16),

        // 一级：分类维度
        _Segmented(
          items: [for (final g in CreditGroupBy.values) (g.name, g.label)],
          selected: _groupBy.name,
          onSelect: (k) =>
              _setGroupBy(CreditGroupBy.values.firstWhere((g) => g.name == k)),
        ),

        // 二级：具体筛选项
        if (options.isNotEmpty) ...[
          const SizedBox(height: 9),
          _ChipRow(
            items: options,
            selected: _filter,
            onSelect: (k) => setState(() => _filter = k),
          ),
        ],

        const SizedBox(height: 18),

        // 课程列表
        for (final entry in shownGroups.entries) ...[
          // 「未安排」里堆了几十门，几乎一定是培养方案数据过期：
          // 教务系统给每门计划内课程都排了建议修读学期（任选课除外），
          // 应用里读到空值就会全归到这里。给个一键同步，别让用户
          // 只看到一个巨大的分组却不知道怎么办。
          if (entry.key == '未安排' && entry.value.length > 30)
            _StaleHint(count: entry.value.length),
          _GroupSection(
            title: entry.key,
            courses: entry.value,
            groupBy: _groupBy,
          ),
        ],

        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 40),
            child: Center(child: Text('这个筛选下没有课程', style: AppTheme.caption)),
          ),
      ],
    );
  }

  /// 按当前维度分组。返回有序的 map。
  Map<String, List<PlanCourse>> _group(List<PlanCourse> list) {
    final map = <String, List<PlanCourse>>{};
    for (final c in list) {
      map.putIfAbsent(_keyOf(c), () => []).add(c);
    }
    // 排序
    final keys = map.keys.toList()..sort(_compareKeys);
    return {for (final k in keys) k: map[k]!};
  }

  int _compareKeys(String a, String b) {
    switch (_groupBy) {
      case CreditGroupBy.nature:
        // 必修 → 限选 → 任选 → 其他
        const order = {'必修': 0, '限选': 1, '任选': 2};
        return (order[a] ?? 9).compareTo(order[b] ?? 9);
      case CreditGroupBy.status:
        const order = {'已修': 0, '在修': 1, '未修': 2};
        return (order[a] ?? 9).compareTo(order[b] ?? 9);
      case CreditGroupBy.semester:
        // 学期按时间正序（第一学期在前）
        if (a == '未安排') return 1;
        if (b == '未安排') return -1;
        return a.compareTo(b);
    }
  }

  /// 一门课在当前维度下属于哪一组。
  String _keyOf(PlanCourse c) {
    switch (_groupBy) {
      case CreditGroupBy.nature:
        final t = c.courseType ?? '';
        if (t.contains('必修')) return '必修';
        if (t.contains('限选')) return '限选';
        if (t.contains('任选')) return '任选';
        return t.isEmpty ? '其他' : t;
      case CreditGroupBy.status:
        return StudyStatus.of(c).label;
      case CreditGroupBy.semester:
        // 优先用建议修读学期——已修的课两个字段都有，
        // 但未修的课只有建议学期。用实际学期会把未修的课全归到「未安排」。
        return c.suggestedSemester ?? c.semesterName ?? '未安排';
    }
  }

  /// 二级筛选项：当前维度下所有的组名。
  List<(String?, String)> _filterOptions(Map<String, List<PlanCourse>> groups) {
    if (groups.length <= 1) return const [];
    return [
      (null, '全部'),
      for (final k in groups.keys) (k, '$k · ${groups[k]!.length}'),
    ];
  }
}

class _OfficialRequirementCard extends StatelessWidget {
  const _OfficialRequirementCard({required this.requirements});

  final List<PlanRequirement> requirements;

  @override
  Widget build(BuildContext context) {
    final visible = requirements
        .where((item) => (item.requiredCredit ?? 0) > 0)
        .toList(growable: false);
    if (visible.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 14, 15, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.rule_folder_outlined,
                size: 17,
                color: AppTheme.accent,
              ),
              const SizedBox(width: 8),
              Text('教务培养方案要求', style: AppTheme.title.copyWith(fontSize: 14)),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            '按教务系统同步的要求节点展示。课程替代和学分认定以学校审核结果为准。',
            style: AppTheme.caption.copyWith(
              fontSize: 10.5,
              height: 1.45,
              color: AppTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 8),
          for (final requirement in visible)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      requirement.name,
                      style: AppTheme.body.copyWith(fontSize: 12),
                    ),
                  ),
                  Text(
                    requirement.passed
                        ? '已满足'
                        : requirement.earnedCredit == null
                        ? '待教务核实'
                        : '已修 ${requirement.earnedCredit!.toStringAsFixed(1)} / '
                              '${requirement.requiredCredit!.toStringAsFixed(1)} 学分',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: requirement.passed
                          ? AppTheme.success
                          : AppTheme.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ── 总览 ────────────────────────────────────────────────

/// 学分概览：主指标 + 分段进度 + 次要指标，一张卡装完。
///
/// 之前是上下两张卡——上面四个等权数字（已修/需修/在修/还差），
/// 下面又来一遍「完成进度 29.5%」加进度条。同一组数字出现两次，
/// 四张脸一样大，看不出哪个是重点，还多占约 40px。
/// 通识选修学分要求卡片。
///
/// 学校要求通识选修合计 5 学分（国家安全教育 1 + 美育 2 + 其他任选 2）。
/// 这几项**不在培养方案数据里**——教务系统只返回本专业的计划课程，
/// 通识选修是全校任选，所以必须单独算。
///
/// 判定方式是关键词匹配（见 [GeneralRequirement.matchers]）。
/// 匹配不到的项显示 0 而不是假装满足——教务系统没有
/// 「这门课属于通识哪一类」的字段，匹配不到不代表没修。
class _GeneralRequirementCard extends StatelessWidget {
  const _GeneralRequirementCard({required this.statuses});

  final List<GeneralRequirementStatus> statuses;

  @override
  Widget build(BuildContext context) {
    if (statuses.isEmpty) return const SizedBox.shrink();

    final totalRequired = statuses.fold(0.0, (s, e) => s + e.required);
    final remaining = statuses.fold(0.0, (s, e) => s + e.remaining);
    final totalEarned = totalRequired - remaining;
    final allSatisfied = statuses.every((e) => e.satisfied);

    final hint = allSatisfied
        ? '通识选修学分已修满'
        : '距毕业还差 ${_fmtCredit(remaining)} 学分通识选修。'
              '教务系统不返回通识课分类，这里按课程名关键词认定；'
              '若与实际不符，把课程名反馈给开发者补规则。';

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  allSatisfied
                      ? Icons.check_circle_rounded
                      : Icons.school_outlined,
                  size: 17,
                  color: allSatisfied
                      ? AppTheme.success
                      : AppTheme.textSecondary,
                ),
                const SizedBox(width: 7),
                Text('通识选修', style: AppTheme.title.copyWith(fontSize: 14)),
                const Spacer(),
                Text(
                  '${_fmtCredit(totalEarned)} / ${_fmtCredit(totalRequired)}',
                  style: AppTheme.title.copyWith(
                    fontSize: 14,
                    color: allSatisfied
                        ? AppTheme.success
                        : AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < statuses.length; i++) ...[
              _GeneralRequirementRow(status: statuses[i]),
              if (i < statuses.length - 1) const SizedBox(height: 7),
            ],
            const SizedBox(height: 10),
            Text(
              hint,
              style: AppTheme.caption.copyWith(
                height: 1.55,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GeneralRequirementRow extends StatelessWidget {
  const _GeneralRequirementRow({required this.status});

  final GeneralRequirementStatus status;

  @override
  Widget build(BuildContext context) {
    final ok = status.satisfied;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 5),
          width: 6,
          height: 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: ok ? AppTheme.success : AppTheme.outline,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                status.name,
                style: AppTheme.caption.copyWith(
                  fontSize: 12.5,
                  color: AppTheme.textPrimary,
                ),
              ),
              // 课程名与要求项同名时不重复显示——
              // 「国家安全教育」下面再来一行「国家安全教育」毫无信息量。
              if (_evidence(status) != null)
                Text(
                  _evidence(status)!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.caption.copyWith(
                    fontSize: 10.5,
                    color: AppTheme.textTertiary,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${_fmtCredit(status.earned)} / ${_fmtCredit(status.required)}',
          style: AppTheme.caption.copyWith(
            fontSize: 12.5,
            color: ok ? AppTheme.success : AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

/// 学分显示：整数不带小数点，小数保留一位。
String _fmtCredit(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

/// 某要求项的「凭什么算这几分」证据行；没有可用证据时返回 null。
String? _evidence(GeneralRequirementStatus status) {
  final names = status.matchedCourses
      .where((n) => n != status.name)
      .toList(growable: false);
  return names.isEmpty ? null : names.join('、');
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.summary});

  final CreditSummary summary;

  @override
  Widget build(BuildContext context) {
    final reqTotal = summary.requiredTotal - summary.electiveTotal;
    final eleTotal = summary.electiveTotal;
    final reqEarned = summary.requiredEarned.clamp(0.0, reqTotal);
    final eleEarned = summary.electiveEarned.clamp(0.0, eleTotal);

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 主指标：已修 / 需修，右边百分比
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                summary.planEarned.toStringAsFixed(1),
                style: TextStyle(
                  fontSize: 30,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -1,
                  color: AppTheme.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '/ ${summary.requiredTotal.toStringAsFixed(1)}',
                style: AppTheme.caption.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textTertiary,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              Text(
                '${(summary.ratio * 100).toStringAsFixed(1)}%',
                style: TextStyle(
                  fontSize: 17,
                  height: 1,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.accent,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            '计划内已修 / 需修学分 · 累计已修 ${summary.earned.toStringAsFixed(1)}',
            style: AppTheme.caption.copyWith(
              fontSize: 12,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 11),

          // 分段进度条：必修 + 选修各自达成
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: SizedBox(
              height: 7,
              child: Row(
                children: [
                  _segment(reqEarned, AppTheme.accent),
                  _segment(
                    reqTotal - reqEarned,
                    AppTheme.accent.withValues(alpha: 0.2),
                  ),
                  _segment(eleEarned, AppTheme.success),
                  _segment(
                    eleTotal - eleEarned,
                    AppTheme.success.withValues(alpha: 0.2),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _LegendItem(
                color: AppTheme.accent,
                label: '必修',
                earned: summary.requiredEarned,
                total: reqTotal,
              ),
              const SizedBox(width: 18),
              _LegendItem(
                color: AppTheme.success,
                label: '选修',
                earned: summary.electiveEarned,
                total: eleTotal,
              ),
            ],
          ),

          // 次要指标：在修 / 还差，小字放最后一行
          const SizedBox(height: 12),
          Divider(height: 1, color: AppTheme.outline),
          const SizedBox(height: 10),
          Row(
            children: [
              _SmallStat(
                label: '在修',
                value: summary.ongoing > 0
                    ? summary.ongoing.toStringAsFixed(1)
                    : '0',
                color: AppTheme.success,
              ),
              const SizedBox(width: 24),
              _SmallStat(
                label: '还差',
                value: summary.remaining.toStringAsFixed(1),
                color: AppTheme.warning,
              ),
              // 这里原来写「共 earned + remaining + ongoing 学分」，
              // 但 remaining 本身已经包含 ongoing（193.5 - 57.0 = 136.5
              // 里就含在修的 27.8），再加一遍算出 221.25 这种假数字。
              // 总数上面「/ 193.5」已经写了，不重复。
            ],
          ),
        ],
      ),
    );
  }

  Widget _segment(double value, Color color) => Expanded(
    flex: (value * 10).round().clamp(0, 100000),
    child: Container(color: value > 0 ? color : Colors.transparent),
  );
}

/// 次要指标：小号「标签 + 值」。
class _SmallStat extends StatelessWidget {
  const _SmallStat({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Container(
          width: 5,
          height: 5,
          margin: const EdgeInsets.only(bottom: 4, right: 5),
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        Text(
          label,
          style: AppTheme.caption.copyWith(
            fontSize: 10.5,
            color: AppTheme.textTertiary,
          ),
        ),
        const SizedBox(width: 5),
        Text(
          value,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: color,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({
    required this.color,
    required this.label,
    required this.earned,
    required this.total,
  });

  final Color color;
  final String label;
  final double earned;
  final double total;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          '$label ${earned.toStringAsFixed(1)}/${total.toStringAsFixed(1)}',
          style: AppTheme.caption.copyWith(
            fontSize: 11,
            color: AppTheme.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ── 一级分类（分段控件）──────────────────────────────────

class _Segmented extends StatelessWidget {
  const _Segmented({
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  final List<(String, String)> items;
  final String selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainer,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: AppTheme.outline),
      ),
      child: Row(
        children: [
          for (final (key, label) in items)
            Expanded(
              child: GestureDetector(
                onTap: () => onSelect(key),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: selected == key
                        ? AppTheme.accent
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: AppTheme.caption.copyWith(
                      fontSize: 12,
                      fontWeight: selected == key
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: selected == key
                          ? Colors.white
                          : AppTheme.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── 二级筛选（chip 行）──────────────────────────────────

class _ChipRow extends StatelessWidget {
  const _ChipRow({
    required this.items,
    required this.selected,
    required this.onSelect,
  });

  /// (key, label)。key 为 null 表示「全部」。
  final List<(String?, String)> items;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (key, label) in items) ...[
            GestureDetector(
              onTap: () => onSelect(key),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: selected == key
                      ? AppTheme.accent.withValues(alpha: 0.14)
                      : Theme.of(context).colorScheme.surfaceContainer,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: selected == key ? AppTheme.accent : AppTheme.outline,
                  ),
                ),
                child: Text(
                  label,
                  style: AppTheme.caption.copyWith(
                    fontSize: 11.5,
                    fontWeight: selected == key
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: selected == key
                        ? AppTheme.accent
                        : AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 7),
          ],
        ],
      ),
    );
  }
}

// ── 分组区块 ────────────────────────────────────────────

class _GroupSection extends StatefulWidget {
  const _GroupSection({
    required this.title,
    required this.courses,
    required this.groupBy,
  });

  final String title;
  final List<PlanCourse> courses;
  final CreditGroupBy groupBy;

  @override
  State<_GroupSection> createState() => _GroupSectionState();
}

class _GroupSectionState extends State<_GroupSection> {
  /// 默认展开「未修」——那是用户最需要看的。
  late bool _open = widget.title == '未修';

  @override
  Widget build(BuildContext context) {
    final credit = widget.courses.fold(
      0.0,
      (s, c) => s + (c.credit ?? c.planCredit ?? 0),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.outline),
              ),
              child: Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: _dotColor(widget.title),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    widget.title,
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 7),
                  Text(
                    '${widget.courses.length} 门',
                    style: AppTheme.caption.copyWith(
                      fontSize: 10.5,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${credit.toStringAsFixed(1)} 分',
                    style: AppTheme.caption.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Icon(
                    _open
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: AppTheme.textTertiary,
                  ),
                ],
              ),
            ),
          ),
          if (_open) ...[
            const SizedBox(height: 6),
            for (final c in widget.courses) _CourseTile(course: c),
          ],
        ],
      ),
    );
  }

  Color _dotColor(String title) {
    if (title.contains('必修')) return AppTheme.accent;
    if (title.contains('限选')) return AppTheme.success;
    if (title.contains('任选')) return AppTheme.warning;
    if (title == '已修') return AppTheme.accent;
    if (title == '在修') return AppTheme.success;
    if (title == '未修') return AppTheme.warning;
    return AppTheme.textTertiary;
  }
}

class _CourseTile extends StatelessWidget {
  const _CourseTile({required this.course});

  final PlanCourse course;

  @override
  Widget build(BuildContext context) {
    final st = StudyStatus.of(course);
    final done = st == StudyStatus.completed;

    return Padding(
      padding: const EdgeInsets.only(bottom: 5, left: 6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: AppTheme.outline.withValues(alpha: 0.6)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          course.courseName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (course.courseType != null) ...[
                        const SizedBox(width: 5),
                        _Tag(
                          text: course.courseType!,
                          color: course.courseType!.contains('必修')
                              ? AppTheme.accent
                              : AppTheme.success,
                        ),
                      ],
                      if (!done) ...[
                        const SizedBox(width: 5),
                        _Tag(text: st.label, color: AppTheme.warning),
                      ],
                    ],
                  ),
                  if (course.category != null ||
                      course.suggestedSemester != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      [
                        if (course.suggestedSemester != null)
                          '建议 ${course.suggestedSemester}',
                        if (course.category != null) course.category!,
                      ].join(' · '),
                      style: AppTheme.caption.copyWith(
                        fontSize: 9.5,
                        color: AppTheme.textTertiary,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  (course.credit ?? 0).toStringAsFixed(1),
                  style: AppTheme.caption.copyWith(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: done ? AppTheme.textPrimary : AppTheme.textTertiary,
                  ),
                ),
                if (done && course.scoreText != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    course.scoreText!,
                    style: AppTheme.caption.copyWith(
                      fontSize: 10,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(3),
      ),
      child: Text(
        text,
        style: AppTheme.caption.copyWith(
          fontSize: 8.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}

/// 「未安排」分组的过期提示。
///
/// 只在数量异常多时出现（> 30 门）——少量未安排是正常的
/// （计划外课程、跨专业修读的课本来就没有建议学期）。
class _StaleHint extends StatefulWidget {
  const _StaleHint({required this.count});

  final int count;

  @override
  State<_StaleHint> createState() => _StaleHintState();
}

class _StaleHintState extends State<_StaleHint> {
  bool _busy = false;

  Future<void> _resync() async {
    final state = context.read<AppState>();
    setState(() => _busy = true);
    final outcome = await state.sync(
      scope: SyncScope.full,
      onCaptcha: (c) => showCaptchaDialog(context, c),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    final msg = outcome?.summary ?? state.statusMessage ?? '同步结束';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Container(
        padding: const EdgeInsets.fromLTRB(13, 11, 11, 11),
        decoration: BoxDecoration(
          color: AppTheme.warning.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.warning.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.warning),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '有 ${widget.count} 门课没有建议学期。教务系统其实给每门'
                '计划内课程都排了学期，这多半是本地数据过期——同步一次就好。',
                style: AppTheme.caption.copyWith(
                  fontSize: 10.5,
                  height: 1.55,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: _busy ? null : _resync,
              style: TextButton.styleFrom(
                minimumSize: const Size(0, 32),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                foregroundColor: AppTheme.warning,
              ),
              child: _busy
                  ? const SizedBox(
                      width: 13,
                      height: 13,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    )
                  : const Text('同步', style: TextStyle(fontSize: 12)),
            ),
          ],
        ),
      ),
    );
  }
}
