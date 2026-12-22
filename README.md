<div align="center">

# 格新校园 · GridNova Campus

**面向大学生的本地校园日程与学习管理应用**

集中查看课表、成绩、考试与日程。数据加密保存在本机，支持多平台使用。

[![Release](https://img.shields.io/github/v/release/MakeBlackSheepGreat/GridNova-Campus?style=flat-square&color=4C8DFF)](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.41.5-02569B?style=flat-square&logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-3FCF8E?style=flat-square)](LICENSE)
[![Release Actions](https://github.com/MakeBlackSheepGreat/GridNova-Campus/actions/workflows/release.yml/badge.svg?branch=main)](https://github.com/MakeBlackSheepGreat/GridNova-Campus/actions/workflows/release.yml)

[下载最新版本](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/latest) · [查看更新日志](changelog/README.md) · [报告问题](https://github.com/MakeBlackSheepGreat/GridNova-Campus/issues)

</div>

---

## 项目简介

格新校园将学习安排和校园日程汇集到一个应用中。你可以查看每周课程、跟进考试和成绩、规划空闲时间，也可以管理提醒、导出日历或备份迁移本地数据。

应用采用本地优先设计。个人数据存放在设备上的加密保险库中，不依赖项目方服务器账户。连接并同步教务数据时，应用会直接访问你所配置的数据源，认证信息用于对应系统的登录与请求。

## 功能一览

| 模块 | 能力 |
| --- | --- |
| 课表 | 周视图、课程详情、自定义课程、个人课程别名、课程筛选与显示设置、整学期或单周图片导出 |
| 学习规划 | 成绩统计、绩点模拟、学分进度、教务培养方案 PDF 解析、考试状态与复习任务 |
| 日程提醒 | 本地日程、系统日历导入导出、考试和课程提醒 |
| 时间管理 | 空闲时间查询、考试周安排、调课记录与有限周次规则 |
| 个性化 | 深浅主题、配色、课表背景、综合页快捷入口和桌面组件 |
| 数据管理 | 加密备份与迁移、隐私显示控制 |
| 应用更新 | 自动检查与手动检查新版本；按语言、时区和网络选择 AtomGit / GitHub 更新源；Android 正式版支持应用内下载、校验并交给系统安装 |
| 多平台 | Android、iOS、Windows、macOS 和 Linux |

不同平台的功能支持有所差异，详见[平台说明](docs/PLATFORMS.md)。

在「课表 → 课表页设置 → 导出课表图片」中，可预览、保存或分享整学期或选中周的 PNG。教师和地点默认隐藏。

全量同步时，应用会查找教务系统提供的培养方案 PDF，在本机解析并缓存课程记录。每周轻量同步跳过此项。未提供附件、文件为纯扫描件或表格未能识别时，可在「设置 → 培养方案」查看原因。课程和学分要求以教务原文为准。

## 隐私与数据安全

- 本地保险库使用 AES-256-GCM 加密，解密密钥由设备密钥库保管。
- 项目未提供云账户，也没有项目方的数据同步服务器或遥测服务。
- 检查更新只读取 AtomGit 或 GitHub 上公开的发行版信息，不上传课表、账号、设备标识或使用统计；可在「设置 → 检查更新」关闭启动时自动检查。
- 教务同步会连接用户配置的数据源。请仅在你信任的网络和设备上登录。
- 卸载应用、重置设备或更换设备可能导致原设备密钥不可用。请提前使用应用的加密迁移功能保存副本，并妥善保管迁移口令。
- 加密备份文件与迁移口令应分开保存。遗失口令可能未能恢复备份内容。

## 下载与安装

前往 [GitHub Releases](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases/latest) 或 [AtomGit 发行版](https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus/releases) 下载最新发行版。Android 手机通常选择 `android-arm64-v8a.apk`。

应用内可在「设置 → 检查更新」手动检查，正式构建也会在启动后自动检查。中国网络环境优先从 AtomGit 发行版获取更新，国际网络环境优先使用 GitHub；综合判定不合适时可以在更新页手动切换更新源。Android 正式版下载并校验 APK 后会打开系统安装界面；桌面端和 iOS 打开对应发行版页面。

| 平台 | 发行包 | 说明 |
| --- | --- | --- |
| Android | `*-android-arm64-v8a.apk` | 推荐用于大多数较新的手机和平板 |
| Android | `*-android-armeabi-v7a.apk` | 适用于 32 位 ARM 设备 |
| Android | `*-android-x86_64.apk` | 适用于 x86_64 模拟器或设备 |
| Android | `*-android-universal.apk` | 通用包，体积较大，适合不确定设备架构时使用 |
| iOS | `*-ios-unsigned.ipa` | 未签名构建，安装到设备前需要自行签名 |
| Windows | `*-windows-x64.zip` | 解压后运行 `gridnova_campus.exe` |
| Linux | `*-linux-x64.tar.gz` | 解压后运行 `bundle/gridnova_campus` |
| macOS | `*-macos.zip` | 首次打开可能需要在系统隐私与安全设置中确认 |

需要记录下载文件的 SHA-256 时，可在 Linux 或 macOS 上运行：

```bash
sha256sum <下载的文件>
```

首次使用时，可在应用中按提示添加数据源并完成登录。数据源的网络可达性、认证方式和可提供的数据范围取决于对应服务。

## 开发与构建

### 环境要求

- Flutter 3.41.5，Dart 3.11 或兼容版本
- Android 构建需要 Android SDK 与 JDK 17–24
- 其他目标平台需要对应平台的 Flutter 构建工具

### 常用命令

```bash
flutter pub get
flutter analyze
flutter test --reporter expanded
flutter build apk --release --target-platform android-arm64
```

更多构建步骤、签名说明与平台限制见[构建说明](docs/BUILD_NOTES.md)和[平台支持表](docs/PLATFORMS.md)。

## 自动构建与发布

- 向 `main` 推送提交会触发多平台 Release 工作流，构建并保存 CI 产物。
- 推送 `v*` 格式的版本标签会运行检查与多平台构建，检查通过后创建 GitHub Release，并把同一发行版说明和附件同步到 AtomGit Release（需要 `ATOMGIT_TOKEN` Secret）。
- `codex/**` 分支会运行分析、测试和 Android Debug 构建。

工作流详情见 [GitHub Actions 发布说明](docs/CI.md)。

## 项目结构

```text
lib/
├── auth/       数据源认证
├── core/       时间、学期等核心规则
├── data/       数据模型、加密保险库与仓储
├── fetch/      数据源适配和解析
├── net/        网络会话与协议工具
├── platform/   Android 等平台能力桥接
├── school/     校历和课程规则数据
├── sync/       同步、恢复和组件数据投影
└── ui/         页面、状态与界面组件

android/        Android 原生能力与桌面组件
docs/           架构、构建、平台和验收文档
integration_test/ 设备端集成测试
test/           单元与界面测试
```

## 文档

| 文档 | 内容 |
| --- | --- |
| [架构说明](docs/ARCHITECTURE.md) | 模块分层与关键设计 |
| [数据源适配](docs/ADAPTERS.md) | 数据源适配器和解析记录 |
| [认证流程](docs/AUTH.md) | 数据源认证实现说明 |
| [构建说明](docs/BUILD_NOTES.md) | 开发环境和构建步骤 |
| [平台支持](docs/PLATFORMS.md) | 各平台能力与限制 |
| [CI 与发布](docs/CI.md) | GitHub Actions 和发版流程 |
| [应用更新](docs/UPDATES.md) | 更新源判定、下载校验、平台差异与隐私说明 |
| [插件化架构](docs/PLUGIN_ARCHITECTURE.md) | 已有插件内核与目标宿主边界 |
| [重构总计划](docs/plans/README.md) | 插件市场、AI 插件设计、内置浏览器与鸿蒙适配的阶段和验收门 |
| [架构决策与威胁模型](docs/adr/README.md) | 外部插件运行时、清单协议、ArkWeb 实测与安全边界 |
| [插件 SDK 与发布来源](docs/PLUGIN_SDK.md) | 声明式插件确定性打包、Ed25519 签名、CLI 与仓库链接规范 |
| [插件市场本地核心](docs/PLUGIN_MARKETPLACE.md) | 受信安装、依赖、更新回滚、启停与数据保留（P5 离线检查点） |
| [Agent 运行时](docs/AGENT_RUNTIME.md) | BYOK 模型适配、预算循环与只读工具边界（P6 离线检查点） |
| [数据升级兼容约束](docs/DATA_COMPATIBILITY.md) | 旧版保险库、设置、密钥与插件数据升级不丢失的门禁和回归 |
| [Agent 安全钩子](docs/AGENT_SECURITY.md) | 固定提示词预设、违法内容闸门、脱敏与工具数据隔离（P7 检查点） |
| [PTC 沙箱](docs/PTC_SANDBOX.md) | 受限 JSON 指令程序、只读工具执行、预算取消与脱敏基础（P9 检查点） |
| [浏览器配置与受控 CDP 基础](docs/BROWSER_CDP.md) | 离线 BrowserProfile 与仅回环 WebSocket CDP 客户端（P8 检查点） |
| [更新日志](changelog/README.md) | 各发行版本的变化 |

## 贡献

欢迎通过 [Issues](https://github.com/MakeBlackSheepGreat/GridNova-Campus/issues) 报告问题或提交建议，也欢迎提交 Pull Request。提交前请运行静态分析和相关测试。

请勿提交真实账号、密码、Cookie、验证码、个人课程截图或含个人信息的备份文件。调试快照也可能含课程和成绩等个人内容，分享前请先检查并脱敏。

## 免责声明

本项目为独立开发的非官方软件，与任何学校、教务机构或教育服务提供方均无隶属关系。项目不代表相关机构的观点，也不保证第三方数据源持续可用或数据始终完整准确。请遵守数据源服务条款和所在地适用规定，并自行核对重要学业信息。

## 许可

[MIT License](LICENSE)

<div align="center">

**Made by [LiteBlackSheep](https://github.com/MakeBlackSheepGreat)**

如果这个项目对你有帮助，欢迎点 ⭐ 支持。

</div>
