# 模块 A（数据源与统一认证，45 条）证据复核

复核时间：2026-12-29。只读审计，未改动 `lib/`、`third_party/`、`docs/`、`test/`。

## 判定口径（本轮统一，便于回滚重判）

- 结构 / 行为 / 文案层面与基准不符 → 记为 gap（host-gap / plugin-gap）。
- **1–2px 的设计令牌差异**（圆角 kCardRadius=20 vs 基线 22、按钮高 44 vs 基线 46、底部内边距走悬浮底栏）按「已满足 + 有意偏差」记 `upgrade`，注里写明差值，建议改基线而不是改代码。
- 基线证据路径 `lib/auth/*`、`lib/ui/sources_page.dart`、`lib/ui/widgets/captcha_dialog.dart` 是 v5.1.1 分支文件（`git rev-parse v5.1.1` = `d3dd533`），当前树已不存在；对应能力已迁到**插件 0.1.95 制品 + 宿主声明式运行时**，因此判定一律落在这两处。
- 当前制品：`third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/{views.json,flows.json}`。数据源页 = `views.json` 的 `pages.auth`（第 5427–6758 行）。

## 本轮真实跑过的验证

```
flutter test --no-pub test/declarative_sources_components_test.dart test/source_sync_flow_test.dart \
  test/declarative_flow_v2_auth_ops_test.dart test/plugin_captcha_dialog_parity_test.dart \
  test/source_isolated_plan_sync_test.dart test/plugin_source_retry_test.dart \
  test/plugin_source_transport_test.dart test/declarative_dialog_validation_test.dart
→ 00:06 +73: All tests passed!

flutter test --no-pub test/io_session_transport_defaults_test.dart \
  test/plugin_tls_exception_ui_test.dart test/source_isolated_plan_sync_test.dart
→ 00:07 +25: All tests passed!
```

**重要发现（工具链）**：`third_party/swust_plugins_repo/tools/verify_v2_0_1_*.dart` 共 32 个脚本当前**无法编译**——
`toExternalPlugin` 已从 `lib/plugins/sdk/plugin_package.dart` 移到 `lib/plugins/runtime/plugin_package_bridge.dart` 的扩展里。
`dart run third_party/swust_plugins_repo/tools/verify_v2_0_1_82_auth_flows.dart` → `Error: The method 'toExternalPlugin' isn't defined for the type 'PluginPackage'`（exit 1）；
`verify_v2_0_1_95_partial_sync.dart` 同样失败。所以 A-30/A-31/A-35 报告里引用的 `.82` 验证器**今天不可复现**，本轮改以制品逐字段核对 + 宿主合成测试为依据。修法：在这 32 个脚本各补一行 `import 'package:gridnova_campus/plugins/runtime/plugin_package_bridge.dart';`。

---

## A-01 [upgrade]
- 判定：标题 19px 与左右/上内边距精确匹配；底部走悬浮底栏预留，非基线 32。
- 证据：`views.json:5428-5429`（`title: 数据源`、`titleSize: 19`）、`views.json:6751-6757`（`listPadding 16/8/16/8 + bottomNav: true`）；渲染 `declarative_page.dart:256-272`（`bottomNavPadding(context) + 8`，无底栏时才回退 32/40）。
- 说明：底部实际值 = 底栏高度 + 8，与基线 32 是「有无悬浮底栏」的差异，不改代码。

## A-02 [upgrade]
- 判定：常驻提示卡结构、图标、标题、两行正文齐全。
- 证据：`views.json:5457-5500`（`panel tone=warning radius=13 padding=12`、`icon wifiTethering 19`、`需要校园网环境` 13px、正文两行 11.5px 含 `\n`）。
- 说明：正文首句为「登录与同步必须连接校园网 WiFi」——基线是「必须连接 **SWUST** 校园网 WiFi」，校名在 UI 文案里被去掉（有意），其余逐字一致。

## A-03 [upgrade]
- 判定：三态（已登录 hero 渐变 / 需重新验证 hero 渐变 + warningAmber / 未登录灰渐变）与徽标、脱敏号、副标题文案全部具备，此前「hero 渐变未实现」已不成立。
- 证据：`views.json:5630-5684`（`panel tone=hero gradient=true` + `icon verifiedUser` + `badge 已登录 success` + `校园统一身份 {{authLastAtText}}认证`）、`views.json:5501-5544`（`tone=surface gradient=true` + `personOff` + `尚未登录` + `验证手机号后可同步全部教务系统`）、`views.json:5773-5849`（`reauthRequired` + `warningAmber` + `需重新验证 warning`）；渐变实现 `declarative_page.dart:1640-1646` 与 `:3713-3746`（hero 主渐变 / 默认灰渐变两套 colors）。
- 测试：`test/declarative_sources_components_test.dart:101` `v2 panel 渐变/toneField、boxed icon 与 progress height`。

## A-04 [upgrade]
- 判定：未登录「手机号登录」开 sheet；已登录「重新验证」+「退出」（danger dialog）。
- 证据：`views.json:5546-5625`（`formSheet label=手机号登录`）、`views.json:5686-5767`（`formSheet label=重新验证` + `dialog label=退出 tone=danger`）。

