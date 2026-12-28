# 模块 H（综合页，36 条）复核证据

- 复核日期：2026-12-29
- 复核对象：`third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/{views.json,flows.json}`（只读）+ 宿主 `lib/plugins/runtime/declarative_page.dart` / `lib/ui/breakpoints.dart` / `lib/ui/widgets/theme_page_kit.dart` / `lib/school/school_profile.dart`
- 重要前提：矩阵原文给出的证据路径 `lib/ui/campus_hub_page.dart`、`lib/school/swust_school.dart`、`lib/data/innovation_classes.dart`、`lib/ui/innovation_classes_page.dart` **在当前代码中已全部不存在**（`Test-Path` 全为 False）。综合页与创新班已迁入 0.1.95 声明式制品，因此下列每条的「证据」都按当前实物重新锚定。
- 统计：**31 upgrade / 3 host-gap / 2 plugin-gap**

---

## H-01 [upgrade]
- 判定：内边距四边与基准同构——左右 `kPagePadding(16)`、上 `SafeArea` 吃掉顶栏+状态栏后再加 8、下 `bottomNavPadding()+8`。
- 证据：`third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.95/views.json:3944-3950`（`listPadding=16/8/16/8, bottomNav:true`）↔ `lib/plugins/runtime/declarative_page.dart:256-272`（`listPadding?.top ?? …` 与 `bottomNavPadding(context)+extraBottom`）↔ `lib/ui/breakpoints.dart:135-139,151-158`；`lib/ui/widgets/theme_page_kit.dart:16`（`kPagePadding=16`）。判定依据：三段取值与基准 `pagePadding / topBarInset+8 / pagePadding / bottomNavPadding` 一一对应。
- 备注：底部比基准多 8dp（制品 `bottom:8` + `bottomNav:true` 叠加），属备份余量而非溢出，未计为缺口。

## H-02 [upgrade]
- 判定：右上管理入口为 `tune_rounded` 图标 + tooltip/文案「管理综合页」。
- 证据：`declarative_page.dart:5119-5143`（`_AppBarManageButton`：`Icons.tune_rounded`，compact 走 IconButton+tooltip、宽屏走 `TextButton.icon`）与 `:308-313`（挂到 AppBar actions）；文案源 `views.json:3186`（`label: 管理综合页`）。判定依据：基准「tune_rounded 图标 + 文案」在元素层面齐备。
- 备注：compact 断点下只出图标、宽屏文案被截成「管理」（`declarative_page.dart:5129-5130`），与基准逐字文案不同；矩阵原文已接受图标形态（设备记录 2026-12-26），故仍判 upgrade。

## H-03 [upgrade]
- 判定：入口访问说明横幅已是 warning 浅橙底 + `wifi_off_rounded` + 基准原文，且 0.1.95 已修掉 0.1.77 的蓝色 hero 卡形态。
- 证据：`views.json:3222-3263`（`panel tone:warning`、`radius:13`、`padding:12/paddingLeft:14`、`wifiOff` 17、标题「入口访问说明」`bannerTitle`+`warning`、正文「校历和校园档案离线可用。教务系统需连接校园网或先登录 aTrust。」`tiny/10.5/muted`）↔ 宿主 warning 底色 `declarative_page.dart:1623-1626`；图标映射 `:5004`；对比物 `plugins-v2/cn.swust.campus-v2/0.1.77/views.json:3590-3625`（旧版为 `tone:hero` 蓝卡 + 更长的旧文案）。判定依据：文案逐字一致、warning 语义色生效、圆角/内边距按宿主归一化为 G20（见文末跨行备注 A）。
- 备注：仓库内 `test/ui_alignment_audit_hub_innovation_test.dart:162-203` 仍把「横幅为 primaryContainer 蓝卡」当期望值断言——那是 0.1.77 的差距快照，见文末跨行备注 C。

