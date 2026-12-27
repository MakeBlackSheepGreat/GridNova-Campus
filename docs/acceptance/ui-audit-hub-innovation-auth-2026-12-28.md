# 综合页 / 创新班 / 数据源 UI 独立审计（0.1.77 基线，2026-12-28）

> 本文件是只读 UI 审计报告，不修改插件版本、不改 catalog、不签名正式包、不提交 git。
> 覆盖范围：`hub`、`innovation`、`innovationDetail`、`auth`（仅 UI 排版/配色/留白，不含 CAS 网络协议）及综合页延伸子页 `jwPortal` 的结构审查。
> 避开范围：成绩（`academics`）、考试分段、培养方案（`plan`）、学分（`credit`）、校历（`calendar`）。
> 后续实现由 `hub_ui_fixes` 在独立版本切片（`.79` 等）承接；本报告中的差距描述以 `0.1.77` 为实测基线，`.79` 工作树已修复项在文末单列。

## 1. 验证方式与证据路径

- 合成 widget 测试（新增独立文件，不碰并行测试文件）：
  - `test/ui_alignment_audit_hub_innovation_test.dart`
  - 命令：`flutter test --no-pub test/ui_alignment_audit_hub_innovation_test.dart --reporter expanded`
  - 结果：**6/6 通过**（断言记录的是 0.1.77 的实测现状差距，修复后需同步更新期望值）；`flutter analyze --no-pub test/ui_alignment_audit_hub_innovation_test.dart` 无告警。
- 模拟器实测：AVD `gridnova_api36`（`emulator-5554`），隔离用户 `user12`（`GridNovaOfflineQA`），雾蓝浅色主题，工作树 debug 包 + 本地 QA 临时密钥签名的 `0.1.77`（keyId `ed25519:2005c4654664534c`，SHA-256 摘要 `aa92021169a680eecb702f0f4a54d8485da721043b4c518950fbd2efa10cea33`，仅本地测试签名，非正式签名）。全程离线，未登录、未触发同步。
- 截图目录：`build/ui-audit/`
  - 综合页：`hub-01.png`（首屏）、`hub-02.png`（统一认证入口副标题两行、特色培养/学习分组顺序）、`hub-manage.png`（管理综合页弹窗）。
  - 创新班：`innov-01.png`（搜索 + 分组列表，页内无招生简章卡，底部有悬浮胶囊底栏）、`innov-detail-01.png`、`innov-detail-02.png`（滚到中段，正文行被胶囊底栏遮挡）。
  - 数据源：`auth-01.png`（首屏）、`auth-02.png`、`auth-bottom.png`（底部留白正常，底栏不遮挡「关于登录」卡）、`auth-login-sheet.png`（「获取动态码」独占整行）。
- 子代理协作说明：按要求尝试委派 `opencode-go/deepseek-v4.1-flash` 做只读审查，经桌面版内置 `opencode-cli.exe run --standalone` 调用（npm 的 `opencode` 入口缺失 `opencode.exe`）。子代理完成了大量源码读取，但在最终生成报告前长时间停在工具调用后未产出最终文本，已终止该子进程；本报告结论均由主审计直接核查源码、合成测试和真机截图得出。

## 2. 综合页 `hub`（`0.1.77/views.json:3531` 起）