## A-05 [host-gap]
- 判定：脱敏 `前3****后4` 与「刚刚/N 分钟前/N 小时前」已具备，但缺「N 天前」与「尚未」，空值也不是「校园账号」。
- 证据：`app_state_plugin_session_part.dart:844-852`（`_maskSessionIdentifier`，11 位输入输出 `前3****后4`，与基准一致）、`:854-859`（`_formatRelativeSessionTime`：<60s→刚刚、<60min→N 分钟前、<24h→N 小时前、**否则直接输出 `yyyy-MM-dd HH:mm`，没有「N 天前」**）、`:237-247`（无会话时 `authPhoneMasked: ''`，基线要求「校园账号」）。
- 修复点：`lib/ui/state/app_state_plugin_session_part.dart`
  - `_formatRelativeSessionTime`：24h 以上补 `'${diff.inDays} 天前'`，30 天以上再回落到绝对时间；末态「尚未」由 `pluginSessionFields` 在 `activatedAt` 为空时给出。
  - `pluginSessionFields`：无 entry 分支把 `authPhoneMasked` 返回 `'校园账号'`、`authLastAtText` 返回 `'尚未'`。
  - 建议断言（新增 `test/plugin_session_fields_test.dart`）：注入 now+25h 的 entry，期望 `authLastAtText == '1 天前'`；无 entry 时期望 `('校园账号','尚未')`；11 位手机号期望 `138****8888`。

## A-06 [upgrade]
- 判定：退出确认标题、正文、取消/退出（danger）、成功提示「已退出登录」逐字一致。
- 证据：`views.json:5749-5766`（`title 退出统一身份认证？`、正文原文、`cancelLabel 取消`、`confirmLabel 退出`、`tone danger`、`successMessage 已退出登录`、`action signOut`）。

## A-07 [upgrade]
- 判定：两套文案都具备，仅空格/词序与基线差一个字符。
- 证据：`app_state_plugin_session_part.dart:279-282`（空 → `暂无成功同步记录`；有值 → `上次同步成功 yyyy-MM-dd HH:mm`，基线与现状的差别是基线多一个空格）。

## A-08 [upgrade]
- 判定：分组头「数据源」+ 右侧「x / 3 已启用」两端对齐已实现（`.79` 的 `flex:[1,0]` + `align:end` 就在制品里）。
- 证据：`views.json:5966-5988`（`flex: [1, 0]`、`value: {{sourceCountText}} / 3 已启用`、`color: muted`、`align: end`）。

## A-09 [upgrade]
- 判定：主力两卡顺序就是 jwglxt → aexp，「未见双数据源开关卡」已不成立。
- 证据：`views.json:5990-6009`（`switchRow 新教务系统 / icon school / action toggleJwglxt`）先于 `views.json:6138-6157`（`switchRow 实验教务系统 / icon science / action toggleAexp`）。

## A-10 [upgrade]
- 判定：「旧系统」标题 +「不建议使用」warning 徽标 + 基准说明原文 + matrix 卡齐全。
- 证据：`views.json:6285-6322`（`旧系统` + `badge 不建议使用 warning` + 说明原文 10.5px）+ `:6324-6343`（matrix 卡 `icon historyEdu`）。

## A-11 [upgrade]
- 判定：主/次按钮层级、flex 3:2、忙碌禁用、同步中 spinner 全部具备；高度是 44（基线 46），属全站按钮高度。
- 证据：`views.json:6473-6501`（`flex:[3,2]`、`轻量同步 tone=accent icon=refresh loadingField=syncBusy disabledField=syncBusy height=44`、`全量 tone=surface icon=cloudDownload disabledField=syncBusy height=44`）；渲染 `declarative_page.dart:3561-3585`（`tone surface/neutral → OutlinedButton`，其余 `FilledButton`，`minimumSize: Size(0, height)`），同步中 spinner `:3527-3540`（`leading` 变 16px `CircularProgressIndicator`）。
- 测试：`test/declarative_sources_components_test.dart:172` `v2 button 支持 icon、动态启用/禁用与 loadingField`。

## A-12 [upgrade]
- 判定：两套提示原文与「首次登录/常规」切换都在。
- 证据：`views.json:6503-6514`（`recommendedFull=true` → 「首次登录自动全量同步。若未取到数据，可点「全量」重试。」）、`views.json:6516-6527`（否则「轻量同步只更新本学期课表、考试和已启用的实验课。成绩可在成绩页下拉刷新。」含 `.79` 补回的后半句）。

## A-13 [plugin-gap]
- 判定：结果 SnackBar 带「详情」已具备；但**同步流程本身不弹验证码**，只有独立的「验证码恢复登录」会弹。
- 证据：全制品仅 1 处 `captcha` 算子，在恢复流程内 `flows.json:15537-15542`（`hint 请输入统一身份认证的图形验证码`）；同步侧的验证码只写标记（`flows.json:6547 / 7388 / 8131 / 8874` 的 `需要验证码：…请点「验证码恢复登录」完成认证`），无 `captcha` 调用。SnackBar + 详情：`external_plugin_page.dart:1491-1512`（`_showSyncFeedback`，`SnackBarAction(label: '详情')`）+ 调用点 `:1122`、`:1154`；组级编排 `:881-900+`。
- 修复点：
  - 插件：在 `flows.json` 的 `syncJwglxtTimetable / syncJwglxtExams / syncAexpFull / syncMatrixFull` 首屏请求后加 `op: captcha`（复用 `:15526-15542` 的取图+弹窗两步，`image`/`hint` 同款），取消时走 `FLOW_CAPTCHA_CANCELLED`。需 `.96` 新版本。
  - 若要「全量→SyncScope.full、轻量→weekly」语义对齐，改 `views.json:6691-6749` 的 `sourceSync` 分组命名即可（现为 7 条数据集动作 / 2 条），宿主无需改。
  - 建议断言（`test/source_sync_flow_test.dart` 增例）：合成页面声明一个带 `captcha` 的同步动作，挂 `captcha: (c) async => 'ABCD'`，断言 `broker.record('captcha', …)` 出现一次且请求头 `captcha` 值进入表单。

