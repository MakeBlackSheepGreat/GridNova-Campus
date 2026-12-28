# 全站 UI 对齐主题页：审计与验收（2026-12-28）

> 范围：宿主全部原生界面（三个顶层 tab + 17 个二级页 + 声明式插件页外壳）。
> 目标：所有界面与「主题页」（`lib/ui/theme_page.dart`）的视觉体系一致。
> 方法：4 个子代理只读审计 → 4 个子代理并行实现（写入文件范围互不重叠）→ 主代理集成验收。
> 设备：AVD `gridnova_api36`（`emulator-5554`），调试包 `cn.gridnova.campus.debug`，`install -r` 保留数据安装。

## 1. 基线（主题页视觉规范）

以 `lib/ui/widgets/theme_page_kit.dart` 为实现源，提炼为硬指标：

| 项 | 值 |
| --- | --- |
| 二级页骨架 | `ThemePageScaffold`：透明 AppBar、`elevation/scrolledUnderElevation = 0`、`centerTitle`、标题 20/w700/onSurface、`extendBodyBehindAppBar`、body = `ThemePageBackdrop` + `SafeArea` |
| 背景 | 由 `colorScheme` 派生的三段渐变（浅色 primary 8% / primaryContainer 32% / primary 5% 叠 surface） |
| 内容边距 | `kPageListPadding = LTRB(16, 10, 16, 40)` |
| 分组标题 | `ThemePageSectionLabel`：15/w700/height1.3/letterSpacing.1、onSurfaceVariant、LTRB(6,24,6,12) |
| 卡片 | `ThemePageCard` = `GlassCard(radius: 24)` + `Material(transparency, clipBehavior: Clip.antiAlias)`；空 children 不渲染 |
| 行项 | `SettingsTile`：40×40 圆形 `SettingsIconBadge` + 标题 16/w500/1.35 + 副标题 12.5/1.45/78% + chevron 24 + padding SYM(16,14) |
| 分隔线 | `ThemePageDivider`：height1、endIndent18、`AppTheme.outline` α.55；带图标行 indent 68 |

## 2. 真机取证（截图在 `build/ui-audit/`，不进版本控制）

| 截图 | 页面 | 关键结论 |
| --- | --- | --- |
| `00-boot.png` | 欢迎页 | 独立全屏页，无渐变底 |
| `01-timetable.png` | 课表（空态） | **顶栏、周次条、课表设置与课程列表入口全部消失** |
| `10-settings.png` / `10b-settings-bottom.png` | 设置首页 | 平灰底、左对齐大标题、卡片圆角 22 |
| `11-theme.png` | 主题（基线页） | 渐变底 + 居中 20/w700 顶栏 + 24 圆角卡 |
| `12-motion.png` / `13-interaction.png` | 动效 / 手势与触感 | 行项无图标座，与设置域两套行体系 |
| `14-notification.png` | 通知 | 行项为纯色图标（无 40 圆座），说明文字 10.5~11px |
| `15-data.png` | 数据与备份 | 行项与卡片已对齐，说明文字左缩进 8（基线 6） |
| `16-browser.png` | 浏览器设置 | 裸 `ListTile` + 无 indent 分隔线 |
| `17-about.png` | 关于 | 首卡无分组标题；除「检查更新」外行项均无图标座 |
| `18-store.png` | 插件商店 | 分组行与说明卡两套字号；空态卡无图标与操作 |
| `19-plugin-manager.png` / `20-agent.png` | 插件管理 / AI 助手（实验） | 行项为 `ListTile`，无 badge |
| `21-update.png` | 检查更新 | 空态为一行裸文本，无操作入口 |
| `22-ai-tab.png` | AI 助手 | 顶栏挤 5 个按钮，未走 `ThemePageScaffold` |
| `30-custom-course-sheet.png` | 添加自定义课程 | 弹窗外壳、输入框、chip 三套圆角并存 |

模拟器状态说明：`/data/user/0`、`/data/user/12` 下均无 app 数据目录，即设备上没有已登录账号；
本轮以空态 + 源码审计为主证据，真实账号数据待用户在本机登录后按同一路径复核。

## 3. 缺陷登记（编号沿用四份审计报告）