## H-04 [upgrade]
- 判定：`hubOrder` 已知项在前+缺失项补后、固定项优先且保持原顺序、`hubHidden` 过滤，三者由同一处代码保证。
- 证据：`declarative_page.dart:5037-5060`（`_v2OrderedIds`/`_v2VisibleSectionOrder`）与 `:3251-3278`（`V2ManagedSectionsSpec` 构建，`:3258-3264` 过滤 hidden）；测试：`test/declarative_manage_test.dart`「v2 managedSections 按顺序、固定优先并隐藏不可见项」、`test/hub_preferences_test.dart`「综合页固定、排序和隐藏偏好在重新打开保险库后保留」、`test/regression_test.dart:262-277`（旧数据补默认项）。判定依据：三条子要求各有对应分支且有测试覆盖。
- 备注：区块集合为 6 个（`views.json:3193-3218` 含产品新增的 `jw`「教务服务」），基准为 5 个；默认顺序见 `flows.json:4802`。

## H-05 [upgrade]
- 判定：基准五区块的标题与图标逐项命中，且图标名映射到的全部是 `*_outlined` 变体。
- 证据：`views.json:3270-3273`（学习/`school`）、`:3509-3512`（特色培养/`autoAwesome`）、`:3534-3537`（校园班车/`directionsBus`）、`:3619-3622`（校园电话/`call`）、`:3693-3696`（校园服务/`locationOn`）↔ 图标表 `declarative_page.dart:4958-4996`（`school→Icons.school_outlined`、`autoAwesome→auto_awesome_outlined`、`directionsBus→directions_bus_outlined`、`call→call_outlined`、`locationOn→location_on_outlined`）。判定依据：标题+图标五对全部一致。
- 备注：第六块 `jw`「教务服务」（`views.json:3295-3298`，图标 `openInNew`）为产品扩展，超出基准区块集；是否算「多出」属产品决定，不影响五区块自身的对齐。

## H-06 [upgrade]
- 判定：页尾说明卡标题、正文、info 图标齐备。
- 证据：`views.json:3905-3933`（`panel tone:surface`、`padding:14`、`info` 图标 16/muted、正文「这里的内容都是公开信息，不需要登录。校历数据内置在应用里，离线也能看。」`small/fontSize:11/muted`）↔ 图标映射 `declarative_page.dart:4977`（`info→Icons.info_outline_rounded`）。判定依据：文案逐字一致。

## H-07 [upgrade]
- 判定：「新教务系统」行标题、副标题、图标、URL、内网徽标齐备。
- 证据：`views.json:3407-3418`（label「新教务系统」/subtitle「正方 jwglxt · 课表 / 成绩 / 考试」/`icon:school`/`badge:需校园网 / aTrust`/`badgeTone:warning`/`trailingIcon:openInNew`/`url:https://jwxt.swust.edu.cn/`）；渲染 `declarative_page.dart:2346-2439`。判定依据：四字段+徽标与基准逐字一致。
- 备注：`target:builtIn` 使外链走内置浏览器，基准为 `externalApplication`（见 H-11 备注）。

## H-08 [upgrade]
- 判定：「老教务系统」行字段与矩阵一致（含 matrix 域名）。
- 证据：`views.json:3425-3436`（subtitle「矩阵教务 · 成绩与学籍」/`icon:historyEdu`/`url:https://matrix.dean.swust.edu.cn/acadmicManager/`/徽标 warning）；`:4976`（`historyEdu→history_edu_outlined`）。

## H-09 [upgrade]
- 判定：「实验教务系统」行字段与矩阵一致。
- 证据：`views.json:3443-3454`（subtitle「正方 AEXP · 实验课表」/`icon:science`/`url:https://sjjx.dean.swust.edu.cn/aexp/`/徽标）；`:4996`（`science→science_outlined`）。

## H-10 [upgrade]
- 判定：「一站式服务大厅」行字段与矩阵一致。
- 证据：`views.json:3461-3472`（subtitle「各类校内办事入口」/`icon:apps`/`url:https://soa.swust.edu.cn/`/徽标）；`:4958`（`apps→apps_outlined`）。