## A-14 [plugin-gap]
- 判定：行结构（图标 + 右箭头 + 点开 sheet）已具备，但文案与副标题不是基准的「最近一次同步变更 / outcome.summary」。
- 证据：`views.json:6535-6542`（`sheet variant=row label=最近同步详情 title=各数据源最近同步详情 subtitle=查看三张源卡的短状态、进度与最近详情 icon=compareArrows trailingIcon=chevronRight`）；渲染 `declarative_page.dart:2293-2336`。矩阵此前标 `done`，与制品不符。
- 修复点：`views.json:6536-6539` 把 `label` 改 `最近一次同步变更`，`subtitle` 改 `{{lastSyncSummary}}`（新增 emit，取最近一条 `sourceSyncResults[0].summary`），或把基线改成现状文案二选一。需 `.96`。

## A-15 [plugin-gap]
- 判定：「关于登录」卡结构与标题在，正文明细被改写成 Cookie 语义版本。
- 证据：`views.json:6656-6687`（`关于登录` + 现状正文「…会话由应用隔离保存；服务端明确设置有效期的 Cookie 可跨重启恢复…」）。基线原文为「…会话会加密保存在本机，短时间内访问任何校内系统都不必重复验证…」。
- 修复点：`views.json:6683` 文案对齐，或（更可能正确）把基线改成现状——现状描述与 `plugin_session_store.dart:1-3` 的「只持久化服务端明确过期的 Cookie + 脱敏元数据」一致。建议改基线，需 lead 决定。

## A-16 [host-gap + plugin-gap]
- 判定：卡外观/状态点/单行省略/Switch.adaptive 已具备；**缺矩阵卡的紫色类型色**，且**无会话时打开开关不会先弹登录 sheet**。
- 证据（已满足）：`views.json:5990-6009/6138-6157/6324-6343`（`borderToneField`、`iconToneField`、`badge {{*StatusLabel}}`、`badgeToneField`）；渲染 `declarative_page.dart:2544`（`Switch.adaptive`）、`:2531-2539`（副标题 `maxLines: 1` + ellipsis）；状态点映射 `flows.json:10434-10464`（`success/syncing/needsLogin/offline/failed/partial` → `success/accent/warning/warning/danger/warning`，`none → 未同步 + neutral` 默认灰）。
- 证据（缺口 1，类型色）：`flows.json:11076-11086` matrix 的 `iconTone` 只取 `accent|neutral`，与 jwglxt（`:10112-10122`，蓝 accent）同色；基线要求 matrix 紫。`_v2ValidTones`（`declarative_page.dart:3670-3684`）没有紫档位。
- 证据（缺口 2，鉴权前置）：`flows.json:11720-11770` 三个 `toggleXxx` 只做 `storage_write + emit`，不判断 `authState`；渲染器 `declarative_page.dart:2478-2492` 的 `onChanged` 直接派发种子动作，没有「未登录先开表单」的钩子。
- 修复点：
  - 宿主（`lib/plugins/runtime/declarative_page.dart`）`V2SwitchRowSpec` 分支：新增节点字段 `loginGateField`（默认 `authState`）与 `loginGateEquals`（默认 `signedIn`）；`onChanged` 内若 `_resolveField(loginGateField) != loginGateEquals`，改为调用页面定义里 `loginSheetLabel` 指向的 `formSheet`（复用 `_openV2FormSheet`）。解析在 `lib/plugins/runtime/declarative_views_v2.dart:1566-1652` 同步加字段与 `_keys` 白名单。
  - 插件：三张卡声明 `loginGateField: authState`、`loginSheetLabel: 手机号登录`。需 `.96`。
  - 紫色：`_v2ValidTones`/`_v2ToneColor` 增 `violet`（`Color(0xFF7E57C2)` 族），`flows.json:11076-11086` matrix 启用态映射到 `violet`。
  - 建议断言（`test/declarative_sources_components_test.dart` 增例）：页面 `authState=signedOut` 时点开关，断言 `onSeededAction` **未被调用**且弹出 `formSheet`（`find.text('统一身份认证')` 命中）；`authState=signedIn` 时断言种子 `{value:true}` 到达并可 `toggleXxx`。

## A-17 [plugin-gap]
- 判定：进度条与三类结构化错误块都有，但错误块是 3 行（基线 2 行），且卡片没有「上次成功 N 分钟前」独立行。
- 证据：`views.json:6010-6024`（`progress` + `同步进度` + `正在同步`）、`:6026-6051`（`failed` 红块 + `最近错误 · 同步未完成` + `maxLines: 3`）、`:6053-6079`（`offline`）、`:6081-6134`（`needsLogin` + `需要验证码`）、三张卡同样结构 `:6173-6282`、`:6359-6469`。卡上无 `上次成功` 行，只有 `{{*StatusDetail}}` 单行副标题。
- 修复点：`views.json` 三处错误块 `maxLines: 3 → 2`；卡内加一行 `styledText value="{{jwglxtLastSuccessText}}"`（新增 emit，宿主已有 `authLastAtText` 同类格式化可复用 `_formatRelativeSessionTime`）。需 `.96`。