| 编号 | 差距（0.1.77 实测 + 静态核对） | 基线依据 | 实现位置与建议 |
| --- | --- | --- | --- |
| H-03 | 顶部「入口访问说明」用 `panel tone: hero`（`views.json:3580-3625`），雾蓝下是蓝底蓝字；基准是 warning 10% 浅底、warning 32% 边框、warning 色标题与图标、10.5px textTertiary 正文，文案为「校历和校园档案离线可用。教务系统需连接校园网或先登录 aTrust。」。当前 64 字正文折 2 行。 | `build/v511_hub.dart:884-925`（基准源码） | 视图改 `tone: warning`（`.79` 已改），文案取舍需登记；面板圆角 11 与基准 13 差 2dp。 |
| H-20 | 所有普通分组卡声明 `panel tone: card`，宿主 `declarative_page.dart:1435-1444` 在浅色下把 `card` 渲染为 `Color.alphaBlend(onSurface 8%, surface)`，截图 `hub-01.png` 呈明显中灰底。 | 基准 `_Card` 用 `surfaceContainer`（近白浅底）+ outline 边框，圆角 14（`build/v511_hub.dart:805-820`）。 | **宿主通用默认值**：修改 `tone: card` 会影响全部插件所有卡片。若只想对齐 hub，可在 `panel` 参数中补显式 `surfaceContainer` 填充选项或用宿主支持的非 card 色调，不要在无回归评估时全局改 `card`。hub 各分组卡 radius 为 12/13，基准为 14。 |
| H-04 / H-05 / H-27 | 区块为 6 个，多「教务服务」，manage `calendar` 标签为「学习」。顺序由 flow `refreshHub` 的 `storage_read default` 决定，当前 `hub_order` 默认串把 `jw` 放在第二位。实测 `state.json` 持久化顺序为 `["jw","innovation","calendar","shuttle","contacts","facilities"]`，所以截图里「学习」排在「特色培养」后面。 | 基准 5 区块顺序：学习、特色培养、校园班车、校园电话、校园服务（`build/v511_hub.dart:80-127`）；管理标签 `calendar` 为「学习与教务入口」（`build/v511_hub.dart:145-151`）。 | 属已登记的范围扩展（教务网页入口收口），若要保留扩展需在 parity 计划里明确口径，否则恢复 5 区块映射；调整默认 `hub_order` 只影响无持久化存储的新用户。 |
| H-11 | `actionRow` 标题行 `maxLines: 1` + ellipsis，内联徽标 `_V2InlineBadge`（`declarative_page.dart:4662`）无 shrink/wrap 保护；`actionRow` 的 `subtitle`（`declarative_page.dart:2300-2306`）没有 `maxLines` 和 ellipsis。 | 基准 `_LinkTile`（`build/v511_hub.dart:470-510`）subtitle 同样未写 maxLines，但文案短（单行）。 | 实测「打开官方统一认证」副标题 31 字在 360/320dp 下折成 2 行（`hub-02.png`）。缩短副标题（如「图形验证码 / 交互验证手动完成」）即可恢复单行；若要通用能力，可在 `actionRow` 增加可选 `subtitleMaxLines`（默认保持现状避免回归）。 |
| H-33 / H-34 / H-35 | 班车行 `sheet variant: row`（`views.json:2184` 渲染）标题 `maxLines: 2`，副标题无 `maxLines`；校园电话用 `actionRow trailingText`（`declarative_page.dart:2308-2318`），`trailingText` 未设 `maxLines`/`softWrap: false`，长号码在 320dp/1.3x 有折行风险；校园服务行写死 `flex: [1,3]`（`views.json:4070` 等 4 处），左侧名称固定 25% 宽，右侧值 75% 宽且 `maxLines: 2`。 | 班车基准见 `build/v511_hub.dart:596-700`；设施基准是名称自然宽 + `Expanded` detail（`build/v511_hub.dart:773-791`），padding `16,12,16,12`。 | 校园服务 `flex` 改 `[0,1]`（协议 1.16 支持 `flex: 0` 自然宽）+ 右侧 `align: end`；`trailingText` 建议宿主补 `maxLines: 1, overflow: TextOverflow.ellipsis`（电话号本身无空格，通常不折行，风险较低）。设施行上下 padding 为 8，基准为 12。 |
| H-06 | 页尾说明卡文案在基准两句后追加了「；新增网页入口统一收口在「教务服务」等分组中。」（`views.json` hub 末尾 panel），圆角 12、padding 10。 | 基准 `_Note`（`build/v511_hub.dart:519-552`）：padding 14、圆角 14、11px 文案「这里的内容都是公开信息，不需要登录。校历数据内置在应用里，离线也能看。」 | 若保留 6 分组则文案追加有解释作用，需注明差异。 |
| H-21 | 管理弹窗宿主 `_V2ManageDialog` 在 360dp 屏实测标题/列表/三按钮单行排列正常（`hub-manage.png`），项名「教务服务」「学习」。 | 基准宽 420 高 310（`build/v511_hub.dart:192-203`）。 | 宿主通用 `_V2ManageDialog` 未逐值限制宽 420/高 310；属于通用组件差异，不建议全局强改。 |

