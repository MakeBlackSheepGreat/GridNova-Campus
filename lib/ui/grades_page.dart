/// 成绩页：从课表辐射出的第一个能力。
library;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../data/models.dart';
import '../data/repository.dart';
import '../school/degree_courses.dart';
import 'state/app_state.dart';
import '../fetch/adapter.dart' show SyncScope;
import 'exams_page.dart';
import 'credit_model.dart';
import 'grade_analytics.dart';
import 'credit_page.dart';
import 'breakpoints.dart';
import 'theme.dart';
import 'widgets/glass.dart';
import 'widgets/captcha_dialog.dart';
import 'widgets/empty_state.dart';
import 'home_page.dart';
import 'widgets/home_intent.dart';

/// 满绩。
///
/// 西南科技大学是五分制：单科绩点 = 分数 / 10 - 5（60 分及格对应 1.0，
/// 100 分对应 5.0）。`GradeRecord.effectiveGradePoint` 的换算和 clamp
/// 上限都已经是 5.0，只有这里显示的上限写错过成 4.0——
/// 绩点 4.8 的课挂在「/ 4.0」下面，看着像数据错了。
const double kMaxGpa = 5.0;

class GradesPage extends StatefulWidget {
  const GradesPage({super.key});

  @override
  State<GradesPage> createState() => _GradesPageState();
}

class _GradesPageState extends State<GradesPage> {
  final _search = TextEditingController();
  late final BrowsingState _view = context.read<AppState>().browsing;
  String get _query => _search.text;