## A-18 [upgrade]
- 判定：拖拽条 36×4、标题 18px、副标题原文齐全；顶圆角是 20（基线 22），属全站唯一圆角。
- 证据：`views.json:5550-5551`（标题/副标题原文）；`declarative_page.dart:4420-4429`（`36×4` 拖拽条）、`:4431-4437`（`fontSize: 18, w700`）、`:4438-4448`（副标题 11.5/1.6）；圆角 `:4408-4411` `Radius.circular(kCardRadius)`，`kCardRadius = kRadius = 20`（`lib/ui/widgets/theme_page_kit.dart:25`、`lib/ui/theme.dart:23`）。
- 测试：`test/declarative_sources_components_test.dart:325` `v2 formSheet 多动作、反馈、倒计时与关闭策略`。

## A-19 [upgrade]
- 判定：标签、hint、phone_android 前缀、maxLength 11、counter 隐藏、16px/字距 1.5 全部命中。
- 证据：`views.json:5553-5562`（`label 手机号`、`hint 请输入绑定的手机号`、`prefixIcon phoneAndroid`、`maxLength 11`、`keyboard phone`）；渲染 `declarative_page.dart:4245-4246`（`maxLength`、`fontSize: 16`）、`:4217-4221`（`phone → letterSpacing 1.5`）、`:4249`（`counterText: ''`）、`:4250-4256`（`prefixIcon`）。

## A-20 [host-gap]
- 判定：字段侧全部命中（含 8 位、字距 3、倒计时文案、发送中 spinner），但发送按钮是竖排全宽 48 高，不是基线「宽 116 高 52、与动态码同排」。
- 证据（已满足）：`views.json:5563-5572`（`label 短信动态码`、`hint 6 位动态码`、`prefixIcon password`、`maxLength 8`、`keyboard otp`）、`:5583-5584`（`countdownSeconds 60`、`countdownLabel 重新发送({{seconds}}s)`）；渲染 `declarative_page.dart:4217-4221`（`otp → letterSpacing 3.0`）、`:4292-4296`（倒计时文案替换）、`:4308-4316`（loading 变 16px `CircularProgressIndicator`）、`:4283-4289`（loading/counting 期间禁用）。
- 证据（缺口）：`declarative_page.dart:4321-4354` 动作按钮只有 `minimumSize: Size(0, 48)`，布局在 `:4549-4557` 竖排 `for` 展开，没有 116 宽/52 高/与字段同排的形态。
- 修复点：`lib/plugins/runtime/declarative_views_v2.dart` 的 `formSheet.actions[i]` 增可选 `width`（number）与 `inlineWithField`（string，字段名）；`declarative_page.dart` `_V2FormSheetHostState.build`：对被标注的动作，用 `Row`（`Expanded(TextField)` + `SizedBox(width: 116)`）与对应字段并排，`_buildAction` 支持显式 `width/height`（52）。
- 建议断言：`declarative_sources_components_test.dart` 增例——声明 `actions:[{label:'获取动态码', inlineWithField:'code', width:116, height:52}]`，`tester.getSize(find.byType(FilledButton))` 期望 `Size(116, 52)` 且与 `code` 字段同 `Row`（`find.ancestor` 断言 `Row`）。

## A-21 [plugin-gap]
- 判定：两道校验都在，但文案用的是认证层原文（「手机号格式不正确」「请输入短信动态码」），不是 UI 层基线的「请输入正确的 11 位手机号」「请输入短信里的动态码」。
- 证据：`flows.json:5547-5551`（`assert phone matches ^1[3-9]\d{9}$ message 手机号格式不正确`）、`flows.json:5713-5718`（`checkCode empty:false message 请输入短信动态码`）。注意 A-31 的基线本来就是「手机号格式不正确」「请输入短信动态码」，两条基准自相矛盾。
- 修复点：建议把 A-21 基线改成认证层原文（一处文档改动，零代码）；若坚持 UI 文案，改 `flows.json:5551/5710/5716` 三处 message，需 `.96`。

## A-22 [upgrade]
- 判定：60 秒逐秒倒计时、成功走 `smsInfo`、失败走 `smsError` 均具备；默认成功文案少「请查收短信」。
- 证据：`views.json:5583-5584`（`countdownSeconds: 60`）；`declarative_page.dart:4078-4100`（`Timer.periodic` 逐秒 setState，归零移除）、`:4292-4296`（文案替换）；`flows.json:5661-5685`（`default_var w82SendMessageText → 动态码已发送`，`:5643-5649` 失败 message `发送失败`，`:5636-5642` 非 JSON `短信接口返回了非预期内容`）。
- 测试：`test/declarative_sources_components_test.dart:526` `v2 formSheet 倒计时失败不启动、成功重置并随表单释放`。
- 说明：基线默认文案是「动态码已发送，请查收短信」，现状「动态码已发送」——差半句，可随 `.96` 一并改。