## H-11 [upgrade]
- 判定：整行可点、失败两条 SnackBar 文案与基准逐字一致、右侧 `open_in_new_rounded` 齐备。
- 证据：`declarative_page.dart:2370-2371`（`InkWell(onTap: onTap)` 包整行）与 `:2361-2368`（有 url 走 `_openActionRowUrl`）；文案 `:1448-1456`（`打不开浏览器，链接：$url` / `链接：$url`）；右侧图标 `:2426-2435`（`openInNew` 尺寸 15、alpha 0.6）与 `:4985`。判定依据：基准的三个可观测点（整行点击、两条失败文案、open_in_new）全部在代码里逐字命中。
- 备注：基准写 `launchUrl(externalApplication)`，当前非 builtIn 行仍走外部浏览器（`BrowserLinkLauncher.open(..., LinkOpenTarget.external)`，`:1445`），仅教务类行被制品显式改为 `target:builtIn`（`views.json:3322` 等），属产品决定。

## H-12 [host-gap]
- 判定：徽标文案 8.5px 加粗、12% 透明底、warning 语义色都对了，但圆角取 `kCardRadius(20)` 被压成胶囊，基准是圆角 4；且与宿主自己「装饰性小件走 `kDecorRadius(10)`」的规则冲突。
- 证据：`declarative_page.dart:5099-5115`（`_V2InlineBadge`：`color.withValues(alpha:0.12)` ✓、`borderRadius: BorderRadius.circular(kCardRadius)` ✗、`fontSize:8.5, w600` ✓）；`lib/ui/theme.dart:23`（`kRadius=20`）、`:29`（`kSmallRadius=10`）；规则出处 `lib/ui/widgets/theme_page_kit.dart:38-43`（小件单独一档 10）。判定依据：8.5px 文字 + 垂直 padding 1 → 高度约 13dp，半径 20 必然成胶囊，与基准「圆角 4」相反。
- 修复点（仅 gap）：`lib/plugins/runtime/declarative_page.dart` → `_V2InlineBadge.build`（5099-5115）把 `kCardRadius` 换成 `kDecorRadius`（或在 `theme.dart` 增 `kMicroRadius=4` 的第四档并引用）；期望行为：内网徽标为小圆角矩形而非胶囊，仍保留 12% 底、8.5px w600。建议断言：pump 一个带 `badge/badgeTone` 的 `actionRow`，取徽标 `Container.decoration.borderRadius == BorderRadius.circular(kDecorRadius)` 且 `!= BorderRadius.circular(kCardRadius)`。

## H-13 [upgrade]
- 判定：校历入口卡图标、标题、副标题、右箭头、路由全部对齐。
- 证据：`views.json:3276-3292`（`panel` 包 `actionRow`：`eventNote`/「查看完整校历」/「月历 · 放假安排 · 我的日程」/`chevronRight`/`action:openCalendar`）；路由 `:3938`；图标 `declarative_page.dart:4973`（`eventNote→event_note_outlined`）。

## H-14 [upgrade]
- 判定：创新班入口卡图标、标题、副标题、右箭头、路由全部对齐（副标题班级数与制品数据一致）。
- 证据：`views.json:3521-3529`（`groups`/「2026 年创新实践班」/「25 个班 · 负责人、师资、培养模式」/`chevronRight`/`action:openInnovation`）；路由 `:3939`；图标 `declarative_page.dart:4975`（`groups→groups_2_outlined`）；`flows.json` 实测 25 个 `inn\.d+` 班对象。判定依据：副标题数字 25 与制品实有 25 班吻合。
- 备注：该数字是写死文案，不随班级数据联动（基准为 `${kInnovationClasses.length}`），数据变更时需同步改制品。

## H-15 [upgrade]
- 判定：班车卡片容器存在，两线路之间是基准规格的分割线（indent/endIndent 16、粗细 0.5）。
- 证据：`views.json:3539-3616`（单个 `panel tone:surface` 内两条 `sheet variant:row` + `:3577-3582` 分割线 `indent:16/endIndent:16/thickness:0.5`）；分割线渲染 `declarative_page.dart:3002-3007`（`indent/endIndent/thickness` 全量透传）。
- 备注：「无数据不渲染」在静态制品下没有对应分支（线路写在 `views.json` 里恒存在），该子要求在现行架构下不可测、也不再可达；若未来班车改为动态数据源，需另行加空态守卫。

