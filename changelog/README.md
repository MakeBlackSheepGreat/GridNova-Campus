# 更新日志

每个版本的说明按版本号倒序排列。文件名是 `RELEASE_NOTES_<tag>.md`，
CI 在打 tag 时按这个名字读取，作为 GitHub Release 的正文。

> v4.0.0 起项目更名为「格新校园」/ GridNova Campus。
> 之前的版本叫「西科小格子」/ SWUST Black，历史说明保持原样。
> v4.22.0 的发布说明文件未纳入本仓库，索引不再保留其失效链接。

| 版本 | 摘要 |
|---|---|
| [v5.2.0-pre.9](RELEASE_NOTES_v5.2.0-pre.9.md) | 测试预发布：修复并接通 Android 16 课程实时活动与原生课程闹钟；上架签名插件 0.1.95（全量按数据项独立写回）；宿主协议升至 1.31.0。 |
| [v5.2.0-pre.8](RELEASE_NOTES_v5.2.0-pre.8.md) | 测试预发布：恢复可选校本兼容插件，找回“成绩/综合”主导航与本地学业分析、学分、成绩考试、校园服务、校历页面。 |
| [v5.2.0-pre.7](RELEASE_NOTES_v5.2.0-pre.7.md) | 测试预发布：数据管理收拢二级页；玻璃/字号迁入主题页；已安装外部插件在设置页动态可见。 |
| [v5.2.0-pre.6](RELEASE_NOTES_v5.2.0-pre.6.md) | 测试预发布：插件商店支持签名 `.gnplugin.zip` 离线导入；同步包含最新校本插件市场索引兼容。 |
| [v5.2.0-pre.5](RELEASE_NOTES_v5.2.0-pre.5.md) | 测试预发布：统一 AI 助手与安全写作环、晨雾玻璃全新主题页与关于二级页、内置浏览器与声明式插件运行链。 |
| [v5.2.0-pre.4](RELEASE_NOTES_v5.2.0-pre.4.md) | 测试预发布：Release 工作流接入 HarmonyOS HAP 自动打包与双平台发布。 |
| [v5.2.0-pre.3](RELEASE_NOTES_v5.2.0-pre.3.md) | 测试预发布：插件管理页第三方置顶并展示子功能；官方插件 0.2.0。 |
| [v5.2.0-pre.2](RELEASE_NOTES_v5.2.0-pre.2.md) | 测试预发布：插件商店只显示 AtomGit 单源；旧双源配置自动收敛。 |
| [v5.2.0-pre.1](RELEASE_NOTES_v5.2.0-pre.1.md) | 测试预发布：默认核心去校本化收尾与发布流水线修复；不进入自动更新通道。 |
| [v5.1.1](RELEASE_NOTES_v5.1.1.md) | 修复 AtomGit 发行版附件大小单位（KB）导致的下载长度校验失败。 |
| [v5.1.0](RELEASE_NOTES_v5.1.0.md) | 新增应用内更新与检查版本：按语言、时区和网络自动选择 AtomGit / GitHub 更新源，Android 支持下载校验后交给系统安装。 |
| [v5.0.3](RELEASE_NOTES_v5.0.3.md) | 修复日程地点显示、教务培养方案 PDF 解析及平台路径问题。 |
| [v5.0.2](RELEASE_NOTES_v5.0.2.md) | 培养方案改为从教务 PDF 获取；支持导出整学期课表图片。 |
| [v5.0.1](RELEASE_NOTES_v5.0.1.md) | 修复同步、提醒、状态恢复和课表交互问题。 |
| [v5.0.0](RELEASE_NOTES_v5.0.0.md) | 大版本更新：课表与学习规划、提醒与日历、加密迁移和分享功能完善。 |
| [v4.27.1](RELEASE_NOTES_v4.27.1.md) | 玻璃弹窗可读性 + 弹窗避开手势条 + SnackBar 避开底栏。 |
| [v4.27.0](RELEASE_NOTES_v4.27.0.md) | 满绩改 5.0；玻璃默认关闭；重做视觉层次。 |
| [v4.26.6](RELEASE_NOTES_v4.26.6.md) | 修主题色卡溢出；走查深色模式。 |
| [v4.26.5](RELEASE_NOTES_v4.26.5.md) | 修小屏 + 大字号下的整体溢出。 |
| [v4.26.4](RELEASE_NOTES_v4.26.4.md) | 修重课格子溢出（群反馈 #16 的真相）。 |
| [v4.26.3](RELEASE_NOTES_v4.26.3.md) | 修大字号下周次条折行；调课记录加来源提示与角标。 |
| [v4.26.2](RELEASE_NOTES_v4.26.2.md) | 修数据丢失：保险库写入非原子 + 备份恢复是死代码。 |
| [v4.26.1](RELEASE_NOTES_v4.26.1.md) | 修两个表单弹窗的键盘错乱。 |
| [v4.26.0](RELEASE_NOTES_v4.26.0.md) | 删过期校历；调课入口移进详情弹窗；修同步冲掉调课。 |
| [v4.25.0](RELEASE_NOTES_v4.25.0.md) | 修实训地点解析（群反馈 #21）；新增调课设置（#22）。 |
| [v4.24.0](RELEASE_NOTES_v4.24.0.md) | 课表日程重叠改上下分栏；修考试页被底栏遮挡（群反馈 #23）。 |
| [v4.23.1](RELEASE_NOTES_v4.23.1.md) | Maven 镜像改优先 + CI 加 Gradle 缓存，修 Android 构建的网络抖动。 |
| [v4.23.0](RELEASE_NOTES_v4.23.0.md) | 提醒补上权限引导（缺权限时当场弹窗）；CI 恢复 push main 自动构建；新增 5 个提醒不变量测试。 |
| [v4.21.0](RELEASE_NOTES_v4.21.0.md) | 找到 CMPA-SLU 真实语料（7820 条手机助手 SLU），混入训练后截止日期句式修好。F1 0.9887 / 11 MB / 2.9 ms。 |
| [v4.19.0](RELEASE_NOTES_v4.19.0.md) | **接入 Needle 2**（仅 Android arm64）：13 MB 内置模型、462 MB 内存、317 t/s decode，是 FunctionGemma 的 3 倍速。 |
| [v4.18.0](RELEASE_NOTES_v4.18.0.md) | **日程有地点了**；课表日程块不再与课程糊在一起、撞课时加粗边框；本地模型可选 FunctionGemma 270M / Qwen2.5 0.5B。 |
| [v4.17.1](RELEASE_NOTES_v4.17.1.md) | 修规则解析四个日期错误：「下周一」算成 12 天后、「今晚九点」算成早上、中文数字不认。命中率 50%→70%，误判 4→0。 |
| [v4.17.0](RELEASE_NOTES_v4.17.0.md) | **本地模型真机跑通**；修掉引擎静默回落、选项点不动、模型认不出钟点三个 bug。 |
| [v4.16.0](RELEASE_NOTES_v4.16.0.md) | 综合页重分三组（学习/特色培养/校园生活），创新班按依托单位分成 14 组。 |
| [v4.15.0](RELEASE_NOTES_v4.15.0.md) | **AI 球会追问了**；安装包 112.7 → 71.9 MB；培养方案页列出全部专业覆盖情况。 |
| [v4.14.0](RELEASE_NOTES_v4.14.0.md) | **学位课标出来了**：下册 OCR-0 重做，58 份方案、244 门学位课。 |
| [v4.13.1](RELEASE_NOTES_v4.13.1.md) | 扫描件改用 Xiaomi-OCR-0 重做，信控五个专业的课程表修正。 |
| [v4.13.0](RELEASE_NOTES_v4.13.0.md) | 内置 42 份官方培养方案，设置里可按学期看课程表。 |
| [v4.12.0](RELEASE_NOTES_v4.12.0.md) | **换签名证书**：仓库不再存放任何 keystore；CI 拦死 unsinged 发版。需卸载重装。 |
| [v4.11.2](RELEASE_NOTES_v4.11.2.md) | 修三页顶部的大空白：顶栏避让被算了两遍。 |
| [v4.11.1](RELEASE_NOTES_v4.11.1.md) | iOS 出 ipa；移除源码里的签名口令明文。 |
| [v4.11.0](RELEASE_NOTES_v4.11.0.md) | CI 测试改五条腿并行：分片单测、Android JVM 单测、记忆回放、运行时。 |
| [v4.10.1](RELEASE_NOTES_v4.10.1.md) | 修玻璃顶栏：黑块、边界线、底边渐变模糊。 |
| [v4.10.0](RELEASE_NOTES_v4.10.0.md) | 日程能力外接给应用外 AI：内置 MCP 服务，五个工具，含空闲时段查询。 |
| [v4.9.0](RELEASE_NOTES_v4.9.0.md) | 接入设备端模型 Qwen2.5 0.5B（llamadart），离线解析中文日程；规则管算术、模型管语义。 |
| [v4.8.1](RELEASE_NOTES_v4.8.1.md) | 课表格子对齐：补全外框、统一线条、去掉重复的宽高估算。 |
| [v4.8.0](RELEASE_NOTES_v4.8.0.md) | 日程补齐四要素：时间、地点、事件、提醒，提醒真会响。 |
| [v4.7.0](RELEASE_NOTES_v4.7.0.md) | 停掉假的「学位」标签；建立各学院培养方案数据管道（索引 + 抓取 + 解析）。 |
| [v4.6.0](RELEASE_NOTES_v4.6.0.md) | 综合页新增校园班车时刻、常用电话（可拨号）、生活服务，全部进 SchoolProfile。 |
| [v4.5.1](RELEASE_NOTES_v4.5.1.md) | 鸣谢加上「玉」，顺手清掉一处删除残留。 |
| [v4.5.0](RELEASE_NOTES_v4.5.0.md) | AI 能拆出地点了：CalendarEvent 新增 location，编辑器加地点框，日历/列表页显示。 |
| [v4.4.0](RELEASE_NOTES_v4.4.0.md) | 删除自动锁定（净损失），备份导出/恢复改走 SAF，之前用户根本拿不到文件。 |
| [v4.3.0](RELEASE_NOTES_v4.3.0.md) | 真机实测提醒链路：新增「发送测试通知」、时间计算抽成可测纯函数、15 个新测试。 |
| [v4.2.1](RELEASE_NOTES_v4.2.1.md) | 动效从交互挪到外观，「交互」页改名手势与触感。 |
| [v4.2.0](RELEASE_NOTES_v4.2.0.md) | 修玻璃质感：预览背景硬边圆糊成一坨、不透明度滑杆整段失效、玻璃错放在交互页、课表区盖住背景光斑。 |
| [v4.1.1](RELEASE_NOTES_v4.1.1.md) | 作息兜底从硬编码 Schedule.swust 改成走学校档案。 |
| [v4.1.0](RELEASE_NOTES_v4.1.0.md) | 修收集表剩下的三条真 Bug：其他学期点「回本周」跳到该学期最后一周、跨带课程格子比同带高 8px、通识选修 5 学分从来没在界面上出现过。 |
| [v4.0.2](RELEASE_NOTES_v4.0.2.md) | v4.0.1 的 Release 产物还叫 xikexiaogezi-v4.0.1-android-arm64-v8a.… |
| [v4.0.1](RELEASE_NOTES_v4.0.1.md) | 包名 cn.swust.black → cn.gridnova.campus。包名是应用在系统里的唯一身份，改了等于换了… |
| [v4.0.0](RELEASE_NOTES_v4.0.0.md) | 包名从 cn.swust.black 改为 cn.gridnova.campus。 |
| [v3.10.2](RELEASE_NOTES_v3.10.2.md) | 修沉浸模式，去掉重复开关。 |
| [v3.10.1](RELEASE_NOTES_v3.10.1.md) | 设置项归位。 |
| [v3.10.0](RELEASE_NOTES_v3.10.0.md) | 玻璃质感重做，参考 [liquid_glass_widgets](https://github.com/David102… |
| [v3.9.1](RELEASE_NOTES_v3.9.1.md) | 配置项归位。 |
| [v3.9.0](RELEASE_NOTES_v3.9.0.md) | 这一版是架构级的整理：把「学校」抽成一层，顺手砍掉两处明显的性能浪费。 |
| [v3.8.1](RELEASE_NOTES_v3.8.1.md) | 修收集表里的三个 Bug。 |
| [v3.8.0](RELEASE_NOTES_v3.8.0.md) | 日程能统一管了，校历合成一处，AI 有了自己的设置页。 |
| [v3.7.0](RELEASE_NOTES_v3.7.0.md) | 这一版重排成绩页和学分页的信息层次。 |
| [v3.6.1](RELEASE_NOTES_v3.6.1.md) | 修 iOS 构建。 |
| [v3.6.0](RELEASE_NOTES_v3.6.0.md) | 这一版把课表顶部压扁一行、加了课表切换下拉，并支持 .ics 导入导出。 |
| [v3.5.0](RELEASE_NOTES_v3.5.0.md) | 这一版做代码审计后的清理：一个真实缺陷、一批静默吞异常、一处重绘开销，外加 16 个边界测试。 |
| [v3.4.1](RELEASE_NOTES_v3.4.1.md) | 这一版给底栏中间那颗球加了长按说话。 |
| [v3.4.0](RELEASE_NOTES_v3.4.0.md) | 这一版支持往课表里直接新建日程。 |
| [v3.3.2](RELEASE_NOTES_v3.3.2.md) | 这一版放大「回到本周」按钮。 |
| [v3.3.1](RELEASE_NOTES_v3.3.1.md) | 这一版把底栏胶囊做成真的能看出来。 |
| [v3.3.0](RELEASE_NOTES_v3.3.0.md) | 这一版把两个功能挪到看得见的地方。 |
| [v3.2.3](RELEASE_NOTES_v3.2.3.md) | 这一版修「关掉液态玻璃后，很多组件看不清边界」。 |
| [v3.2.0](RELEASE_NOTES_v3.2.0.md) | 这一版给 AI 加了语音输入，并修掉课表格子的溢出。 |
| [v3.1.0](RELEASE_NOTES_v3.1.0.md) | 这一版修「85 门课全堆在未安排里」，并加了课表沉浸模式。 |
| [v3.0.0](RELEASE_NOTES_v3.0.0.md) | 这一版做了四件事：考试并入成绩页、底栏加 AI 精灵球、综合页加日历、课表标放假。 |
| [v2.9.0](RELEASE_NOTES_v2.9.0.md) | 这一版把底栏改成真正的悬浮胶囊，并修掉课表底部的大片空白。 |
| [v2.8.2](RELEASE_NOTES_v2.8.2.md) | 这一版修一个影响所有页面的问题：列表最后一项被浮动底栏盖住。 |
| [v2.8.1](RELEASE_NOTES_v2.8.1.md) | 这一版修 v2.8.0 引入的一个回归：课表节次时间整体错位。 |
| [v2.8.0](RELEASE_NOTES_v2.8.0.md) | 这一版做了四项：成绩页排序、回到本周挪位置、成绩页和考试页压空白。 |
| [v2.7.0](RELEASE_NOTES_v2.7.0.md) | 这一版重做学分修读进度：三种分类维度 + 二级筛选，并补上之前漏抓的建议修读学期。 |
| [v2.6.0](RELEASE_NOTES_v2.6.0.md) | 这一版把 14 个交叉培养创新实践班的介绍内置进应用。 |
| [v2.5.0](RELEASE_NOTES_v2.5.0.md) | 这一版把成绩页顶部三块内容合并成一张卡片，省掉约 180px。 |
| [v2.4.3](RELEASE_NOTES_v2.4.3.md) | 这一版去掉各页面重复的同步按钮，同步入口统一到数据源页。 |
| [v2.4.2](RELEASE_NOTES_v2.4.2.md) | 这一版专门压空白，让每屏装下更多信息。 |
| [v2.4.1](RELEASE_NOTES_v2.4.1.md) | 这一版修两个玻璃改造带来的回归问题，并把玻璃铺到整个界面。 |
| [v2.4.0](RELEASE_NOTES_v2.4.0.md) | 这一版处理了需求收集表里 6 项未解决的问题。 |
| [v2.3.0](RELEASE_NOTES_v2.3.0.md) | 这一版重做液态玻璃，按 Material 3 Expressive 规范实现，效果终于看得出来了。 |
| [v2.2.5](RELEASE_NOTES_v2.2.5.md) | 这一版让液态玻璃真正作用到全局界面。 |
| [v2.2.4](RELEASE_NOTES_v2.2.4.md) | 这一版把「玻璃质感」从交互页移到主题页，并按参考实现升级了视觉效果。 |
| [v2.2.3](RELEASE_NOTES_v2.2.3.md) | 这一版修三个「设置不生效」的 bug，并压缩成绩页的空白。 |
| [v2.2.2](RELEASE_NOTES_v2.2.2.md) | 这一版重做了学分统计的排版，并压缩了成绩页的空白。 |
| [v2.2.1](RELEASE_NOTES_v2.2.1.md) | 这一版只修一个问题：软件内出现了两个不同的版本号。 |
| [v2.2.0](RELEASE_NOTES_v2.2.0.md) | 这一版新增学分统计——四年要修多少、已修多少、还差多少，一目了然。 |
| [v2.1.6](RELEASE_NOTES_v2.1.6.md) | 这一版修一个真正的偏心问题——前两版都没修到根上。 |
| [v2.1.5](RELEASE_NOTES_v2.1.5.md) | 这一版修格子内容偏心。 |
| [v2.1.4](RELEASE_NOTES_v2.1.4.md) | 这一版修一个真正的位置 bug：课程格子越过虚线。 |
| [v2.1.3](RELEASE_NOTES_v2.1.3.md) | 这一版继续修课表排版，三个问题。 |
| [v2.1.2](RELEASE_NOTES_v2.1.2.md) | 这一版修课表格子的两个显示问题。 |
| [v2.1.1](RELEASE_NOTES_v2.1.1.md) | 这一版只有一件事：修 bug + 固定签名。 |
| [v2.1.0](RELEASE_NOTES_v2.1.0.md) | 从 v2.0.0 到 v2.1.0 共 30 个提交。下面按主题归类，每条都能对应到具体改动。 |
| [v2.0.0](RELEASE_NOTES_v2.0.0.md) | 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。 |