## A-23 [plugin-gap]
- 判定：反馈区四种形态宿主全都实现了，但 `auth` 页的 formSheet 没声明 `progressField`/`progressTextField`，所以「提交中显示进度条 + message」不会出现。
- 证据：宿主 `declarative_page.dart:4452-4474`（success `check_circle_outline_rounded` + `infoColor`）、`:4475-4514`（error 盒 `alpha 0.10` 底 / `0.26` 边框 / `error_outline_rounded`）、`:4515-4548`（`progressField` → `LinearProgressIndicator` + `progressTextField` 文本）、`:4558-4569`（footer）；解析 `declarative_views_v2.dart:1668-1669` 已支持 `progressField`/`progressTextField`。制品侧 `views.json:5546-5601`、`:5692-5747`、`:5856-5911` 三处 formSheet 均未声明这两个字段。
- 修复点：`views.json` 三处 formSheet 加 `progressField: loginProgress`、`progressTextField: loginProgressText`；配合 A-31 在 `loginWithSms` emit 0.15/0.45。需 `.96`。
- 建议断言：`declarative_sources_components_test.dart:325` 的 formSheet 用例扩展——`progressField` 从 0→0.45 时断言 `LinearProgressIndicator.value == 0.45`，`progressTextField` 非空时断言文案可见。

## A-24 [host-gap + plugin-gap]
- 判定：`closeOnSuccess` 关表单已具备；缺「成功 SnackBar」和「statusMessage ?? 登录成功 / result.message ?? 登录失败」兜底，且失败时错误文案不会出现在表单里。
- 证据（已满足）：`views.json:5586-5595`（`登录 action loginWithSms tone accent closeOnSuccess true`）；`declarative_page.dart:4199-4204`（`closeOnSuccess → Navigator.pop`）。
- 证据（缺口，宿主）：`external_plugin_page.dart:842-850` 流程异常只 `_showMessage(_friendly(error))` 弹 SnackBar，**不写回页面变量**，故 `errorTextField: smsError`（`views.json:5599`）在 assert 失败时永远看不到文案；`_writebackFailureFields`（`:1331-1339`）也只写 `syncResult*`。成功侧没有任何 SnackBar。
- 证据（缺口，插件）：`loginWithSms` 成功只 emit `authPhoneMasked`（`flows.json:6109-6113`），没有 `smsInfo = statusMessage ?? 登录成功`。
- 修复点：
  - 宿主 `lib/ui/external_plugin_page.dart` `_runActionWithSeedChecked` 的 `catch`：若当前打开的是 formSheet 且页面声明了 `errorTextField`，把 `_friendly(error)` 写进该变量（`_data[errorField] = message`）再 `setState`，而不是只弹 SnackBar；同理 `closeOnSuccess` 关闭时用 `successMessageField ?? '登录成功'` 弹一次 SnackBar。
  - 插件：`loginWithSms` 末尾 `emit smsInfo = {{statusMessage}}`（空则 `登录成功`）。需 `.96`。
  - 建议断言（`test/source_sync_flow_test.dart` 或新增 `test/plugin_form_sheet_feedback_test.dart`）：合成 formSheet + 必然抛 `PluginFailure('FLOW_ASSERT','账号或动态码不正确')` 的动作，点击后断言 sheet **仍打开**、`find.text('账号或动态码不正确')` 命中、且 `smsError` 变量等于该文案；成功路径断言 sheet 关闭且出现 `登录成功` SnackBar。

## A-25 [upgrade]
- 判定：遮罩不可关、图标+标题、hint、78 高白底圆角 10 图片区、两种降级文案、取消/确定全部具备。
- 证据：`lib/ui/widgets/plugin_interaction_dialogs.dart:22-31`（`barrierDismissible: false`）、`:224-234`（`Icons.verified_user_outlined` 18 + `需要验证码`）、`:241-247`（`challenge.hint`）、`:251-263`（`height: 78`、`Colors.white`、`kDecorRadius = 10`）、`:264-273`（空字节 `验证码图片获取失败`）、`:278-286`（解码失败 `图片无法显示`）、`:320-326`（`取消`/`确定`）。
- 测试：`test/plugin_captcha_dialog_parity_test.dart:48/63/85/95`（四例，全绿）。

## A-26 [host-gap]
- 判定：字符集限制、8 位、20px/字距 6/居中、hint、回车提交、空值不提交、按钮语义、trim 全部具备；**缺提交前自动大写**。
- 证据：`plugin_interaction_dialogs.dart:295-299`（`FilteringTextInputFormatter.allow([A-Za-z0-9])`、`maxLength: 8`、`onSubmitted`）、`:300-306`（`fontSize 20 / letterSpacing 6 / w600 / center`）、`:307-315`（`hintText 输入图中字符`）、`:210-214`（`_submit`：`trim()` 后空值 return，否则 `pop(text)`——**未 `toUpperCase()`**）、`:294`（只有键盘 `TextCapitalization.characters` 提示，物理键盘/软键盘都不会改变实际值）。
- 修复点：`lib/ui/widgets/plugin_interaction_dialogs.dart` `_PluginCaptchaDialogState._submit`：`Navigator.of(context).pop(text.toUpperCase())`。
- 建议断言：`test/plugin_captcha_dialog_parity_test.dart` 现有用例 `:112`（`输入仅保留字母数字、最多 8 位，回车提交 trim 后文本`）追加一步——输入 `ab3d` 回车，断言返回 `'AB3D'`；`:139` 保持空白不提交。