## 3. 创新班 `innovation` 与 `innovationDetail`（`views.json:4716`、`4831`）

| 编号 | 差距 | 基线依据 | 实现位置与建议 |
| --- | --- | --- | --- |
| I-04 | 创新班列表页 `innovation` 内没有「招生简章」卡，招生简章只放在 hub「特色培养」面板第二行。 | 基准创新班页在搜索框下直接渲染 `_AdmissionTile`（accent 9% 底、accent 30% 边框、13px accent 标题「招生简章」、副标题「历年招生简章在教务处网站，点击跳转」、open_in_new 图标，`build/v511_innovation.dart:157-199`）。 | 在 `innovation` 的 `collection.header` 里加一张 accent/tinted `actionRow`（label「招生简章」、subtitle 基准文案、url 用招生简章链接、`target` 注意基准是外部浏览器 `externalApplication` 而非内置浏览器）。 |
| I-07 / 组头 | 依托单位组头由 `_V2CollectionGroupHeader` 渲染（`declarative_page.dart:4881`）：3×12 竖条、12px w700、`{{count}} 个` 10.5px，均与基准一致（`innov-01.png` 实测良好）。 | `build/v511_innovation.dart:202-235` | 无需改。 |
| I-08 / I-09 / I-10 | 班级卡标题 `cardTitle`（13.5px、w600、行高 1.35）与基准一致；摘要 `tiny`（10.5px）+ `maxLines: 2` + ellipsis 一致；但 `V2TextSpec` 的 `tiny` 行高固定为 `1.5`（`declarative_page.dart:1535-1545`），基准为 `1.5`（一致）。卡间距 `itemBottomPadding: 8` 一致，组后多 `SizedBox(height: 6)`。 | `build/v511_innovation.dart:240-285` | 卡片排版基本对齐。 |
| 详情页底栏遮挡 | 0.1.77 `innovationDetail` `listPadding.bottomNav: false` 且 `bottom: 24`（`views.json:4870-4876`）。但 `ExternalPluginPage` 内部路由跳转只压入 `_history`（`lib/ui/external_plugin_page.dart:390`），不推出外层 `Navigator`，因此 HomePage 的悬浮胶囊底栏仍常驻在底部。实测滚到底也无法让末段越过胶囊底栏（`innov-detail-02.png`）。 | 基准详情页是独立 `Navigator.push` 的全屏路由，底部无胶囊底栏，ListView bottom 40（`build/v511_innovation.dart:315-335`）。 | `.79` 已把 `innovationDetail` 改为 `bottomNav: true`（bottom 32），可解决遮挡。另一个选择是在 `ExternalPluginPage` 进入非根页面时隐藏底栏，但那属于宿主导航改动。 |
| 详情页顶部卡片 | `innovationDetail` 在 `paragraphs` 上方多放了一张 `panel tone: hero` 标题卡，重复 `{{className}}` 和「创新实践班介绍 · 分节速览」（0.1.77 `views.json:4838-4870`）。 | 基准详情页 AppBar 标题即班级名，body 直接从 `item.paragraphs` 开始渲染，padding top 8 / bottom 40。 | 去掉多余 hero 卡（或减少间距），`paragraphs` 节点本身行高 13px/1.75、标题 3×13 + 14px w700 accent、上 18 下 10 与基准 I-13 完全一致（`declarative_page.dart:2556-2610`）。 |
| 全局底栏 padding 注意 | 宿主 `DeclarativePage`（`declarative_page.dart:256-259`）在 `bottomNav: true` 时加的是 `bottomNavPadding(context) + listPadding.bottom`；`bottomNavPadding`（`lib/ui/breakpoints.dart:135`）已含胶囊高度 78 + 系统 inset + 16，因此手机竖屏实际底部留白约 **118–140dp**，远大于基准的 32dp。 | 基准 `bottomNavPadding` 只适用于有悬浮底栏且自行计算 insets 的旧页。 | `bottomNav: true` 虽安全但底部会留一大块空白（0.1.77 `innovation` 列表 `bottom: 8` 时截图底部有一整块空隙）。如追求紧凑可改 `bottomNav: false, bottom: 108`（108 ≈ 66 胶囊 + 12 间距 + 30 余量），需真机复核。 |