## H-16 [upgrade]
- 判定：班车行摘要图标、两行省略、副行「首班 X · 末班 Y · 共 N 班」、右箭头、点击展开 sheet 全部具备。
- 证据：`views.json:3546-3576`（`directionsBus`、「首班 7:20 · 末班 16:00 · 共 7 班」、`maxLines:2`、`expandMore`）与 `:3583-3614`（第二线路「首班 7:20 · 末班 20:30 · 共 8 班」）；渲染 `declarative_page.dart:2293-2337`（`:2316-2321` `maxLines`+ellipsis、`:2332` 尾部图标、`:2300-2301` 点击开 sheet）。判定依据：摘要四项与基准逐字一致。
- 备注：首班/末班/共 N 班是制品静态文案（基准由数据计算），时刻表变更时需同步手改。

## H-17 [upgrade]
- 判定：全部时刻 sheet 的透明背景、拖拽条 36×4、标题 `${from} → ${to}`、accent 时刻 chip（10% 底 / 28% 边框 / 13px w600）齐备。
- 证据：`declarative_page.dart:969-1028`（`:973` `backgroundColor: Colors.transparent`、`:997-1003` 36×4 拖拽条、`:1006-1014` 标题）与 `:2551-2578`（chips：`alpha:0.10` 底、`alpha:0.28` 边框、`fontSize:13/w600`）；数据 `views.json:3555-3574`（7 个时刻 + 备注）与 `:3592-3612`（8 个时刻 + 备注）。
- 备注：容器顶圆角 `kCardRadius(20)`（基准 22）、chip 圆角 `kDecorRadius(10)`（基准 9）为宿主半径档归一化，见文末跨行备注 A。

## H-18 [upgrade]
- 判定：电话卡四条号码/备注/图标色与拨号分支、两条失败文案全部对齐。
- 证据：`views.json:3631-3688`（急诊 0816-2419120 `localHospital`+`danger`、西山医务室 0816-6332173、校园卡 0816-6089286 + 备注「运维 6089289」、网络与信息化处 0816-6089289）；宿主 `declarative_page.dart:1432-1437`（`tel:` 走 `launchUrl`）、`:1451-1453`（「拨号失败，号码：$value」/「号码：$value」）、`:4993`（`localHospital→local_hospital_outlined`）。

## H-19 [upgrade]
- 判定：校园服务卡四行的名称 14px、detail accent 两行、note 10.5px、行间分割线齐备。
- 证据：`views.json:3705-3898`（四项：图书馆/学生食堂/游泳池/师生综合服务大厅；每项 `padding 16/12` + `row flex:[0,1]`（`:3719-3722`）+ 名称 `style:body` + detail `style:small/color:accent/maxLines:2` + note `style:tiny`）；字号映射 `declarative_page.dart:1698-1703`（`tiny=10.5`、默认 `body=14`）。
- 备注：同 H-15，「无数据不渲染」在静态制品下不可达；`.79` 设备记录的自然宽 flex 已固化在制品 `flex:[0,1]`。

## H-20 [host-gap]
- 判定：分割线规格与 outline 边框具备，但宿主 `tone:surface` 的卡片底色落到 `surfaceContainerLowest`（另叠加 0.92 透明度），基准要求 `surfaceContainer`。
- 证据：`declarative_page.dart:1635-1638`（默认分支 `scheme.surfaceContainerLowest.withValues(alpha: dark ? 0.82 : 0.92)` + `outline.withValues(alpha:0.22)` 边框）；分割线 `:3002-3007` 与 `views.json:3577-3582`（`indent/endIndent 16`、`thickness 0.5`）✓；综合页普通卡均声明 `tone:surface`（`views.json:3276-3280`、`:3540-3545`、`3698-3703` 等）。判定依据：底色 token 与基准不同，且在雾蓝主题下呈现为更浅的一档，与同页 hero/warning 卡的层次差被放大。
- 修复点（仅 gap）：`declarative_page.dart` → `_build` 的 `V2PanelSpec` tone 分支（1635-1638）把默认（`surface`）底色改为 `scheme.surfaceContainer`（保持 `outline` 边框与 G20 圆角）；期望行为：综合页普通卡底色等于主题 `surfaceContainer`，与基准一致。建议断言：pump hub 页，取含「教学管理信息服务平台」的 `Container.decoration.color == scheme.surfaceContainer` 且 `!= scheme.surfaceContainerLowest`（现有 `test/ui_alignment_audit_hub_innovation_test.dart:188-202` 断言的是旧期望值，需随改动翻转）。