## A-27 [plugin-gap]
- 判定：登录/开关/发码三个端点都在制品里（宿主无 `CasConfig` 常量表，等价物是 flows 内联 URL）；`/authserver/logout` 仍然 0 命中。
- 证据：`flows.json:5557`（`getMobileSmsLoginSetting`）、`flows.json:5613`（`getDynamicCode`）、`flows.json:5720-5723`（`login?service=…jwxt…/sso/zfiotlogin`）、`flows.json:7334/8077/8820`（aexp `/swust/`、matrix `studentPortal`）；`grep authserver/logout flows.json` → 0。`flows.json:6332-6360` 的 `signOut` 只做 `session_logout`（`views.json:5749-5766` 的退出 dialog 也只是绑 `signOut`）。
- 修复点：`flows.json` `signOut` 首步前插 `request GET https://cas.swust.edu.cn/authserver/logout`（`optional: true` 忽略失败，移动 UA），再 `session_logout`。需 `.96`。
- 说明：制品里 origin 一律 `https://cas.swust.edu.cn`，基线常量是 `http://`；现状更安全，建议改基线。

## A-28 [upgrade]
- 判定：CAS 用移动 UA、业务页用桌面 UA 的双 UA 分工成立，且整轮同步复用同一组（UA 从 storage 读，只在登录成功时推进）。
- 证据：`flows.json:5540-5545`（`storage_read ua.mobile` → CAS 发码请求头 `:5559`）、`flows.json:5724-5726`（CAS 登录页 GET 用 `{{uaMobile}}`）、`flows.json:5692-5697`（读 `ua.desktop`）、`flows.json:6081/6082`（菜单 API 用 `{{uaDesktop}}`）。
- 说明：池化与轮换是**确定性下标轮转**而非基线 `rollUserAgents()` 的随机（见 A-42）。

## A-29 [upgrade]
- 判定：`?service=` 拼接、移动 UA、跟随重定向、`execution` 多级兜底都在；非 2xx 文案是运行时的「步骤 X 返回状态 N」，不是基线的「统一身份认证不可达（HTTP N）」。
- 证据：`flows.json:5720-5730`（`login?service=…` + `saveUrlAs: loginUrl` 拿到跟随重定向后的最终 URL）、`flows.json:5739-5755`（regex 取 `name="execution"` 非 `$` 值 → `fallback_value e1s1`）；非 2xx：`declarative_flow.dart:356-361`（`FLOW_HTTP_STATUS` / `步骤 ${step.id} 返回状态 ${response.status}`）。
- 说明：文案差异已由 `_friendly()` 归一，若要逐字对齐需给 `request` 算子加 `errorLabel`，性价比低，建议改基线。

## A-30 [upgrade]
- 判定：开关接口 + `success && bind` 门禁、手机号校验、POST `mobile`、`msg` 回显、三类错误文案全部在制品里逐条命中。
- 证据：`flows.json:5554-5565`（GET `getMobileSmsLoginSetting`，移动 UA + CAS Referer/Origin）、`:5578-5583`（非预期内容 `短信登录开关返回了非预期内容`）、`:5585-5590`（`success!=true`）、`:5592-5608`（`bind!=true` → `移动端短信登录已关闭，请使用电脑端登录`）、`:5610-5624`（POST `getDynamicCode` form `mobile`）、`:5636-5642`（`短信接口返回了非预期内容`）、`:5643-5649`（`success=false` → `发送失败`）、`:5651-5666`（`msg` 回显 / 默认 `动态码已发送`）。
- 说明：①默认成功文案缺「请查收短信」；②基线的「异常「请求失败：$e」」在现状是传输层 `SESSION_TRANSPORT_*` 固定文案（`io_session_network_transport.dart:690-696`）。③`.82` 验证器今天编译不过（见文首工具链说明），本行证据改为制品逐字段核对。

## A-31 [plugin-gap]
- 判定：校验文案、六个提交字段、Referer/Origin、移动 UA 全部命中；**「打开统一身份认证」(0.15)/「提交登录」(0.45) 进度没输出**。
- 证据：`flows.json:5705-5718`（`手机号格式不正确` / `请输入短信动态码`）、`:5757-5773`（`username/dynamicCode/execution/_eventId=submit/lm=dynamicLogin/geolocation`）、`:5761-5764`（Referer/Origin）、`:5724-5726`（`{{uaMobile}}`）；`loginWithSms` 全文无 progress emit。宿主侧已支持展示（`declarative_page.dart:4515-4548`）。
- 修复点：`flows.json` `loginWithSms` 在 `openLoginPage` 前 `emit loginProgress=0.15`、`loginProgressText=打开统一身份认证`，`submitLogin` 前 `0.45 / 提交登录`；`views.json` 对应 formSheet 加 `progressField/progressTextField`（同 A-23）。需 `.96`。

## A-32 [upgrade]
- 判定：密码 + 图形验证码通道、取图弹窗、`hint` 原文、六字段 POST 全部具备；`needCaptcha=true` 返回分支与取消文案语义不同。
- 证据：`flows.json:15504-15508`（`assert contains captcha` → 失败 `统一身份认证未返回图形验证码，无法执行验证码恢复`）、`:15511-15518`（`<img ... captcha` 取路径）、`:15520-15535`（拼 `authserver/{{captchaPath}}` 取 base64）、`:15537-15542`（`op captcha` + `hint 请输入统一身份认证的图形验证码`，与基线原文一致）、`:15544-15560+`（POST 六字段）。
- 说明：取消走通用 `FLOW_CAPTCHA_CANCELLED`（`declarative_flow.dart:565-573`，文案「用户取消了验证码输入」），基线是 `CaptchaChallenge(id:'cas')` + 「已取消验证码输入」；无图形验证码的密码页直接失败退出（基线是返回 `needCaptcha=true` 让调用方决定）。这两点建议改基线而不是加算子。