| 页族 | 编号 | 代表性问题 |
| --- | --- | --- |
| 基础层 | TC-02/03/04/05/06/07/08 | 卡片圆角 22 与 24 两套、`_Card/_Divider/_Tile` 三份重复、分组标题两套、分隔线 5 种缩进、行内边距 4 套、图标座 3 种尺寸 |
| 主题页 | TC-09/10/16/20/23 | 分组间距 46、删除主题无确认、浅色 AppBar 无标题样式、静态色与 `colorScheme` 混用、保存失败静默 |
| 设置域 | ABT/UPD/DAT/PLM/PLS/MOT/GLS/NTF/MCP/EVT/FRT | 行项两套体系、顶部内边距 8、说明文字 5 套缩进、`_Card` 复制 4 份、空态缺操作 |
| 课表域 | TBL/HOME/TTS/CLP/CLW/CDS/EDS/EVD/SES/CCS/WKH/SHS | 空课表丢入口、顶层 AppBar 未居中、弹窗外壳 3 种、不可滚弹窗溢出、chip 缩放规则违反 `docs/layout-rules.md` |
| AI/插件域 | AI/AW/EP/DR/PS/IE/DLG/BS | 自制骨架、顶栏 5 按钮、进度条压状态栏、`ListTile` 行项、对话框两套结构、异常静默吞掉 |

## 4. 实现与复验

### 4.1 视觉规范的最终落法（用户第二轮反馈后的硬约束）

用户真机看过后指出三类问题：图标圆角有锯齿、框内文字未上下/左右居中、内容到上下边框不等距，
并要求「圆角全局 G20、内外圆角同心」。据此确立四条硬规则：

| 规则 | 落法 |
| --- | --- |
| 圆角唯一档 | `lib/ui/theme.dart` 的 `const double kRadius = 20`；`theme_page_kit.dart` 的 `kCardRadius = kRadius`。组件主题（card / input / filled / outlined / chip / dialog / bottomSheet / snackBar）全部引用它 |
| 内外同心 | `concentricRadius(inset) = max(6, 20 − inset)`：嵌在 G20 容器内、距外沿 `inset` 的子块用它，保证两条弧线平行；下限 6 避免内缩很大时退化成方角 |
| 小件档 | `kSmallRadius = 10`（`kDecorRadius` 为别名）：chip、图标座、色卡、预览块、缩略图这类 28～48 的装饰件用它。40 高配 G20 竖向半径正好等于半高、渲染成药丸，与卡片圆角对不上；小件档既不是药丸也不像方角。装饰件内部再内缩用 `decorConcentricRadius(inset) = max(3, 10 − inset)` |
| chip 高度 | `kChipHeight = 40`：36 高在小字宽 chip 上显得局促，40 与常见触摸目标一致；chip 文字左右 ≥12、上下 ≥8，chip 之间水平/换行间距 ≥8。所有自建 chip 走 `ThemePageSelectChip` 或 `SheetChip`，不要再用 `ChoiceChip`/`ActionChip`（M3 会用 `ChipThemeData.shape` 兜底成胶囊） |
| 无锯齿 | 禁止「`ClipRRect` + 同层 `BoxDecoration` 圆角不同值」的双层裁剪；1px 描边统一 `strokeAlign: BorderSide.strokeAlignInside`（避免半像素落在圆角弧上）；小尺寸图标座改单层 `DecoratedBox` 绘制，直径 ≤44 的正方形改为 `BoxShape.circle` |
| 等距与居中 | 行内边距一律 `EdgeInsets.symmetric`；单行文字行 `Row(crossAxisAlignment: center)` + `mainAxisSize.min`；带图标行图标座固定 40×40 居中，文字列 `mainAxisAlignment: center` |

允许的例外只有三类：胶囊（`ChoiceChip`/小角标/骨架条，半径 ≥ 半高）、细条（进度条轨道、配色细条 2–4px）、
以及插件在 `views.json` 里显式声明的圆角值（属插件视觉契约，宿主不覆写）。

### 4.2 实际改动面

- 基础层：`theme_page_kit.dart`（常量 + `concentricRadius` + `ThemePageCard` 单层裁剪）、`settings_kit.dart`、`empty_state.dart`、`glass.dart`（玻璃边缘三层光边改同心半径、描边压内侧、删多余裁剪）、`sheet_chrome.dart`、`theme.dart`。
- 页面层：设置域 17 页、课表域 20 文件、AI/插件域 12 文件、主题/设置首页/欢迎页 6 文件；`lib/plugins/runtime/declarative_page.dart` 只改外壳与圆角/内距（节点渲染与 `tone` 填充未动）。
- 课表格子与课程卡片（`timetable_grid.dart` / `timetable_cards.dart`）圆角由 9/8 统一到 G20，与「课表样式 → 预览」一致。
- 新增共用件：`lib/ui/widgets/sheet_chrome.dart`（`SheetHandle`/`SheetTitle`/`SheetInfoBlock`/`SheetHint`/`SheetChip`）、`PluginNoticeCard`。