  @override
  void initState() {
    super.initState();
    _search.text = _view.gradeQuery;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// 判断一条成绩是否属于某个性质分类。
  ///
  /// 教务的 courseType 有「必修 / 选修 / 任选 / 限选」等写法，
  /// 这里做包含匹配，避免因为多一个字就漏掉。
  bool _matchType(GradeRecord g, String type) {
    final t = '${g.courseType ?? ''}${g.nature ?? ''}';
    switch (type) {
      case '必修':
        return t.contains('必修');
      case '限选':
        return t.contains('限选');
      case '任选':
        return t.contains('任选');
      case '体育':
        return g.courseName.contains('体育');
      default:
        return true;
    }
  }

  /// 按当前排序方式排一遍。
  ///
  /// 用稳定排序（List.sort 在 Dart 里不保证稳定，但这里元素是
  /// 独立的成绩记录，同分时顺序变化不影响阅读）。
  List<GradeRecord> _applySort(List<GradeRecord> list) {
    switch (_view.sortBy) {
      case 'credit':
        return [...list]..sort((a, b) {
          final x = a.credit ?? 0, y = b.credit ?? 0;
          return y.compareTo(x); // 学分高的在前
        });
      case 'score':
        return [...list]..sort((a, b) {
          final x = a.score ?? -1, y = b.score ?? -1;
          return y.compareTo(x); // 分数高的在前
        });
      case 'gpa':
        return [...list]..sort((a, b) {
          final x = a.gradePoint ?? -1, y = b.gradePoint ?? -1;
          return y.compareTo(x); // 绩点高的在前
        });
      default:
        return list;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = context.read<AppState>();
    context.select(
      (AppState s) => (s.browsing.segment, s.pullToRefresh, s.repository),
    );
    // 列表在原文档中原地更新，保留快照供 Provider 逐项比较。
    context.select((AppState s) => s.semesters.toList(growable: false));
    context.select(
      (AppState s) => s.repository?.document.grades.toList(growable: false),
    );
    context.select((AppState s) => s.planCourses.toList(growable: false));
    context.select((AppState s) => s.pdfPlan);

    // 考试分段：直接复用 ExamsBody，底部不留底栏（嵌在成绩页里）。
    if (_view.segment == 1) {
      return Column(
        children: [
          _SegmentBar(
            index: _view.segment,
            onChanged: state.selectGradesSegment,
          ),
          // 底部让位必须用 bottomNavPadding：考试页嵌在成绩页里，
          // 而成绩页是有底栏的。
          //
          // 之前这里写死 24，注释还说「下面没有底栏」——恰恰相反，
          // 结果考试列表最后几条被底栏压住，用户报的
          // 「考试页面看不见全部内容」（群反馈 #23）就是这个。
          Expanded(child: ExamsBody(bottomPad: bottomNavPadding(context))),
        ],
      );
    }

    final allGrades =
        state.repository?.document.grades ?? const <GradeRecord>[];

    if (allGrades.isEmpty) {
      return Column(
        children: [
          _SegmentBar(
            index: _view.segment,
            onChanged: state.selectGradesSegment,
          ),
          Expanded(
            child: EmptyState(
              icon: Icons.insights_outlined,
              title: '还没有成绩数据',
              message: '同步一次教务系统后，这里会显示全部修读成绩与绩点统计。',
              actionLabel: '手机号登录 / 同步',
              onAction: () => HomePageIntent.of(context)?.goToTab(kSettingsTab),
            ),
          ),
        ],
      );
    }

    // 学期下拉：全部 + 所有真的有成绩的学期。
    final semesters = state.semestersWithGrades;
    final scopes = <({String? id, String label})>[
      (id: null, label: '全部修读记录'),
      ...semesters.map((s) => (id: s.id, label: s.name)),
    ];

    // 选中的学期可能因为重新同步而不存在了，回退到「全部」。
    var scope = _view.gradeScope;
    if (scope != null && !semesters.any((s) => s.id == scope)) {
      scope = null;
    }

    final stats = state.statsFor(scope);
    final list = state.gradesFor(scope);
    final allGradeRecords =
        state.repository?.document.grades ?? const <GradeRecord>[];

    // 逐层过滤：不及格 → 课程性质 → 关键词。
    var shown = list;
    if (_view.onlyFailed) {
      shown = shown.where((g) => !g.passed).toList();
    }
    if (_view.typeFilter != null) {
      shown = shown.where((g) => _matchType(g, _view.typeFilter!)).toList();
    }
    if (_query.trim().isNotEmpty) {
      final q = _query.trim().toLowerCase();
      shown = shown
          .where((g) => g.courseName.toLowerCase().contains(q))
          .toList();
    }
    shown = _applySort(shown);

    final scopeLabel = scopes
        .firstWhere((s) => s.id == scope, orElse: () => scopes.first)
        .label;

    // 分段条固定在顶部，列表在它下面滚。
    // RefreshIndicator 要包住 ListView 而不是整个 Column——
    // 包 Column 的话下拉手势作用域会盖到分段条上。
    return Column(
      children: [
        _SegmentBar(index: _view.segment, onChanged: state.selectGradesSegment),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () async {
              if (!state.pullToRefresh) return;
              await state.sync(
                scope: SyncScope.grades,
                onCaptcha: (c) => showCaptchaDialog(context, c),
              );
            },
            child: ListView(
              key: const PageStorageKey('grades'),
              // 底部要避开浮动底栏，否则最后一条成绩被盖住；
              // 顶部要避开悬浮的玻璃顶栏。
              // 顶部不再加 topBarInset：分段条已经在它外面让过位了，
              // 这里再加会变成双倍留白，首屏空一大截。
              padding: EdgeInsets.fromLTRB(
                16,
                8,
                16,
                bottomNavPadding(context),
              ),
              children: [
                // 学期选择器放进统计卡片内部（见 _StatsCard 的 scopeSelector 参数），
                // 不再单独占一行——原来那一行加上下间距白吃了近 60px。
                _StatsCard(
                  stats: stats,
                  cumulative: scope == null,
                  scopeLabel: scopeLabel,
                  scopeSelector: _ScopeSelector(
                    label: scopeLabel,
                    scopes: scopes,
                    selected: scope,
                    onSelect: (id) => setState(() => _view.gradeScope = id),
                  ),
                  creditSummary: state.hasPlan
                      ? CreditSummary.from(state.planCourses)
                      : null,
                  concealed: _view.hideGrades,
                  onToggleConcealment: () =>
                      setState(() => _view.hideGrades = !_view.hideGrades),
                  onOpenCredit: state.hasPlan
                      ? () => showCreditPage(context)
                      : null,
                ),
                const SizedBox(height: 10),
                _GradeAnalyticsPanel(
                  filteredGrades: shown,
                  allGrades: allGradeRecords,
                  concealed: _view.hideGrades,
                ),
                if (!_view.hideGrades) ...[
                  const SizedBox(height: 8),
                  _GpaSimulationEntry(grades: list),
                ],
                const SizedBox(height: 10),

                // 筛选行从卡片里搬出来。
                //
                // 之前它嵌在渐变卡片的底部，白底输入框压在深色渐变上，
                // 和上面的绩点数字挤成一片。搬出来之后卡片只负责「看数字」，
                // 这一行只负责「筛数据」，职责分开。
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 34,
                        child: TextField(
                          controller: _search,
                          onChanged: (value) {
                            _view.gradeQuery = value;
                            setState(() {});
                          },
                          style: AppTheme.body.copyWith(fontSize: 12.5),
                          decoration: InputDecoration(
                            isDense: true,
                            hintText: '搜索课程',
                            hintStyle: AppTheme.caption.copyWith(
                              fontSize: 11.5,
                              color: AppTheme.textTertiary,
                            ),
                            prefixIcon: Icon(
                              Icons.search_rounded,
                              size: 16,
                              color: AppTheme.textTertiary,
                            ),
                            prefixIconConstraints: const BoxConstraints(
                              minWidth: 30,
                            ),
                            suffixIcon: _query.isEmpty
                                ? null
                                : GestureDetector(
                                    onTap: () => setState(() {
                                      _view.gradeQuery = '';
                                      _search.clear();
                                    }),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                      color: AppTheme.textTertiary,
                                    ),
                                  ),
                            filled: true,
                            fillColor: Theme.of(
                              context,
                            ).colorScheme.surfaceContainer,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: BorderSide(color: AppTheme.outline),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: BorderSide(color: AppTheme.outline),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(9),
                              borderSide: BorderSide(color: AppTheme.accent),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 7),
                    _TypeMenu(
                      value: _view.typeFilter,
                      onChanged: (v) => setState(() => _view.typeFilter = v),
                      compact: true,
                    ),
                    const SizedBox(width: 6),
                    _IconToggle(
                      icon: Icons.error_outline_rounded,
                      tooltip: '只看不及格',
                      active: _view.onlyFailed,
                      size: 34,
                      onTap: () =>
                          setState(() => _view.onlyFailed = !_view.onlyFailed),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // 明细标题行：数量 + 只看不及格 + 折叠
                Row(
                  children: [
                    GestureDetector(
                      onTap: () =>
                          setState(() => _view.collapsed = !_view.collapsed),
                      child: Row(
                        children: [
                          Text(
                            '成绩明细',
                            style: AppTheme.title.copyWith(fontSize: 15),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _view.hideGrades ? '已隐藏' : '${shown.length}',
                            style: AppTheme.caption.copyWith(
                              color: AppTheme.textTertiary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            _view.collapsed
                                ? Icons.expand_more_rounded
                                : Icons.expand_less_rounded,
                            size: 18,
                            color: AppTheme.textTertiary,
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    // 排序：学分 / 成绩 / 绩点，再点一次取消
                    _SortMenu(
                      value: _view.sortBy,
                      onChanged: (v) => setState(() => _view.sortBy = v),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (_view.hideGrades)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 18),
                    child: Center(child: Text('成绩明细已隐藏')),
                  )
                else if (_view.collapsed)
                  const SizedBox.shrink()
                else if (shown.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 40),
                    child: Center(
                      child: Text(
                        _query.isNotEmpty
                            ? '没有匹配「$_query」的课程'
                            : _view.onlyFailed
                            ? '没有不及格记录'
                            : '这个学期暂无成绩',
                        style: AppTheme.caption,
                      ),
                    ),
                  )
                else
                  ...shown.map((g) => _GradeRow(grade: g, showSemester: false)),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _GradeAnalyticsPanel extends StatelessWidget {
  const _GradeAnalyticsPanel({
    required this.filteredGrades,
    required this.allGrades,
    required this.concealed,
  });

  final List<GradeRecord> filteredGrades;
  final List<GradeRecord> allGrades;
  final bool concealed;

  @override
  Widget build(BuildContext context) {
    if (concealed) return const SizedBox.shrink();
    final buckets = gradeDistribution(filteredGrades);
    final maxCount = buckets.fold<int>(
      0,
      (max, item) => item.count > max ? item.count : max,
    );
    final trend = semesterGradeTrend(allGrades);
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppTheme.outline),
      ),
      child: ExpansionTile(
        // 展开状态与外层列表的滚动偏移必须使用不同的存储路径。
        key: const PageStorageKey('grade-analytics'),
        shape: const RoundedRectangleBorder(),
        collapsedShape: const RoundedRectangleBorder(),
        title: const Text('成绩分析'),
        subtitle: const Text('分布、学期变化与计算口径'),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '当前筛选分布（${filteredGrades.length} 条）',
              style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          const SizedBox(height: 8),
          for (final bucket in buckets)
            Row(
              children: [
                SizedBox(
                  width: 76,
                  child: Text(bucket.label, style: AppTheme.caption),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: maxCount == 0 ? 0 : bucket.count / maxCount,
                    minHeight: 7,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
                SizedBox(
                  width: 34,
                  child: Text('${bucket.count}', textAlign: TextAlign.end),
                ),
              ],
            ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              '各学期绩点趋势',
              style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
          if (trend.isEmpty)
            const Padding(
              padding: EdgeInsets.all(12),
              child: Text('暂无可计算的数值成绩'),
            )
          else
            for (final item in trend)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(item.semesterId),
                subtitle: Text(
                  '${item.count} 门 · ${item.credit.toStringAsFixed(1)} 学分 · 加权均分 ${item.weightedAverage.toStringAsFixed(1)}',
                ),
                trailing: Text(item.gpa.toStringAsFixed(2)),
              ),
          if (trend.length >= 2) ...[
            const Divider(),
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '最近两个学期对比',
                style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              '${trend[trend.length - 2].semesterId}  ${trend[trend.length - 2].gpa.toStringAsFixed(2)} → ${trend.last.semesterId}  ${trend.last.gpa.toStringAsFixed(2)}',
            ),
            Text(
              '加权均分 ${trend[trend.length - 2].weightedAverage.toStringAsFixed(1)} → ${trend.last.weightedAverage.toStringAsFixed(1)}',
            ),
          ],
          const SizedBox(height: 12),
          for (final grade in filteredGrades.take(5))
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${grade.courseName} · ${explainGradeCalculation(grade).explanation}',
                style: AppTheme.caption,
              ),
            ),
        ],
      ),
    );
  }
}

class _GpaSimulationEntry extends StatelessWidget {
  const _GpaSimulationEntry({required this.grades});
  final List<GradeRecord> grades;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: () => _showGpaSimulation(context, grades),
    icon: const Icon(Icons.calculate_outlined),
    label: const Text('预计成绩与目标绩点试算'),
  );
}

Future<void> _showGpaSimulation(
  BuildContext context,
  List<GradeRecord> grades,
) async {
  final target = TextEditingController(text: '3.50');
  final credits = TextEditingController(text: '3');
  final score = TextEditingController(text: '85');
  GpaSimulation? result;
  String? error;
  await showDialog<void>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) => AlertDialog(
        title: const Text('绩点试算'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: target,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: '目标绩点（0–5）'),
              ),
              TextField(
                controller: credits,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: '预计课程学分'),
              ),
              TextField(
                controller: score,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: '预计分数（0–100）'),
              ),
              if (error != null)
                Text(error!, style: const TextStyle(color: Colors.red)),
              if (result != null) ...[
                const SizedBox(height: 12),
                Text('试算后绩点 ${result!.projectedGpa.toStringAsFixed(2)}'),
                Text(
                  result!.reachable
                      ? '达到目标约需 ${result!.requiredScore!.toStringAsFixed(1)} 分（按当前${result!.sampleCount}门有效成绩计算）'
                      : '按输入学分计算，目标超过五分制上限',
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          FilledButton(
            onPressed: () {
              final goal = double.tryParse(target.text);
              final credit = double.tryParse(credits.text);
              final estimate = double.tryParse(score.text);
              if (goal == null || credit == null || estimate == null) {
                setDialogState(() {
                  error = '请输入有效数字';
                  result = null;
                });
                return;
              }
              try {
                setDialogState(() {
                  result = simulateGpa(
                    grades: grades,
                    targetGpa: goal,
                    projectedCredits: credit,
                    projectedScore: estimate,
                  );
                  error = null;
                });
              } on ArgumentError {
                setDialogState(() {
                  error = '请检查目标绩点、课程学分和预计分数范围';
                  result = null;
                });
              }
            },
            child: const Text('计算'),
          ),
        ],
      ),
    ),
  );
  target.dispose();
  credits.dispose();
  score.dispose();
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({
    required this.stats,
    required this.cumulative,
    this.scopeLabel,
    this.scopeSelector,
    this.creditSummary,
    this.onOpenCredit,
    required this.concealed,
    required this.onToggleConcealment,
  });

  final AcademicStats stats;
  final bool cumulative;

  /// 顶部下拉当前选中的范围名称。
  final String? scopeLabel;

  /// 学期选择器，嵌在卡片标题行里省掉一整行高度。
  final Widget? scopeSelector;

  /// 学分总览（已修/需修）。null 表示没有培养方案数据。
  final CreditSummary? creditSummary;

  /// 点学分条时打开学分页。
  final VoidCallback? onOpenCredit;
  final bool concealed;
  final VoidCallback onToggleConcealment;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: AppTheme.heroGradient,
        ),
        border: Border.all(color: AppTheme.heroBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题行：学期选择器嵌在这里，不再单独占一行。
          Row(
            children: [
              Expanded(
                child:
                    scopeSelector ??
                    Text(
                      scopeLabel ?? (cumulative ? '累计学业' : '本学期'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.caption.copyWith(
                        color: AppTheme.onHeroTertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
              ),
              if (cumulative) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.onHero.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(
                    '累计',
                    style: TextStyle(
                      fontSize: 9.5,
                      color: AppTheme.onHeroSecondary,
                    ),
                  ),
                ),
              ],
              IconButton(
                tooltip: concealed ? '显示成绩' : '隐藏成绩',
                onPressed: onToggleConcealment,
                visualDensity: VisualDensity.compact,
                icon: Icon(
                  concealed
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  color: AppTheme.onHeroSecondary,
                  size: 19,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (concealed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 18),
              child: Center(
                child: Text(
                  '绩点、均分和成绩已隐藏',
                  style: AppTheme.body.copyWith(
                    color: AppTheme.onHeroSecondary,
                  ),
                ),
              ),
            )
          else
            // 绩点行：平均绩点（主指标）+ 必修绩点 + 加权平均分。
            //
            // 必修绩点原来在右列，和平均绩点隔着半个屏，来回看很累。
            // 保研和评奖学金看的就是必修绩点，两个数该在一眼里。
            // 整行关闭全局字号缩放。
            //
            // 这一行是仪表盘式排版：主指标 36px、两个次指标 14px，
            // 左右用竖线分开，宽度是按 360dp 屏幕算好的。字号一旦跟着
            // 「全局字号」放大，右侧两个指标就被挤出卡片——320dp 屏 +
            // 130% 实测右侧 `RIGHT OVERFLOWED BY 35 PIXELS`，「必修绩点
            // 3.51」被截成「3 51」。
            //
            // 和课表同理：固定排版有硬宽度约束，字号必须服从。
            MediaQuery.withNoTextScaling(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 数字和单位排一行。
                      //
                      // 之前是孤零零一个 40px 的「3.85」，右边两个小指标
                      // 只有 14px——层级差近 3 倍，主指标大得像标题，
                      // 但看不出这是「绩点」还是「分数」。
                      //
                      // 现在数字降到 36px，后面跟一个「/ 5.0」说明满绩，
                      // 层级还在但没那么突兀。
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            stats.gpa.toStringAsFixed(2),
                            style: TextStyle(
                              fontSize: 36,
                              height: 1,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -1.2,
                              color: AppTheme.onHero,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              '/ $kMaxGpa',
                              style: TextStyle(
                                fontSize: 11,
                                height: 1,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.onHeroTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        '平均学分绩点',
                        style: AppTheme.caption.copyWith(
                          color: AppTheme.onHeroTertiary,
                          fontSize: 10.5,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(width: 18),
                  // 竖线分隔主次指标
                  Container(
                    width: 1,
                    height: 32,
                    color: AppTheme.onHero.withValues(alpha: 0.14),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (stats.requiredCredit > 0) ...[
                          _Metric(
                            label: '必修绩点',
                            value: stats.requiredGpa.toStringAsFixed(2),
                            alignStart: true,
                          ),
                          const SizedBox(height: 7),
                        ],
                        _Metric(
                          label: '加权平均分',
                          value: stats.weightedAverage > 0
                              ? stats.weightedAverage.toStringAsFixed(1)
                              : '--',
                          alignStart: true,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          // 学分进度：通栏按钮。
          //
          // 之前是右下角一行小字 + 一条 104px 进度条，没有任何「可点」
          // 的视觉暗示——同学根本不知道能点进去看详情。现在做成有底色、
          // 有边框、带「查看 ›」的通栏条，宽度也从 104 涨到整行。
          if (creditSummary != null) ...[
            const SizedBox(height: 12),
            _CreditBar(summary: creditSummary!, onTap: onOpenCredit),
          ],
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.alignStart = false,
  });

  final String label;
  final String value;

  /// 靠左排（并排展示时用）；默认靠右。
  final bool alignStart;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: alignStart
          ? MainAxisAlignment.start
          : MainAxisAlignment.end,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        // 窄屏 + 大字号时「必修绩点」这种四字标签会把 Row 撑爆。
        // 标签可压缩（超长省略），数字不可——数字才是要读的东西。
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTheme.caption.copyWith(
              color: AppTheme.onHeroTertiary,
              fontSize: 10.5,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          value,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppTheme.onHero,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

/// 学期下拉选择器。
/// 「全部」这一项在 PopupMenuButton 里用的哨兵值。
///
/// PopupMenuItem 的 value 不能是 null——PopupMenuButton 会把 null
/// 当作「未选中」，导致点击不触发 onSelected。
const String _kScopeAll = '__all__';

class _ScopeSelector extends StatelessWidget {
  const _ScopeSelector({
    required this.label,
    required this.scopes,
    required this.selected,
    required this.onSelect,
  });

  final String label;
  final List<({String? id, String label})> scopes;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.centerLeft,
      // 用哨兵值 '_all' 代表「全部」，不能直接用 null。
      //
      // PopupMenuButton 内部把 value == null 当作「没有选中任何项」，
      // 所以 PopupMenuItem(value: null) 点了之后 onSelected 根本不会触发，
      // 表现为「选了学期就再也回不到全部」。
      child: PopupMenuButton<String>(
        tooltip: '切换学期',
        initialValue: selected ?? _kScopeAll,
        onSelected: (v) => onSelect(v == _kScopeAll ? null : v),
        offset: const Offset(0, 44),
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(13),
          side: BorderSide(color: AppTheme.outline),
        ),
        itemBuilder: (context) => [
          for (final s in scopes)
            PopupMenuItem<String>(
              value: s.id ?? _kScopeAll,
              height: 44,
              child: Row(
                children: [
                  Icon(
                    s.id == selected
                        ? Icons.check_rounded
                        : Icons.circle_outlined,
                    size: 15,
                    color: s.id == selected
                        ? AppTheme.accent
                        : AppTheme.textTertiary,
                  ),
                  const SizedBox(width: 10),
                  Text(
                    s.label,
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      fontWeight: s.id == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: s.id == selected
                          ? AppTheme.accent
                          : AppTheme.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: Container(
          padding: const EdgeInsets.fromLTRB(13, 9, 11, 9),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainer,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppTheme.outline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_month_rounded,
                size: 15,
                color: AppTheme.textSecondary,
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: AppTheme.body.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
              Icon(
                Icons.expand_more_rounded,
                size: 17,
                color: AppTheme.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GradeRow extends StatelessWidget {
  const _GradeRow({required this.grade, this.showSemester = false});

  final GradeRecord grade;
  final bool showSemester;

  @override
  Widget build(BuildContext context) {
    final failed = !grade.passed;
    final scoreColor = failed
        ? AppTheme.danger
        : (grade.score != null
              ? (grade.score! >= 85
                    ? AppTheme.success
                    : (grade.score! >= 70 ? AppTheme.accent : AppTheme.warning))
              : AppTheme.textPrimary);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        radius: 13,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: Border.all(
          color: failed
              ? AppTheme.danger.withValues(alpha: 0.3)
              : AppTheme.outline,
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
                          grade.courseName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.body.copyWith(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      if (grade.nature != null &&
                          grade.nature!.contains('重修')) ...[
                        const SizedBox(width: 6),
                        _MiniTag(text: '重修', color: AppTheme.warning),
                      ],
                      if (grade.courseType != null &&
                          grade.courseType!.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        _MiniTag(
                          text: grade.courseType!,
                          color: AppTheme.textTertiary,
                        ),
                      ],
                      if (context.read<AppState>().pdfPlan case final plan?)
                        if (DegreeCourseCatalog.fromPlans([
                          plan,
                        ]).isDegreeCourse(grade)) ...[
                          const SizedBox(width: 6),
                          _MiniTag(text: '学位课', color: AppTheme.accent),
                        ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    [
                      if (grade.credit != null) '${grade.credit} 学分',
                      if (grade.gradePoint != null) '绩点 ${grade.gradePoint}',
                      if (showSemester) grade.semesterId,
                    ].join(' · '),
                    style: AppTheme.caption.copyWith(
                      fontSize: 11,
                      color: AppTheme.textTertiary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            // 分数与「分」并排，不再竖排——
            // 竖排时「分」独占一行，右侧白占 12px 高度。
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  grade.scoreText ?? grade.score?.toString() ?? '--',
                  style: TextStyle(
                    fontSize: 19,
                    height: 1.1,
                    fontWeight: FontWeight.w700,
                    color: scoreColor,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (grade.score != null && grade.scoreText != null) ...[
                  const SizedBox(width: 1),
                  Text(
                    '分',
                    style: AppTheme.caption.copyWith(
                      fontSize: 9,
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

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 9,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// 课程性质下拉（替代原来占一整行的筛选条）。
class _TypeMenu extends StatelessWidget {
  const _TypeMenu({
    required this.value,
    required this.onChanged,
    this.compact = false,
  });

  final String? value;
  final ValueChanged<String?> onChanged;

  /// 紧凑模式：嵌在绩点卡里时用。
  final bool compact;

  static const _options = ['全部', '必修', '限选', '任选', '体育'];

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '课程性质',
      initialValue: value ?? '全部',
      onSelected: (v) => onChanged(v == '全部' ? null : v),
      itemBuilder: (_) => [
        for (final o in _options)
          PopupMenuItem(value: o, height: 42, child: Text(o)),
      ],
      child: Container(
        height: compact ? 34 : 38,
        padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 11),
        decoration: BoxDecoration(
          color: value == null
              ? AppTheme.surface
              : AppTheme.accent.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: value == null ? AppTheme.outline : AppTheme.accent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value ?? '全部',
              style: AppTheme.caption.copyWith(
                fontSize: 12,
                fontWeight: value == null ? FontWeight.w400 : FontWeight.w600,
                color: value == null ? AppTheme.textSecondary : AppTheme.accent,
              ),
            ),
            Icon(
              Icons.arrow_drop_down_rounded,
              size: 18,
              color: value == null ? AppTheme.textTertiary : AppTheme.accent,
            ),
          ],
        ),
      ),
    );
  }
}

/// 方形图标开关（只看不及格等）。
class _IconToggle extends StatelessWidget {
  const _IconToggle({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
    this.size = 38,
  });

  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  /// 边长。嵌在绩点卡里时用 34。
  final double size;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active
                ? AppTheme.danger.withValues(alpha: 0.12)
                : AppTheme.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: active ? AppTheme.danger : AppTheme.outline,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: active ? AppTheme.danger : AppTheme.textTertiary,
          ),
        ),
      ),
    );
  }
}

/// 嵌在绩点卡右下角的学分进度条。
///
/// 只有一行数字 + 一条细进度条，点整块进学分页。
/// 学分进度条（通栏、明确可点）。
///
/// 上一版是右下角一行「◯ 57.0 / 193.5 ›」加一条 104px 的细进度条，
/// 看起来像纯展示，没有可点的暗示——同学反馈「不知道能点」。
///
/// 现在：整条有底色和边框，右边明写「查看」，点击区域是整行。
class _CreditBar extends StatelessWidget {
  const _CreditBar({required this.summary, this.onTap});

  final CreditSummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hero = AppTheme.onHero;
    final pct = (summary.ratio * 100).clamp(0, 100).toStringAsFixed(0);

    // 同理关闭全局字号缩放：这条是「图标 + 文字 + 数字 + 查看箭头」
    // 挤在一行的仪表盘条，宽度写死在一行里。字号放大后右侧
    //「57.0 / 193.5」和「查看 ›」会被推出卡片（实测 28px）。
    return MediaQuery.withNoTextScaling(
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 9, 9, 11),
            decoration: BoxDecoration(
              color: hero.withValues(alpha: 0.09),
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: hero.withValues(alpha: 0.20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.donut_large_rounded,
                      size: 13,
                      color: hero.withValues(alpha: 0.70),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '学分进度',
                      style: AppTheme.caption.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.onHeroSecondary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '$pct%',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: hero.withValues(alpha: 0.72),
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${summary.planEarned.toStringAsFixed(1)} / '
                      '${summary.requiredTotal.toStringAsFixed(1)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: hero,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '查看',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: hero.withValues(alpha: 0.78),
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 15,
                      color: hero.withValues(alpha: 0.78),
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: summary.ratio,
                    minHeight: 5,
                    backgroundColor: hero.withValues(alpha: 0.15),
                    valueColor: AlwaysStoppedAnimation(hero),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 排序菜单：学分 / 成绩 / 绩点。
class _SortMenu extends StatelessWidget {
  const _SortMenu({required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String?> onChanged;

  static const _options = [('credit', '按学分'), ('score', '按成绩'), ('gpa', '按绩点')];

  String get _label {
    for (final (k, v) in _options) {
      if (k == value) return v;
    }
    return '排序';
  }

  @override
  Widget build(BuildContext context) {
    final active = value != null;
    return PopupMenuButton<String>(
      tooltip: '排序方式',
      initialValue: value ?? '',
      onSelected: (v) => onChanged(v.isEmpty ? null : v),
      itemBuilder: (_) => [
        PopupMenuItem(
          value: '',
          height: 40,
          child: Text('默认顺序', style: AppTheme.body.copyWith(fontSize: 13)),
        ),
        for (final (k, label) in _options)
          PopupMenuItem(
            value: k,
            height: 40,
            child: Row(
              children: [
                Text(label, style: AppTheme.body.copyWith(fontSize: 13)),
                if (k == value) ...[
                  const Spacer(),
                  Icon(Icons.check_rounded, size: 15, color: AppTheme.accent),
                ],
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: active
              ? AppTheme.accent.withValues(alpha: 0.12)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(
            color: active ? AppTheme.accent : AppTheme.outline,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.swap_vert_rounded,
              size: 14,
              color: active ? AppTheme.accent : AppTheme.textTertiary,
            ),
            const SizedBox(width: 3),
            Text(
              _label,
              style: AppTheme.caption.copyWith(
                fontSize: 11.5,
                fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                color: active ? AppTheme.accent : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 成绩 / 考试 分段切换。
///
/// 考试页并进成绩页后，两者用这个切换。放在页面顶部而不是标题栏里，
/// 是因为它切换的是**内容**，不是页面层级。
class _SegmentBar extends StatelessWidget {
  const _SegmentBar({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _labels = ['成绩', '考试'];

  @override
  Widget build(BuildContext context) {
    // 顶栏开了 extendBodyBehindAppBar，body 从屏幕最顶上开始画。
    //
    // 分段条是 Column 的第一个子项，如果不自己让位，会被顶栏
    // 的渐变遮罩盖住——用户看到的就是「考试页不见了」。
    // 之前成绩页的统计卡在 ListView 里，那个有 topBarInset；
    // 分段条在 ListView 外面，漏了这一层。
    return Padding(
      padding: EdgeInsets.fromLTRB(16, topBarInset(context) + 4, 16, 6),
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: AppTheme.outline),
        ),
        child: Row(
          children: [
            for (var i = 0; i < _labels.length; i++)
              Expanded(
                child: GestureDetector(
                  onTap: () => onChanged(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: index == i ? AppTheme.accent : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _labels[i],
                      textAlign: TextAlign.center,
                      style: AppTheme.caption.copyWith(
                        fontSize: 12.5,
                        fontWeight: index == i
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: index == i
                            ? Colors.white
                            : AppTheme.textSecondary,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