## H-21 [upgrade]
- 判定：管理对话框标题、420×310 可重排列表、标题内边距、操作区内边距都与基准一致。
- 证据：`declarative_page.dart:5203-5212`（`AlertDialog`、`titlePadding: (20,18,20,8)`、`contentPadding: (14,0)`、`actionsPadding: (10,6,10,10)`、`SizedBox(width:420,height:310)`）；标题/hint 取制品 `views.json:3185-3188`（「管理综合页入口」/「拖动左侧手柄排序，点图钉固定入口，点眼睛切换显示。」）。判定依据：420/310 与两处 padding 逐值命中。

## H-22 [upgrade]
- 判定：拖动排序手柄、`ReorderableDragStartListener`、语义标签「拖动排序 ${label}」、标题可换行四要素齐备。
- 证据：`declarative_page.dart:5241-5258`（`Semantics(button:true,label:'拖动排序 $label')` + `ReorderableDragStartListener` + `Icons.drag_handle_rounded` 20）与 `:5260-5263`（`Text(label, softWrap:true, fontSize:14, height:1.35)`）与 `:5221`（`buildDefaultDragHandles:false`）。测试：`test/declarative_manage_test.dart`「v2 manage 对话框支持排序、固定、显隐并保存种子」。

## H-23 [upgrade]
- 判定：固定开关的 `push_pin`/`push_pin_outlined`、tooltip「取消固定」/「固定」、固定态 accent 色齐备。
- 证据：`declarative_page.dart:5266-5276`（`tooltip: isPinned ? '取消固定' : '固定'`，图标 `push_pin`/`push_pin_outlined`，颜色 `scheme.primary`/`muted`）。

## H-24 [upgrade]
- 判定：显隐开关的 `visibility_off_outlined`/`visibility_outlined`、tooltip「显示入口」/「隐藏入口」齐备。
- 证据：`declarative_page.dart:5277-5289`。

## H-25 [upgrade]
- 判定：「恢复默认」清空隐藏/固定并回到声明顺序、「取消」不保存、「保存」回传新设置，三按钮齐备。
- 证据：`declarative_page.dart:5299-5306`（`恢复默认`→`_reset`、`取消`→`pop()`、`保存`→`_save`）与 `:5177-5183`（`_reset` 重置 order/pinned/hidden）与 `:5185-5197`（`_save` 回传三字段）；测试：`test/declarative_manage_test.dart`「v2 manage 恢复默认清空固定与隐藏并恢复声明顺序」。
- 备注：恢复默认回到制品声明顺序，即 6 项（含 `jw`），基准为 5 区块。

## H-26 [host-gap]
- 判定：保存链路已从「写设置」改为插件 `storage_write`，失败提示走宿主通用错误文案，基准的逐字提示「综合页设置保存失败，请重试」在代码中不存在。
- 证据：`views.json:3169-3171`（`saveHub`）→ `flows.json:4838-4860`（三次 `storage_write`：`hub_order`/`hub_pinned`/`hub_hidden`）；宿主失败面 `lib/ui/external_plugin_page.dart:731`、`:758`（`_showMessage(_friendly(error))`）与 `:1592-1596`（通用 SnackBar）；全仓 grep `综合页设置保存失败` 命中最 0 条。持久化本身有测试：`test/declarative_manage_test.dart`「ExternalPluginPage 综合页管理保存后跨页面实例保留」。判定依据：功能等价、提示文案不对齐。
- 修复点（仅 gap）：需先核对是否要求逐字文案。若要求，最小改动是给制品声明失败文案、宿主通用渲染：`lib/plugins/runtime/declarative_views_v2.dart` 的 `V2ManageSpec`（457-477）增 `failureText` 字段并在 `declarative_page.dart:961-966`（`_openManage` 的 `onSeededAction` 调用处）捕获失败后展示该文案；期望行为：`saveHub` 抛错时提示「综合页设置保存失败，请重试」。建议断言：注入一个必然失败的 storage 动作，断言 `find.text('综合页设置保存失败，请重试')` 命中一次。需核对：也可由产品确认沿用通用文案，此时该行按「已具备（机制变更）」结案。