## 4. 数据源 `auth`（仅 UI，矩阵 A 系列 UI 项）

| 编号 | 差距 | 基线依据 | 实现位置与建议 |
| --- | --- | --- | --- |
| 顶部网络提示（关联 A-03 区域） | `auth` 第一个 `panel`（child 0）为 `tone: surface`（白底），图标 `wifiTethering` 用 `tone: warning`，但标题「需校园网 WiFi 或 aTrust VPN」用了 `color: accent`（蓝色），图标与标题颜色不一致（`auth-01.png`）。 | 基准 `_CampusNetworkNotice`（`build/v511_sources.dart:317-360`）：warning 8% 底 + warning 35% 边、标题「需要校园网环境」warning 色 13px w700、正文 11.5px 行高 1.65。 | 视图改 `tone: warning`（或加半透明 warning 面板）+ 标题 `color: warning`；正文文案与基准不同属产品文案差异，需登记。 |
| A-07 | 上次同步行绑 `{{lastSuccessfulSyncText}}`，宿主注入文案是「上次成功同步 yyyy-MM-dd HH:mm」（`auth-01.png`），与基准「上次同步成功  yyyy-MM-dd HH:mm」词序不同。 | `build/v511_sources.dart:72-76`。 | 视图或快照投影调整词序（改视图字符串拼接需快照给纯时间，改快照需同步对应测试）。 |
| A-08 | 分组头 `row`（child 5）两个 `styledText` 未写 `flex`，宿主 `V2RowSpec` 默认按等权 `Expanded(flex: 1)` 分配，且 `styledText` 默认 `align: start`。实测「2 / 3 已启用」文字右缘在 x≈298.9，而内容右缘在 x=344，计数悬在行中间偏左（`auth-01.png`）。 | 基准 `Row` + `Spacer()` 使计数贴右（`build/v511_sources.dart:78-94`）。 | 纯视图修复：`row.flex: [1, 0]`，右侧 `styledText` 写 `"align": "end"`（协议支持 `align`，解析在 `declarative_views_v2.dart:989-995`）。 |
| A-10 | 老教务 matrix 卡与新教务、实验教务三张卡直接平铺（child 6/7/8），全视图 JSON 检索「旧系统」「不建议使用」「矩阵教务是老系统」均为 false。该分组在 `.33` 存在过，`.46` 起消失。矩阵 A-10 目前标「已具备」，依据是 `.33` 的旧设备记录，与现行视图不符。 | 基准 `build/v511_sources.dart:97-135`（「旧系统」标题 + warning「不建议使用」徽标 + 10.5px/1.6 说明 + matrix 卡）。 | 在 `auth` child 8（matrix panel）前插入「旧系统」分组头（`wrap` 放 `styledText` + `badge tone: warning`）与说明 `styledText`；或将 A-10 矩阵状态如实降为「部分」。 |
| A-11 | 轻量同步/全量按钮（child 9）`flex: [3,2]`、`height: 44`、轻量 `tone: accent` + `refresh` 图标、全量 `tone: surface` + `cloudDownload` 图标均正确；但宿主全局按钮主题 `minimumSize: Size(0, 48)`（`lib/ui/theme.dart:279`）使实测按钮高度为 **48.0**（合成测试实测），既不是声明的 44，也不是基准的 46。 | 基准 `minimumSize: Size(0, 46)`、`flex 3 / 2`（`build/v511_sources.dart:238-275`）。 | 若坚持 46，需在视图按钮上支持 `height` 覆盖 `minimumSize`（`V2ButtonSpec` 渲染处 `declarative_page.dart:3232` 用 `minimumSize` 传的是 `node.height`，但 Material 按钮主题 `minimumSize` 会兜底，需 `SizedBox(height: 46)` 包外层或改主题）。视觉 46 与 48 仅差 2dp，优先级低。 |
| A-12 | 常规同步提示文案（child 11）为「轻量同步只更新本学期课表、考试和已启用的实验课。已安装并启用的数据源直接写回，同步结果汇总展示。」，缺少基准后半句「成绩可在成绩页下拉刷新。」 | 基准 `build/v511_sources.dart`（A-12 行：「…成绩可在成绩页下拉刷新。」） | 视图 `styledText` 补回基准文案（注意成绩页下拉本身仍未接网络同步，文案若写「成绩页下拉刷新」会造成预期落差，需主计划定夺）。 |
| A-15 | 「关于登录」卡（child 13）正文与基准不同（改成了持久 Cookie 复核说明），`caption` 12.5px、默认行高 1.35（`declarative_page.dart:1535-1545`），比基准 11.5px/行高 1.7 更紧、更挤（`auth-02.png`）。 | 基准 `build/v511_sources.dart:166-176`：11.5px、`height: 1.7`。 | 宿主 `styledText` 目前不支持自定义 `lineHeight`（只有 `fontSize` 参数），长正文用 `caption` 行高 1.35 偏紧。可考虑在协议允许范围给 `styledText` 增可选 `lineHeight` 参数，或正文样式用 `small`（行高 1.65）配合 `fontSize: 11.5`。 |
| A-16 | 源卡 `switchRow`（`declarative_page.dart:2332` 起）结构：38×38 圆角图标座 + 标题（14.5px w600）+ `Wrap` 内联徽标 + 副标题单行省略 + `Switch.adaptive`。徽标用的是 `_V2InlineBadge`（8.5px，圆角 4），不是状态圆点 + 文字；`iconToneField` 会覆盖图标色（matrix 灰、jwglxt 蓝、aexp 绿）。卡 radius 13（基准 15），源卡间距由 root `gap: 10` 控制。 | 基准 `_SourceCard`（`build/v511_sources.dart:580-640`）：圆角 15、statusColor 小圆点 + 状态文字、描述单行省略。 | 若要求圆点可改 `badge`/`icon` 或在宿主 `switchRow` 增加 `badgeDot: true`（通用参数，默认 false 不回归）。 |
| A-17 | 同步进度条与三类错误详情块（failed/offline/needsLogin）已分别接 `progress`（label「同步进度」、trailing「正在同步」固定文案，而非绑 `progress.message`）与 `maxLines: 3` 的错误块。 | 基准 A-17：进度条 + `progress.message`，错误红色最多 **2** 行，「上次成功 ${_ago}」。 | 视图将错误正文 `maxLines` 从 3 改为 2，进度条 trailing 改绑 `{{progressMessage}}`（需快照/flow 输出该字段）；源卡内「上次成功」行由状态 detail 或单独行承载。 |
| A-18 / A-19 | 登录 sheet（`formSheet` 宿主 `_V2FormSheetHost`，`declarative_page.dart:3960` 起）实测：顶圆角 22、拖拽条 36×4、标题「统一身份认证」、副标题 11.5px/1.6（基准 18px 标题，宿主标题样式约 18 需核对）均良好。字段 `maxLength`、`counterText: ''`、前缀图标、`phone` 字距 1.5、`otp` 字距 3、16px 字号均已对齐（`declarative_page.dart:3789-3835`）。 | 基准 A-18/A-19。 | 仅副标题在 360dp 下折成 2 行（`auth-login-sheet.png`），属正常窄屏折行。 |
| A-20 | 登录 sheet 的 actions 在宿主中逐个竖排铺满整宽（`declarative_page.dart:4105` 附近 Column stretch），「获取动态码」实测宽 **316dp**（360dp 屏），且下面紧接整宽「登录」按钮（`auth-login-sheet.png`）。 | 基准「短信动态码」输入框与右侧固定 `116×52` 的「获取动态码」按钮同一行，登录按钮在其下方（`build/v511_sources.dart:890-934`）。 | **宿主通用边界**：要在 views 层改，可尝试 `formSheet` 是否支持字段后缀按钮（当前不支持，见 `declarative_page.dart:3789-3835`）；纯靠现有节点无法把 `formSheet` 自带 actions 塞到输入框右侧。需要在 `formSheet` 协议增加 `fieldAction` / `inlineAction`（字段级动作，宽 116、高 52）或在宿主 actions 支持 `flex`/`width`/`align` 声明。改动会影响所有 `formSheet`，默认行为必须保持不变。 |
| A-23 | `formSheet` 反馈区已核对（`declarative_page.dart:4025-4075`）：成功带 `check_circle_outline_rounded` success 色、错误盒 danger 10% 底 + 26% 边框 + `error_outline_rounded`、支持 `progress` 进度条 + message、页脚原文案。 | 基准 A-23 | 这部分已对齐，缺提交时「登录」按钮内白色 spinner（当前按钮在 `_runningAction` 期间统一禁用，无 spinner 文字切换）。 |
| A-25 / A-26 | 验证码弹窗 `PluginCaptchaDialog` 在**当前工作树**（`lib/ui/widgets/plugin_interaction_dialogs.dart:98-205`）已经具备：`verified_user_outlined` 图标 +「需要验证码」、`challenge.hint`、78px 白底圆角 10 图片盒及「验证码图片获取失败」「图片无法显示」降级文案、字母数字过滤、自动大写、maxLength 8、20px 字距 6 居中、hint「输入图中字符」、回车提交、空白不提交、「取消」「确定」（待确认最后一行按钮文案）。矩阵中关于这两项的部分差距描述（「缺图标与标题」「无输入过滤」等）已过期。 | `build/v511_sources.dart` 与 `lib/ui/widgets/captcha_dialog.dart`（v5.1.1） | 不要重复实现；只需主审计/插件确认同步触发链路是否弹这个弹窗，以及 `barrierDismissible: false` 是否在 `showDialog` 调用处传入。 |