## A-33 [upgrade]
- 判定：会话复核走宿主 `session_verify`（等价 `ensureService`），失效/离线/其他三类错误分类都在，中文文案未逐字复刻。
- 证据：`lib/plugins/runtime/host_broker.dart:263-277`（`verifySession`：非 `signedIn` 抛 `SESSION_VERIFY_FAILED` + `会话已过期或未处于待验证状态，请重新登录`）；离线分类 `io_session_network_transport.dart:690-696`（`SESSION_TRANSPORT_TIMEOUT/NETWORK/TLS/HTTP`）+ `external_plugin_page.dart:1349-1357`（`_isOfflineError` 四码集合）；401 判定 `:1341-1347`（`FLOW_HTTP_STATUS` 且消息含 `返回状态 401|403`）。基线的 10 个网络错误关键词已被传输层异常类型取代（`SocketException → NETWORK`、`HandshakeException → TLS`），覆盖等价。
- 说明：文案差异（「连不上学校服务器，请确认已连接校园网或开启 atrust」）建议改基线或统一到 `_friendly()`。

## A-34 [plugin-gap]
- 判定：`isSessionAlive` 等价物存在（`session_verify`），清空会话也做了；**GET `/authserver/logout` 仍然没有**。
- 证据：`host_broker.dart:279-284`（`logoutSession` → `session_logout` 记录 + 清运行会话）、`flows.json:6336-6338`（`signOut` 首步 `session_logout`）；`grep authserver/logout flows.json` → 0。
- 修复点：同 A-27（`signOut` 前置一个 `optional: true` 的注销 GET）。需 `.96`。

## A-35 [upgrade]
- 判定：`ticket=ST-` 提取、停留 CAS 判失败、落到业务域即成功、登录表单特征判失败四条都在；302/303+Location 分支与进度回调不可复刻（宿主自动跟随重定向）。
- 证据：`flows.json:6052-6067`（regex `ticket=(ST-[^&\s"']+)` → `loginTicket`）、`:6045-6050`（`finalUrl notContains cas.swust.edu.cn` → `登录未通过，请检查手机号与动态码`）、`:6038-6043`（`w82LooksGuard`：仍像登录页即失败）、`:6069-6074`（落到 `jwxt.swust.edu.cn` 成功，无票据也算）、`:6076-6107`（菜单 API 三连断言）。
- 说明：基线 0.8/1.0 进度文案同上（A-31/A-23 一起补）；服务端错误原文不透传，只有固定文案。

## A-36 [upgrade]
- 判定：三条规则与基线一一对应。
- 证据：`flows.json:6045-6050`（停在 `cas.swust.edu.cn` → 失败）、`:6069-6074`（落到目标 host → 成功）、`:6022-6043`（`dynamicCode|password` + `name="lm"` 同时命中判定「还是登录页」，未命中即视为已离开登录表单 → 成功）。

## A-37 [upgrade]
- 判定：三项识别逻辑全部具备，且比基线更严格（同时要求字段与 `lm`）。
- 证据：`flows.json:5940-5969`（分别提取 `dynamicCode`、`name="password"`、`name="lm"`）、`:5971-6035`（两者取并集 + 与 `lm` 求与）、`:5739-5755`（`execution`：regex 取非 `$` 值 → 可选 → `e1s1` 回退）；`captcha` 图发现 `:5780-5799`（`<img` 且 `src|id|class` 含 captcha，或结果页出现「请输入验证码」）、`:15511-15518` 同款正则取路径。

## A-38 [plugin-gap]
- 判定：九级选择器优先级已按基准顺序实现并保留空值过滤；**缺 span/div/p/li ≤40 字关键词兜底**。
- 证据：`flows.json:5835-5920`（`w65ErrorRowsPrimary` 放 `#msg/.alert-danger/.error/#errorDiv/.authError/#errormsg/#mobileError/.auth_error`，`w65ErrorRowsLast` 放 `.error-msg`，`w65ErrorRowsAll/appended` 合并后 `filter_list notEmpty` 取首条，`fallback_value` 收敛空值）。
- 修复点：`flows.json` 该流程末尾追加一步 `parse_html_records`（或 `extract_links`）扫 `span/div/p/li` 文本，`filter_list` 里加 ≤40 字 + 含「动态码|手机号|不存在|错误|失效|超过」两个条件，作为 `w65ErrorRows` 的空值兜底。需 `.96`。

## A-39 [plugin-gap]
- 判定：三条主服务 URL 与 `aexpHome` 都在（但 `aexpHome` 是业务页而非 CAS service），`soa` 完全没有。
- 证据：jwxt `flows.json:5723`、aexp `/swust/` `flows.json:7334`、matrix `studentPortal` `flows.json:8820`、aexpHome `flows.json:7447`（`/aexp/stuIndex.jsp`）；`grep -E 'soa\.|/soa' flows.json` → 0。
- 修复点：若要保留「一站式大厅」入口，在 `views.json` 常用入口或 `flows.json` 新增 `soa` service 常量（`https://cas.swust.edu.cn/authserver/login?service=<soa 地址>`）。需 `.96`；若产品上不再提供 soa，改基线。

## A-40 [upgrade]
- 判定：13 条移动 UA 与基线逐字一致（Chrome Android 5 / Edge Android 2 / Safari iOS 3 / Firefox Android 2 / 微信 1）。
- 证据：`flows.json:6232-6251`（`w63UaMobileRolled.values` 0–12）；基线 `git show v5.1.1:lib/auth/user_agents.dart` 的 `_mobileAgents`（Pixel 8 131、SM-S918B 130、NX302J 129、V2118A 128、2211133C 127、EdgA 131/130、iOS 17.6/18.1/17.4、Firefox 132/131、MicroMessenger 8.0.49.2600）逐条相同。