## H-27 [plugin-gap]
- 判定：五项名称中四项与基准一致，`calendar` 写成「学习」而非基准「学习与教务入口」，另多出第 6 项「教务服务」。
- 证据：`views.json:3193-3218`（`calendar:学习`、`jw:教务服务`、`innovation:特色培养`✓、`shuttle:校园班车`✓、`contacts:校园电话`✓、`facilities:校园服务`✓）。判定依据：逐项比对，仅 calendar 文案与「多一项」不符。
- 修复点（仅 gap）：`views.json` 的 `hub.root.children[0].children[0].items`（3193-3218）把 `{"id":"calendar","label":"学习"}` 改为 `{"id":"calendar","label":"学习与教务入口"}`；期望值与基准 H-27 同字。是否保留 `jw` 项由产品决定（保留即为有意超集）。因本仓库按版本冻结，改动需发 `.96` 新版本并在 `manifest.json` 提升版本号。

## H-28 [plugin-gap]
- 判定：新教务/老教务（matrix）/实验教务/一站式都带副标题与内网徽标，但基准要求的「校历（官网校历页）」与「图书馆」两条入口链接在制品里完全不存在。
- 证据：已有入口 `views.json:3407-3418`、`:3425-3436`、`:3443-3454`、`:3461-3472`（均含 `subtitle` + `badge:需校园网 / aTrust`）；制品全量 URL 仅 10 条（jwxt ×5、matrix、sjjx、soa、cas、jwc），无校历/图书馆域名；「图书馆」仅作为设施文案出现 `views.json:3726`，无 `url`。判定依据：基准要求的两个入口缺少 `actionRow` 载体。
- 修复点（仅 gap）：在 `views.json` 的 `jw` 分组「常用教务与校园系统」面板（3400-3474）末尾追加两行：`{"type":"actionRow","label":"校历","subtitle":"[CALENDAR_SUBTITLE]","icon":"eventNote","iconTone":"neutral","badge":"需校园网 / aTrust","badgeTone":"warning","trailingIcon":"openInNew","url":"[CALENDAR_URL]","target":"builtIn"}` 与 `{"type":"actionRow","label":"图书馆","subtitle":"[LIBRARY_SUBTITLE]","icon":"menuBook","iconTone":"neutral","badge":"需校园网 / aTrust","badgeTone":"warning","trailingIcon":"openInNew","url":"[LIBRARY_URL]","target":"builtIn"}`；期望值：两条入口与基准同副标题、同徽标。`[CALENDAR_URL]`/`[LIBRARY_URL]` 取 5.1.1 基准值（学校域名放在第三方制品里符合 `AGENTS.md` 的边界要求，不得落到 `lib/`）。需 `.96` 版本。

## H-29 [upgrade]
- 判定：四条常用电话的名称、号码、备注、急诊标记与基准逐字一致。
- 证据：`views.json:3631-3688`（0816-2419120「校本部 24 小时」`danger`、0816-6332173「24 小时应诊」`danger`、0816-6089286「运维 6089289」、0816-6089289「校园网 / 一卡通系统故障」）。

## H-30 [upgrade]
- 判定：两条线路的 7 班 / 8 班时刻与两条备注与基准一致。
- 证据：`views.json:3546-3576`（7:20/8:00/9:20/10:00/12:00/13:20/16:00 + 「法定节假日停运；如遇校内交通管制按保卫处路线运行」）与 `:3583-3614`（…17:50/20:30 + 「7:20 / 8:00 / 13:20 三班从西山校区西门始发」）。

## H-31 [upgrade]
- 判定：图书馆、食堂、游泳池、师生综合服务大厅四项的名称/detail/note 与基准一致。
- 证据：`views.json:3705-3748`（7:30 – 22:00、「每周五 17:30 关闭书库整理；本科生可借 5 册，借期 90 天」）、`:3755-3798`（「7 个」+ 七苑分布）、`:3805-3848`（分季节时段 + 购票说明）、`:3855-3898`（师生综合服务大厅 + 「一窗受理 · 集成服务」）。