## 5. 延伸子页 `jwPortal`（综合页跳转，非矩阵主行）

- 位置：`0.1.77/views.json:6645` 起，`bottomNav: true`（底栏留白无问题）。
- 页面由 7 个整宽按钮、2 个说明面板、6 个独立 `collection` 顺序堆叠，纵向长度很长且功能混杂（原生查询、PDF 解析结果、必修/限选/其他课程表、教学评价、选课状态放在一页）。这更接近调试工作台，不像面向用户的查询页。
- 服务清单 item `row flex: [2,5]` 左侧放 `badge`（自带 `Align` 居中偏左，不拉伸，但占 2/7 宽度），右侧服务名 `body`（14px）未设 `maxLines`，320dp 下易折行。
- 课程 item（必修/限选/其他）在 `panel tone: surface` 卡片内叠 3 行 `styledText`：`courseName`（subtitle 16px w600，无 maxLines）+ `studyStatus · courseType · credit 学分 · category`（caption）+ `成绩 · 绩点 · 建议`（caption）。第二行拼接字段多，在 320dp / 1.3x 下必折行，建议精简为「课程类型 · 学分」一行并设 `maxLines: 1`，学分信息保留。同时 `tone: surface` 卡与外层页面底色相近，层级弱。
- 教学评价 item 底部 `badge` 是 `Align(centerLeft)` 左对齐胶囊，非「右侧状态」布局，若希望紧凑可放进 `row` 配 `flex: [1, 0]`。