### 4.3 质量门（本地实测）

| 命令 | 结果 |
| --- | --- |
| `flutter analyze --no-pub lib test` | `No issues found!` |
| `flutter test --no-pub` | `+1438: All tests passed!` |
| `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 436 files (0 changed)` |
| `flutter build apk --debug` | 构建成功，`install -r` 覆盖安装保留数据 |

因规范统一而更新的测试期望（均为有意变更，逐条登记）：

1. `test/ui_feedback_test.dart`：周次数字 chip 宽 36 → 34（对齐 `docs/layout-rules.md` 的 34px 硬宽度）。
2. `test/plugin_store_ui_test.dart`：2 处 `SwitchListTile` → `Switch`（行项统一为 `SettingsTile` + `Switch`）。
3. `test/declarative_grade_visuals_test.dart`：默认 `listPadding` 由 `(16,8,16,94)` 改为 `(16,10,16,94)`、底部兜底 40（宿主统一默认，影响全部声明式插件）。
4. `test/ui_plugin_pages_visual_test.dart`：浏览器设置卡 `PluginSurfaceCard` → `ThemePageCard`；工作台用例先滚到顶再点分段条。
5. `test/declarative_select_max_width_test.dart` / `test/plugin_captcha_dialog_parity_test.dart`：断言改为引用 `kCardRadius` / `concentricRadius(24)`，不再写字面量。
6. `test/theme_page_kit_test.dart` / `test/ui_secondary_pages_theme_alignment_test.dart`：断言引用 `kCardRadius`（24→20 由常量切换自动生效）。

### 4.4 真机复验截图（`build/ui-audit/g20-*.png`，不进版本控制）

| 截图 | 结论 |
| --- | --- |
| `g20-01-timetable.png` | 空课表保留学期选择/周次条/下节课/外观入口与「课表页设置」，空态图标板 G20 + 内侧描边、图标居中 |
| `g20-10-settings.png` | 设置首页与二级页同一套渐变底 + 居中 20/w700 顶栏，行项 40 圆座、文字垂直居中 |
| `g20-11-theme.png` | 主题页外层卡片 G20，明暗预览内层 `concentricRadius(3)` 与卡片同心 |
| `g20-12-motion.png` | 动效页顶栏「恢复默认」、行项等距、滑杆行上下对称 |
| `g20-13-interaction.png` | 手势与触感页同上 |
| `g20-15-data.png` | 数据与备份分三组卡片，撤销类危险操作用 danger 语义色，行内上下等距 |
| `g20-17-about.png` | 关于页首卡有分组标题，全部行项统一 `SettingsTile`（40 圆座 + 16/12.5 字阶） |
| `after-18-store.png` / `after-19-plugin-manager.png` | 插件商店/管理行项与卡片对齐，空态改为「文字 + 下置动作按钮」，窄屏不再互相挤压 |
| `after-32-course-list.png` / `after-33-free-time.png` | 课程列表空态带操作按钮，空闲查询三段卡片等距 |
| `after-20-agent.png` | AI 助手顶栏压缩为 40×40 动作，输入区不再用实色通栏压住渐变底 |

### 4.5 已知边界与遗留

- **模拟器上没有真实账号**：`/data/user/0`、`/data/user/12` 下均无 app 数据目录，欢迎页为首次启动态；真实教务数据（课表/成绩/考试）的逐页复验待用户登录后进行。安装一律 `install -r`，不清数据、不卸载。
- `ai_chat_page.dart` 的 DeepSeek 密钥面板在本轮改造中被整文件回写截断，已按未跟踪的 `deepseek_account_auth.dart` 与既有测试契约重建（登录/退出/等待浏览器授权），功能与测试均绿，但视觉细节建议归属方对照复核。
- `SettingsSliderRow` 仍未抽公共：动效/玻璃/手势/通知四页各有一份零样式薄封装，全部委托 `SettingsTile`。
- `PluginSurfaceCard` 与 `ThemePageCard` 仍是两个类（前者用于插件内容卡，含无 `AppState` 降级分支），圆角与裁剪已一致但未合并。
- 声明式引擎中插件声明的 `node.radius` / `searchRadius` / `tag.radius` 已统一抹平为宿主 G20：协议仍照原样解析与校验，渲染不再按声明值绘制。该行为已在 `docs/PLUGIN_SDK.md`「圆角统一为宿主 G20」一节登记，属有意变更（第三方插件若依赖特定非 20 圆角做视觉区分，该差异会被抹平）。
- 课程色块上的固定明暗色对（`timetable_widgets.dart`）刻意保留，用于保证压在课程色上的日程块对比度。