## H-32 [upgrade]
- 判定：`SchoolCampusLink` 四字段与基准一致，另有 HTTP(S) 与凭据校验。
- 证据：`lib/school/school_profile.dart:310-357`（`title`/`subtitle`/`url`/`needsCampusNetwork`；`:331-341` 校验 scheme 必须 http(s)、host 非空、`userInfo` 必须为空）。
- 备注：综合页 UI 由制品静态内容承载，未消费 profile 注册表——这是架构差异，不在本行（模型）范围内；若要把「汇总页读注册表」立项，属另一条更大改动。

## H-33 [upgrade]
- 判定：`SchoolContact` 四字段与基准一致，`phone` 按原始字符串保存（不格式化）。
- 证据：`lib/school/school_profile.dart:359-389`（`name`/`phone`(String, maxLength 40)/`note`/`emergency`）。

## H-34 [upgrade]
- 判定：`SchoolShuttleLine` 四字段一致，`times` 保持输入顺序不排序。
- 证据：`lib/school/school_profile.dart:391-431`（`:407-422` 逐项 `_textValue` 后 `List.unmodifiable`，无排序；`:408-413` 空列表直接拒绝）。

## H-35 [upgrade]
- 判定：`SchoolFacility` 三字段与基准一致。
- 证据：`lib/school/school_profile.dart:433-459`（`name`/`detail`/`note`）。

## H-36 [upgrade]
- 判定：综合页 `onLoad` 只读本地插件存储，不触网、不依赖登录。
- 证据：`views.json:3942`（`onLoad: refreshHub`）→ `flows.json:4794-4837`（三步 `storage_read` + 三步 `emit`，无 http 步骤）；页面无鉴权节点。判定依据：整条流程不含任何网络动作，离线即可渲染。

---

## 跨行备注（不计入三选一，按影响面单列）

A. **制品里的圆角声明全部失效**：`V2PanelSpec.radius`（`declarative_views_v2.dart:41`，默认 20）与 `V2CollectionSpec.searchRadius`（`:3278`，默认 10）都被解析，但渲染处硬编码 `kCardRadius`（`declarative_page.dart:1669`、`:1952/1956/1960`）。因此 0.1.95 制品声明的 `radius:13/14`（综合页面板、创新班卡片）、`radius` 22（sheet）、9（chip）、4（徽标）全部不生效，统一被宿主渲染成 G20/10。宿主的设计意图见 `theme_page_kit.dart:21-25`（全站唯一圆角 G20）与 `:38-43`（装饰件 10）。建议二选一：要么在各渲染点改用 `node.radius`/`node.searchRadius`，要么删除这两个已死的声明字段，避免制品作者误以为可调。
B. **H-26 的「保存」语义已变更**：基准 `updateSettings(result)` 写入应用设置；现为插件 `storage_write`（`flows.json:4843-4858`）。持久化等价（有测试），但失败文案不再可定制。

## 本轮实跑的测试（真实输出尾部）

```
cd 'C:\Users\876762330\Desktop\projects\gridnova-campus'
flutter test --no-pub test/declarative_manage_test.dart test/hub_preferences_test.dart \
  test/declarative_group_article_test.dart test/ui_alignment_audit_hub_innovation_test.dart

00:02 +16: C:/Users/876762330/Desktop/projects/gridnova-campus/test/ui_alignment_audit_hub_innovation_test.dart: (tearDownAll)
00:02 +16: All tests passed!

exit code: 0
```

```
flutter test --no-pub test/regression_test.dart test/plugin_system_back_test.dart
00:01 +36: .../test/plugin_system_back_test.dart: 弹窗打开时系统返回优先关闭弹窗，隐藏 TickerMode 不拦截
00:01 +37: All tests passed!

exit code: 0
```

```
flutter analyze --no-pub lib test
Analyzing 2 items...
No issues found! (ran in 3.4s)

exit code: 0
```
