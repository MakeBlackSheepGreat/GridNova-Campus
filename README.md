<div align="center">

# 格新校园 · GridNova Campus

**万物皆插件的新一代大学生课表与校园日程应用**

原生课表 · 内置 AI Agent · 声明式插件市场 · 本地加密优先 · 多平台

[![Release](https://img.shields.io/github/v/release/MakeBlackSheepGreat/GridNova-Campus?style=flat-square&color=4C8DFF)](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.44.9-02569B?style=flat-square&logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-3FCF8E?style=flat-square)](LICENSE)
[![Release Actions](https://github.com/MakeBlackSheepGreat/GridNova-Campus/actions/workflows/release.yml/badge.svg?branch=main)](https://github.com/MakeBlackSheepGreat/GridNova-Campus/actions/workflows/release.yml)

[下载最新版本](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/latest) · [查看更新日志](changelog/README.md) · [报告问题](https://github.com/MakeBlackSheepGreat/GridNova-Campus/issues)

</div>

---

## 我们想做什么

传统校园 App 把所有学校、所有功能都写进一个越来越臃肿的客户端。格新校园选择另一条路：

> **课表是原生核心，其余能力尽可能成为插件。**

基础应用只维护稳定、通用的课表引擎、本地数据、AI Agent 与插件运行时。学校适配、教务同步、校历规则、校园服务、数据源、AI 工具以及更多个性化能力，都可以由官方或社区以插件形式创造、发布、安装和停用。

你可以只为自己的学校写一个插件，也可以把它发布给其他人；可以扩展课表外观，也可以为 AI Agent 增加新的受控能力。插件让应用持续生长，而不必让核心无限膨胀。

## 当前已实现

| 模块 | 能力 |
| --- | --- |
| **原生课表** | 周视图、学期与周次切换、自定义课程、个人调课、冲突角标、课程详情、空闲时间查询、ICS 导入导出、课表图片导出、提醒与桌面组件快照 |
| **内置浏览器** | 核心原生插件；仓库、反馈、发行版、开源许可链接默认应用内打开；右上角一键切换外部浏览器；设置可改为默认外部 |
| **内置 AI Agent（实验）** | DeepSeek 官方对话页（SSE、深度思考、会话历史、官方联网搜索、校园工具开关、Flash 图片理解）、格子 AI 联网的 OpenAI 兼容 / Anthropic 工作台、动态表单、验证码图片挑战、受控工具调用、插件提案创作与宿主签名安装、写回预览与确认 |
| **插件系统** | 内置插件树、默认不预置发现源（可在商店粘贴 GitHub/AtomGit 仓库链接自动定位 `catalog.json`，兼容 raw 清单地址或离线导入签名包）、第三方插件发现、SHA-256 与 Ed25519 验签、首次信任发布者、安装/更新/回滚/停用/卸载、子功能声明、插件管理与运行页面 |
| **声明式认证抓取运行时（进行中）** | flow v2：宿主 Cookie 会话、通用 HTTP 表单/JSON/请求头/重定向、验证码回调、RSA/AES 密码预处理、HTML/JSON/正则提取、断言、`map_records`、中性数据映射与事务写回 |
| **本地优先** | AES-256-GCM 加密保险库、系统密钥库、明文/加密备份与迁移、旧保险库字段兼容 |
| **日程与规划** | 本地日程、考试/课程提醒、系统日历导入导出、成绩/绩点/学分等通用统计能力 |
| **外观与平台** | 主题、配色、字号、动效、玻璃效果、手势；Android、iOS、Windows、macOS、Linux、HarmonyOS |

> AI Agent、声明式认证抓取与部分平台能力仍处于实验或持续完善阶段；界面与文档会明确区分“已可用”和“实验/待接入”。

## AI 时代的大学生课表

### 1. 内置 AI Agent，而不是外挂聊天框

应用内置原生 Agent 工作台（底部主导航 → AI），旧的 AI 悬浮球已退役，支持：

- **DeepSeek 对话页**：OpenAI 兼容 `api.deepseek.com`、SSE 流式输出/停止、`reasoning_content` 深度思考、本地会话历史与重命名/删除、`deepseek_web_search` / `deepseek_read_url` 官方服务端联网、校园工具开关与来源引用；支持 API Key 或 DeepSeek 官方账号授权登录，凭据只保存在本机安全存储。
- **图片理解**：`deepseek-flash` 支持从相册选择单张 JPEG/PNG/GIF/WebP 图片（应用限制 8 MiB）、预览、私有目录保存与历史缩略图恢复。
- **格子 AI 联网工作台**：OpenAI Chat / Anthropic Messages 协议，支持 OpenAI、Anthropic、DeepSeek 与 DeepSeek Anthropic 兼容端点；每个提供商可覆盖模型名、完整 HTTPS 端点和 DeepSeek 深度思考并本地保存；DeepSeek 支持与 DeepSeek Harness 相同的官方账号登录流程；密钥不进入日志、插件包或会话轨迹。
- **内置 skills 与 JSON 结构化文件**：`plugin_author`、`plugin_install`、`campus_actions`，指导 Agent 生成符合标准的声明式插件。
- **插件自主安装闭环**：Agent 输出 `{manifest, flows, views}` 提案 → 宿主校验 → 本地发布者密钥签名 → 安装并启用 → 调用插件声明动作。
- **受控校园动作**：查询课表、单次/持续调课、修改课程时间、查询/添加本地日程。只有当前启用插件声明的动作才会暴露给 Agent。
- **安全边界**：Agent 没有任意文件、Shell、进程或系统命令能力；网页、插件返回值和工具输出全部视为不可信数据；带权限插件默认需要宿主用户确认。

### 2. 数据写回先预览、再确认

声明式插件运行或 Agent 写操作先生成可核对的结果：

1. 用户确认权限范围与精确 HTTPS origins；
2. 动态表单收集插件所需信息，验证码以图片挑战交给宿主；
3. 运行后先生成课程/时段/成绩/考试的新增与更新预览；
4. 用户显式确认后才事务式写入本地保险库；保存失败自动回滚；
5. 过期预览、未确认提交、未知参数和越权请求会被宿主拒绝。

### 3. 社区可以持续为课表增加能力

未来你可以通过插件为格新校园增加：更多学校的教务适配、校历与节假日、考试/成绩视图、空闲时间规划、AI 工具、主题与组件等。基础软件保持学校无关，校本知识留在独立插件仓库中。

## 万物皆插件：架构

```text
┌────────────────────────────────────────────────────────────┐
│ 1. UI 层                                                    │
│   主壳 · 课表 · 设置 · AI 对话/工作台 · 插件商店/管理 · 外部页  │
├────────────────────────────────────────────────────────────┤
│ 2. 通用核心层                                                │
│   加密保险库 · 通用数据模型/仓储 · 提醒与同步 · 平台桥 · 更新    │
│   编译期插件内核 · 槽位 · 生命周期 · 权限/开关                 │
├────────────────────────────────────────────────────────────┤
│ 3. 通用插件能力层                                            │
│   声明式运行时 v2 · HostBroker · 授权/会话/存储/写回事务        │
│   插件 SDK · 市场验签安装/回滚 · 格子 AI Agent · 内置浏览器     │
│   通用内置模块（课表、AI、浏览器、学习组织、外观、更新、调试）     │
├────────────────────────────────────────────────────────────┤
│ 4. 独立第三方插件层                                          │
│   独立仓库签名 .gnplugin：manifest + flows + views JSON       │
│   校本/社区能力，通过宿主市场授权、运行、停用、更新与回滚         │
└────────────────────────────────────────────────────────────┘
```

- **四层边界**：现行入口见[架构总览](docs/ARCHITECTURE.md)：UI 层（`lib/ui/`）、通用核心层（数据/保险库/同步/平台/编译期内核）、通用插件能力层（声明式运行时、SDK、市场、Agent、浏览器与通用内置模块）、独立第三方插件层（独立仓库签名 `.gnplugin`）。
- **薄主干**：只保留通用数据模型、保险库、课表/日程、插件生命周期、AI 安全边界与声明式运行时；通用内置模块（课表、AI 助手、内置浏览器、学习组织/提醒、外观与更新等）由编译期插件树装配，原生课表始终可用，不依赖网络或账号。
- **外部声明式插件**：`.gnplugin` 只包含清单、流程和视图 JSON，不含任意原生代码；支持 Ed25519 签名、摘要校验、权限声明、依赖检查、更新与回滚。插件商店默认不预置任何发现源：在插件商店「插件发现与自动检查」点「添加发现仓库」填写 GitHub raw / AtomGit raw 的 `catalog.json` HTTPS 地址后即可浏览安装，也支持「导入压缩包」离线导入带签名的 `.gnplugin.zip`，仍会校验摘要、发布者指纹与签名。
- **学校无关与当前状态**：产品边界要求学校名称、域名、认证规则和教务抓取只放在独立插件仓库；本批已移除默认包中的临时校本兼容内置模块、首页/设置旧过渡特判与预置校本发现源，默认插件商店无预置发现源，添加方式见[插件市场](docs/PLUGIN_MARKETPLACE.md)，边界见[产品与插件边界](docs/PRODUCT_EDITION.md)。
- **当前状态与边界**：默认包与发现源清理、授权生命周期收敛与来源数据隔离已在本批落地；v5.1.1 对齐矩阵为后续推进项，当前不将校本插件成绩、考试、学分、校历等能力表述为已对齐，详见[总计划](docs/plans/README.md)与[架构评审](docs/plans/ARCHITECTURE_REVIEW.md)。

## 插件市场与仓库标准

插件仓库采用 `gridnova-plugin-catalog@2` 标准，防止不同作者各自发明不兼容字段：

### 每个插件条目的标准元数据

| 字段 | 说明 |
| --- | --- |
| `id` | 稳定反向域名标识，至少三段小写，例如 `org.example.timetable` |
| `name` / `summary` / `description` | 面向用户的中文名称、短摘要与详细说明 |
| `version` | **当前插件版本**，SemVer；必须与 manifest 及签名制品一致 |
| `channel` | 发布渠道：`stable` / `beta` / `experimental` |
| `hostRange` | 支持的**插件协议/宿主契约版本范围**，必须与 manifest 一致 |
| `supportedAppVersions` | 支持的**格新校园基础软件版本范围**，例如 `>=5.2.0-pre.1 <6.0.0` |
| `tags` | 1..12 个标准化小写标签；用于检索、归属和分类 |
| `functionType` / `category` | 功能类型与所属分类 |
| `features` | 面向用户的子功能列表；未接入能力必须标注“待接入” |
| `permissions` / `privacy` | 最小权限、精确 HTTPS origins 与隐私声明 |
| `paths` / `sizeBytes` / `sha256` / `publisherKeyId` | 制品、签名、发布者与完整性校验信息 |

### 标签约定

- 标签格式：小写字母/数字开头，可含 `. _ -`，最多 32 字符；同一插件不重复，最多 12 个。
- **`gridnova.campus.plugin` 是强制归属标签**：所有面向本课表应用的插件必须携带，应用与校验脚本据此识别插件归属。
- `gridnova.official` 仅用于官方自维护插件；`gridnova.*` 命名空间保留给应用规范。
- 主题标签示例：`schedule`、`calendar`、`campus`、`academics`、`sync`、`ai`、`appearance`、`tools`。

### 版本与仓库规则

- catalog 中同一插件 id 只登记**一个当前有效版本**；历史版本目录保持不可变用于回滚。
- 发布新版本：新增 `plugins/<id>/<version>/`，重新计算 `sizeBytes` 与 `sha256`，更新当前 catalog 条目与 README。
- 插件清单与流程只允许宿主白名单操作码；禁止提交私钥、任意脚本、原生动态库与越权文件访问。
- 官方插件仓库提供 JSON Schema、插件模板、`SPEC.md` 与 `tools/validate_repo.py`；提交前必须通过校验。
- 主应用兼容旧目录缺省字段，但官方仓库校验会拒绝未达标的 tags、版本范围、渠道或归属标签。

## 隐私与安全

- 本地保险库使用 AES-256-GCM 加密，解密密钥由设备密钥库托管；项目不提供云账户或遥测服务器。
- 模型 API Key 与 DeepSeek 账号登录 token 只保存在本机安全存储；模型请求只在用户主动使用 Agent 时发送到用户选择的提供商，DeepSeek 账号 token 只发送到 `api.deepseek.com`。
- 插件必须通过摘要、签名、发布者信任、宿主兼容与权限确认；未知权限、畸形流程和未声明操作码会被拒绝。
- 声明式认证流程的 Cookie 由宿主按插件隔离保管，持久会话仅保存服务端明确设置 `Expires`/`Max-Age` 的 Cookie 并以设备绑定加密文件进入待验证态；不进入插件变量、trace 或日志，纯会话 Cookie 重启后需重新验证；验证码、密码等敏感字段默认不输出。
- Agent 无任意文件、Shell、进程能力；外部网页、插件和工具返回值均按不可信数据隔离。
- 卸载应用、重置设备或更换设备可能导致原设备密钥不可用，请提前使用加密迁移或备份功能。

## 下载与平台

前往 [GitHub Releases](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/latest) 或 [AtomGit 发行版](https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus/releases) 下载。正式版与测试预发布版分开标记，预发布版不会进入稳定版自动更新通道。

| 平台 | 典型发行包 | 说明 |
| --- | --- | --- |
| Android | `*-android-arm64-v8a.apk` | 大多数现代手机和平板推荐 |
| Android | `*-android-armeabi-v7a.apk` | 32 位 ARM 老设备 |
| Android | `*-android-x86_64.apk` | x86_64 模拟器或设备 |
| Android | `*-android-universal.apk` | 不确定架构时使用，体积较大 |
| iOS | `*-ios-unsigned.ipa` | 未签名，安装前需要自备证书重签 |
| Windows | `*-windows-x64.zip` | 解压运行 `gridnova_campus.exe` |
| Linux | `*-linux-x64.tar.gz` | 解压运行 `bundle/gridnova_campus` |
| macOS | `*-macos.zip` | 首次打开需在隐私与安全性设置中确认 |
| HarmonyOS | `*-harmonyos-arm64-unsigned.hap` | 未签名 arm64 HAP，需发布证书签名后安装 |

不同平台能力存在差异，详见[平台说明](docs/PLATFORMS.md)与[CI 发布说明](docs/CI.md)。

## 快速开始

1. 安装对应平台发行包并首次打开，应用在本机创建加密保险库。
2. 在课表页设置当前学期与开学周，手动添加第一门课或导入 ICS 日历。
3. 按需开启提醒、桌面组件与系统日历同步。
4. 插件商店默认不预置发现源：在「插件发现与自动检查」点「添加发现仓库」填写 GitHub raw / AtomGit raw 的 `catalog.json` HTTPS 地址，或点「导入压缩包」离线安装带签名的 `.gnplugin.zip`，再浏览安装；首次信任发布者前核对指纹、权限与来源。
5. 在底部主导航 → AI 配置格子 AI 模型与技能；界面会明确标注当前为联网模型模式。先使用只读查询，再按需允许插件安装或写操作。

## 开发

```bash
flutter pub get
flutter analyze --no-pub
flutter test --no-pub
dart format --output=none --set-exit-if-changed lib test integration_test
flutter build apk --release --target-platform android-arm64
```

主要目录：

```text
lib/
├── core/                 时间、学期、应用版本等通用核心
├── data/                 模型、Repository、加密保险库、空闲时间、ICS、课表图片
├── sync/                 提醒、系统日历、组件快照与变更检查点
├── platform/             原生平台桥接
├── plugins/
│   ├── agent/            格子 AI 模型适配、Agent 循环、安全管线、动作桥、插件安装器、skills
│   ├── marketplace/      发现源、受信安装、更新/回滚、商店服务
│   ├── runtime/          插件清单、声明式 flow v1/v2、会话 HTTP、导入映射、Runner、运行页面
│   ├── sdk/              .gnplugin 打包/验签/来源传输
│   ├── modules/          原生内置插件（课表、提醒、外观、更新、调试）
│   └── contracts/        宿主与插件契约
└── ui/                   课表、日程、设置、插件市场、Agent 工作台等界面
assets/agent/             内置 skills、JSON Schema 与模板
android/ ios/ ohos/ windows/ linux/ macos/  各平台工程
test/ integration_test/  单元、界面、合成回环与设备测试
docs/                    架构、插件、Agent、安全、构建与验收文档
```

## 文档

| 文档 | 内容 |
| --- | --- |
| [架构总览](docs/ARCHITECTURE.md) | 现行四层架构（UI、通用核心、通用插件能力、独立第三方插件）、现状要点与当前状态边界 |
| [新版架构评审](docs/plans/ARCHITECTURE_REVIEW.md) | 2026-12-24 现状审计、授权/隔离打断点、数据边界风险与分阶段改进优先级 |
| [插件化架构](docs/PLUGIN_ARCHITECTURE.md) | 插件内核、槽位、宿主边界、声明式运行时与外部插件约束 |
| [产品与插件边界](docs/PRODUCT_EDITION.md) | 默认纯核心与第三方校本插件边界、当前残余迁移项 |
| [总计划](docs/plans/README.md) | 插件化重构 P0–P11 记录、现行状态与 v5.1.1 对齐计划入口 |
| [5.1.1 对齐矩阵](docs/plans/SWUST_V511_PARITY_MATRIX.md) | 逐项 UI/功能对齐台账（2026-12-26 复核：352 条，93 已具备 / 150 部分 / 109 缺失；最新进度看对齐计划） |
| [Android 模拟器开发与验收](docs/ANDROID_EMULATOR_RUNBOOK.md) | 本机 AVD 启停、构造调试包、安装启动、截图/UI 树、logcat 与自驱开发飞轮 |
| [插件 SDK](docs/PLUGIN_SDK.md) | `.gnplugin` 格式、Ed25519 签名、CLI 与来源规范 |
| [插件市场](docs/PLUGIN_MARKETPLACE.md) | 默认无预置发现源、添加发现仓库、验签安装、信任、更新、回滚与仓库标准 |
| [声明式 flow v2](docs/PLUGIN_RUNTIME_V2.md) | 会话 HTTP、验证码、密码预处理、提取断言、数据映射、Runner 与运行页 |
| [Agent 运行时](docs/AGENT_RUNTIME.md) | 格子 AI 模型适配、技能资产、动作桥、插件安装与工作台 |
| [Agent 安全](docs/AGENT_SECURITY.md) | 固定提示词预设、不可信数据隔离、写动作与权限边界 |
| [内置浏览器](docs/BUILTIN_BROWSER.md) | 内置浏览器打开策略、系统 WebView 平台接入与降级行为 |
| [CI 与发布](docs/CI.md) | 多平台构建、预发布、GitHub Release 与 AtomGit 同步 |
| [应用更新](docs/UPDATES.md) | 更新源、校验、平台差异与预发布隔离 |
| [平台支持](docs/PLATFORMS.md) | Android/iOS/桌面/HarmonyOS 构建与平台能力差异 |
| [平台能力核对矩阵](docs/PLATFORM_CAPABILITY_MATRIX.md) | 2026-12-23 核对：Android 已有自有平台桥，iOS/HarmonyOS 提醒/日历/组件缺口与对齐优先级 |
| [测试体系](docs/TESTING.md) | CI 质量门、分片、本地测试命令与运行时测试注意事项 |
| [调试与设备排查](docs/DEBUGGING.md) | 调试/发布包隔离、DebugRecorder 边界、模拟器 UI 树与 logcat 排查 |
| [布局规则](docs/layout-rules.md) | 布局、同步、保险库与键盘避让的工程硬约束 |
| [数据兼容](docs/DATA_COMPATIBILITY.md) | 旧保险库、设置与插件数据升级门禁 |

## 参与贡献

- 基础软件、AI Agent、原生课表与声明式运行时的改进提交到本仓库。
- 学校适配、校历规则、教务认证抓取、校园服务等放入独立插件仓库，以标准 `.gnplugin` 发布。
- 提交插件前运行仓库 `tools/validate_repo.py`，确保 catalog@2 元数据、标签、版本、权限、摘要与签名完整。
- 请勿提交真实账号、密码、Cookie、验证码、个人课表/成绩、私有截图或签名私钥。

## 免责声明

本项目为独立开发的开源软件，与任何学校、教务机构或第三方服务提供方无隶属关系。第三方插件和教务数据源的可用性、准确性与合规性由相应作者和使用者负责；请遵守所在地规定与数据源服务条款，重要学业信息以学校正式系统为准。

## 许可

[MIT License](LICENSE)

<div align="center">

**万物皆插件，让每个人都能为自己的课表创造能力。**