## 6. 宿主通用组件风险边界汇总

以下改动属于宿主通用渲染器，**不要为对齐单一页面直接改默认值**，否则会影响所有声明式插件：

1. `panel tone: card` 浅色填充（`declarative_page.dart:1435-1444`）：现为 `onSurface 8%` 混合灰底，改成 `surfaceContainer` 会影响成绩、学分、考试、设置等所有使用 card 面板的插件。若需浅卡底，应新增 `fillColor`/`tone: 'surfaceContainer'` 显式参数或仅在该页用其他已有 tone。
2. `button.height` 与全局 `minimumSize: Size(0,48)`（`lib/ui/theme.dart:279`）：Material 按钮主题 `minimumSize` 与 `node.height` 共同作用，实测得到 48 而非 44/46；改全局最小高度会影响全 app 按钮。局部高度需包 `SizedBox` 约束。
3. `styledText` 行高（`declarative_page.dart:1535-1545`）：固定映射表（如 `caption`/`label` 为 1.35，`small` 1.65，`tiny` 1.5），没有 `lineHeight` 参数。新增可选 `lineHeight`（默认 null 走原映射）对老插件零影响。
4. `actionRow`（`declarative_page.dart:2237`）：label 恒 14px 无 w600（基准部分入口是 w600）、subtitle 无 `maxLines`（默认 null）、badge 与 label 同行在超长 label 时会争抢宽度。给 `subtitleMaxLines`、label `fontWeight` 做可选参数安全，直接改默认 ellipsis 行为会影响所有列表。
5. `formSheet` 按钮布局（`declarative_page.dart:3960-4150`）：actions 默认竖排整宽，字段默认竖排。加字段内联按钮（A-20 的 116 宽「获取动态码」）建议以可选字段参数扩展，不改现有 actions 默认排布。
6. `listPadding.bottomNav`（`declarative_page.dart:256-259`）：`bottomNav: true` 叠加 `bottomNavPadding(context)`（含胶囊 + 系统 inset + 16，约 110dp 再加 list bottom），`bottomNav: false` 则只留 `listPadding.bottom`。由于 `ExternalPluginPage` 内部路由（`lib/ui/external_plugin_page.dart:390` `_history.add(page)`）不会隐藏 HomePage 的悬浮胶囊底栏，**只要页面在 `ExternalPluginPage` 内运行，底部留白就必须按有胶囊底栏处理**（除非 `ExternalPluginPage` 在子路由隐藏底栏，那需宿主同步改）。

## 7. `.79` 工作树已见修复项（避免重复改）

对照 `.79` 当前工作树 `views.json` 只读核查：

- `hub` 入口访问说明已改为 `panel tone: warning`（H-03 配色方向已改，文案是否恢复基准由实现方决定）。
- `innovationDetail` 已改为 `listPadding.bottomNav: true, bottom: 32`，底栏遮挡问题在 `.79` 已处理（顶部重复 hero 卡仍在）。
- 数据源 A-10「旧系统」分组、A-12「成绩可在成绩页下拉刷新」文案、A-08 右侧计数贴右、A-20 116 宽行内发送按钮，在 `.79` 当前工作树中仍未出现。
- A-25/A-26 验证码弹窗 UI 细节在宿主工作树 `plugin_interaction_dialogs.dart` 已补齐（含 `test/plugin_captcha_dialog_parity_test.dart` 并行测试文件），不要重复改弹窗本身。