## A-41 [upgrade]
- 判定：11 条桌面 UA 与基线逐字一致（Chrome Win 3 / Edge Win 2 / Chrome macOS 2 / Safari macOS 2 / Firefox Win 2）。
- 证据：`flows.json:6293-6308`（`w63UaDesktopRolled.values` 0–10）；基线 `_desktopAgents` 逐条相同。

## A-42 [plugin-gap]
- 判定：`roll()`/`fixed`/`mobileCount`/`desktopCount` 四项都没有；现状是确定性下标轮转，只在登录成功时推进。
- 证据：`flows.json:6200-6323`（`storage_read ua.mobileIndex` → `map_value` 0→1→…→12→0 得到下一值 → `storage_write ua.mobile` + `ua.mobileIndex`；桌面同构 0→10→0）；无随机源（制品里唯一一处 `random_string` 在 `flows.json:15382-15386`，是 CAS 密码盐 `casRandPrefix64`，与 UA 无关）、无 `fixed` 测试入口、无池大小暴露。
- 修复点：若要严格对齐基线，新增 `op` 或复用 `random_string` 取随机下标（0..12 / 0..10）后 `map_value`；并在页面上下文暴露 `uaMobileCount=13`、`uaDesktopCount=11`。需 `.96`。**建议改基线**：确定性轮转对「不指纹化」这个目的等价，且可复现测试。

## A-43 [upgrade]
- 判定：通用强类型 `SchoolProfile` 覆盖基线的全部接口字段，序列化可 round-trip。
- 证据：`lib/school/school_profile.dart:462-669`；测试 `test/school_profile_registry_test.dart:143` `学校档案覆盖 A-43 全部字段并可无损序列化`、`:169` `学校档案拒绝未知字段、非法来源和越界日期`（两例全绿）。

## A-44 [plugin-gap]
- 判定：宿主字段与校验齐备，但仓库里没有任何 SWUST 档案实体内置（`lib/school/swust_school.dart` 在当前树不存在），插件也还没发布 `school.profile`。
- 证据：`lib/school/school_profile.dart:462-498`（字段与校验）；`glob **/swust_school.dart` → 无命中；`plugin_store_service.dart:423-451` 只按已启用插件重建档案；这与 `docs/PRODUCT_EDITION.md`「学校名称/域名/认证不得内置」一致。
- 修复点：在插件 0.1.96 增 `assets/school.profile.json`（id `swust`、name/shortName/tagline、casBaseUrl、vpnHint、sourceKinds `[jwglxt, aexp]`）；宿主无需改。

## A-45 [plugin-gap]
- 判定：`register/byId/all`、空注册表抛错、`resolve` 回落、按来源原子替换与清理全部具备；基线里的 `registerBuiltinSchools`+`SwustSchool` 是**被产品边界有意移除**的，真正的缺口是插件没发布档案。
- 证据：`lib/school/school_profile.dart:671-756`（`SchoolProfileRegistry`：`all` 排序、`byId`、`fallback` 空表抛 `SCHOOL_PROFILE_REGISTRY_EMPTY`、`resolve = byId ?? fallback`、`replaceAll`/`removePlugin`/`clear`）；`lib/plugins/marketplace/plugin_store_service.dart:423-451`（安装/更新/启停/卸载后重建）；测试 `test/school_profile_registry_test.dart:201` `注册表按插件来源原子替换并在停用/卸载时清理，不提供内置回落`、`test/school_profile_plugin_lifecycle_test.dart`（安装→停用→启用→卸载）。
- 修复点：同 A-44（发档案）；矩阵里把 `registerBuiltinSchools` 改成「插件提供 `school.profile`」。

---

## 统计（45 条）

| 分类 | 条数 | 条目 |
| --- | --- | --- |
| upgrade | 26 | A-01,02,03,04,06,07,08,09,10,11,12,18,19,22,25,28,29,30,32,33,35,36,37,40,41,43 |
| host-gap | 5（其中 2 条同时含 plugin-gap） | A-05, **A-16**, A-20, **A-24**, A-26 |
| plugin-gap | 14 | A-13,14,15,17,21,23,27,31,34,38,39,42,44,45（+ A-16、A-24 的插件侧） |

## 按影响行数排序的前 5 个 host-gap

1. **A-24**（影响 4 条：A-24/A-22/A-23/A-13 的反馈闭环）——formSheet 动作失败不写回 `errorTextField`，失败文案用户看不见；成功也没有 SnackBar。改 `external_plugin_page.dart:842-850`。
2. **A-05**（影响 3 条：A-05/A-03/A-07 共用的相对时间与空态）——`_formatRelativeSessionTime` 缺「N 天前」，`pluginSessionFields` 空态缺「校园账号/尚未」。
3. **A-16**（影响 3 条：A-16/A-13/A-09）——开关无鉴权前置（应与「未登录先弹登录 sheet」「验证码恢复入口」串起来），另缺 matrix 紫色档位。
4. **A-20**（影响 3 条：A-20/A-19/A-23 的登录表单布局）——formSheet 动作按钮缺 `width/inlineWithField`，发送码按钮无法做到 116×52 同排。
5. **A-26**（影响 2 条：A-26/A-32）——验证码提交未 `toUpperCase()`，影响所有图形验证码流程（登录、三源同步、恢复）。
