<div align="center">

# 格新校园

**西南科技大学 · 本地校园管理中心**

课表、成绩、考试、实验安排，全在本地跑

不上传 · 不登录云端 · 拷走也解不开

> 原名「西科小格子」。v4.0.0 起更名为「格新校园」，
> 包名 `cn.swust.black` → `cn.gridnova.campus`。
> 因为包名变更，这是一个全新应用，老版本用户需要重新安装。

[![Release](https://img.shields.io/github/v/release/MakeBlackSheepGreat/GridNova-Campus?style=flat-square&color=4C8DFF)](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases)
[![Flutter](https://img.shields.io/badge/Flutter-3.41.5-02569B?style=flat-square&logo=flutter)](https://flutter.dev)
[![License](https://img.shields.io/badge/License-MIT-3FCF8E?style=flat-square)](LICENSE)
[![Campus Checks](https://github.com/MakeBlackSheepGreat/GridNova-Campus/actions/workflows/campus-checks.yml/badge.svg?branch=codex%2Fcampus-schedule-reliability)](https://github.com/MakeBlackSheepGreat/GridNova-Campus/actions/workflows/campus-checks.yml?query=branch%3Acodex%2Fcampus-schedule-reliability)

</div>

---

## 它解决什么问题

西科大的教务系统是三个独立系统拼起来的：

| 系统 | 地址 | 提供什么 |
| :--- | :--- | :--- |
| 新教务（正方 jwglxt） | `jwxt.swust.edu.cn` | 课表、成绩、考试 |
| 老教务（矩阵 ColdFusion） | `matrix.dean.swust.edu.cn` | 部分成绩、学籍 |
| 实验教务（正方 AEXP） | `sjjx.dean.swust.edu.cn` | 实验课安排 |

**但它们其实是同一个身份。** 三个系统共用 `cas.swust.edu.cn` 的 CAS 认证，所以这里做的是「一次认证 → 同步全部」，而不是「三个系统各存一套账号密码」。

而且这些系统**只在内网**。不在校园网 WiFi 下、没开 aTrust，登录会失败、同步会超时——这一点在数据源页有常驻提示。

---

## 它长什么样

<table>
<tr>
<td width="50%">

**课表**

- 左右滑动切换周，跟手带过渡
- 12 节严格等高，自适应设备高度
- 考试直接画在格子里，点开看考场座位
- 自定义课程：教务没有的课手动加，支持不连续周次
- 五套配色 + 背景图 + 可调字号间距

</td>
<td width="50%">

**成绩与考试**

- 必修绩点单独统计（保研看的是它）
- 按课程名搜索、按必修/限选/任选/体育筛选
- 明细一键折叠
- 考试倒计时按自然日算，显示第几周
- 详情弹窗含考场、座位、场次

</td>
</tr>
</table>

**其他**

- **综合页** — 校历、校园地图、三个教务系统的浏览器跳转
- **主题** — 10 套 MD3 配色方案，或用 HSL 滑杆自定义种子色
- **同步** — 全量 / 轻量双模式，首次自动全量

---

## 安全模型

这是本项目的核心设计，值得单独说清楚。

### 不需要密码，但拷走也打不开

```
设备密钥库（Android Keystore / iOS Keychain / DPAPI / libsecret）
        │
        │ 派生出 AES-256-GCM 密钥
        ▼
   vault.sbk  ← 所有数据在这里，加密存放
```

- **打开应用不需要输入密码** — 密钥由系统密钥库托管，随设备走
- **文件拷到别的设备解不开** — 密钥只存在于原设备的密钥库里
- **不上传任何服务器** — 没有后端，没有账号体系，没有遥测

### 代价

换手机、恢复出厂、卸载重装后，**本机密钥会消失**，届时数据无法恢复。应用会在首次启动时明确提示这一点，请自己留一份备份。

### 为什么不用密码

密码方案的问题在于：**用户会忘记，而忘了就是永久丢失**。系统密钥库方案把「记住密码」这件事交给了操作系统，安全性和可用性都更好。

---

## 快速开始

### 直接装

到 [Releases](https://github.com/MakeBlackSheepGreat/GridNova-Campus/releases) 下载对应平台的包：

| 平台 | 文件 | 说明 |
| :--- | :--- | :--- |
| Android | `*-android-arm64-v8a.apk` | **推荐**，绝大多数手机选这个，约 18 MB |
| Android | `*-android-armeabi-v7a.apk` | 老机型（32 位） |
| Android | `*-android-x86_64.apk` | 模拟器 / x86 平板 |
| Android | `*-android-universal.apk` | 分不清架构就选它，体积最大但一定能跑 |
| iOS | `*-ios-unsigned.zip` | **未签名**，需自备证书重签 |
| Windows | `*-windows.zip` | 解压运行 `gridnova_campus.exe` |
| Linux | `*-linux.tar.gz` | 解压运行 `bundle/gridnova_campus` |
| macOS | `*-macos.zip` | 首次打开需在「隐私与安全性」放行 |

### 自己构建

```bash
flutter pub get
flutter test          # 运行全部 Flutter 测试
flutter build apk --release --target-platform android-arm64
```

环境要求与踩坑记录见 [docs/BUILD_NOTES.md](docs/BUILD_NOTES.md)。

---

## 技术栈

```
Flutter 3.41.5 / Dart 3.11.3
├─ cryptography 2.9.0      AES-256-GCM
├─ flutter_secure_storage  系统密钥库
├─ provider                状态管理
├─ html                    教务页面解析
└─ image_picker            课表背景图
```

目标平台：Android / iOS / Windows / macOS / Linux

---

## 代码结构

```
lib/
├── core/campus_time.dart          作息表与校历（实测自教务处）
├── data/
│   ├── models.dart               统一数据模型 + 周次编码
│   ├── crypto.dart               加密原语（AES-GCM / 文件格式）
│   ├── device_key_store.dart     设备密钥库封装
│   ├── vault.dart                加密保险库 + 设置模型
│   └── repository.dart           多源归并、索引、统计
├── net/
│   ├── session.dart              HTTP 会话 + Cookie 罐 + 字符集兜底
│   └── rsa.dart                  RSA PKCS#1 v1.5（正方登录用）
├── auth/unified_auth.dart        CAS 统一身份认证（短信验证码）
├── fetch/
│   ├── adapter.dart              适配器协议
│   ├── jwglxt.dart               正方新版教务
│   ├── matrix.dart               矩阵老教务
│   ├── aexp.dart                 正方实验教务
│   ├── calendar_fetcher.dart     校历 PDF 解析
│   ├── parsers.dart              HTML 网格重建与格子解析
│   └── registry.dart             数据源注册
├── sync/sync_engine.dart         同步编排（全量 / 轻量）
└── ui/
    ├── timetable_page.dart       课表页编排
    ├── timetable_grid.dart       网格与背景
    ├── timetable_cards.dart      课程卡片
    ├── grades_page.dart          成绩
    ├── exams_page.dart           考试
    ├── campus_hub_page.dart      综合页
    ├── theme_page.dart           MD3 主题
    ├── interaction_page.dart     交互设置
    ├── settings_page.dart        设置
    ├── sources_page.dart         数据源
    └── widgets/                  可复用组件
```

---

## 文档

| 文档 | 内容 |
| :--- | :--- |
| [ARCHITECTURE.md](docs/ARCHITECTURE.md) | 分层、关键设计决策、错误语义 |
| [ADAPTERS.md](docs/ADAPTERS.md) | 四个教务系统的接口实测记录 |
| [AUTH.md](docs/AUTH.md) | CAS 统一认证的完整流程 |
| [BUILD_NOTES.md](docs/BUILD_NOTES.md) | 本机构建踩坑全记录 |
| [PLATFORMS.md](docs/PLATFORMS.md) | 各平台构建指引与能力对照 |
| [CI.md](docs/CI.md) | GitHub Actions 与发布流程 |
| [DEBUGGING.md](docs/DEBUGGING.md) | 真机调试工作流 |

---

## 已知限制

1. **必须校园网或 aTrust** — 三个教务系统都部署在内网，校外访问不到
2. **登录需要人工收短信** — 动态码由学校下发到绑定手机号，无法自动化
3. **会话会过期** — 通常数小时到数天，过期后需重新验证一次手机号
4. **iOS 未签名** — 需要自备开发者证书重签才能装真机
5. **换设备需重新登录** — 密钥不随数据走，这是安全设计的代价

---

## 开源

MIT License。欢迎提 Issue 和 PR。

**不要提交任何真实凭据。** 仓库有提交前扫描（`tools/check_secrets.py`），会拦截 Cookie、AppID、手机号等敏感内容。

### 关于调试产物

应用内置了调试记录器，可以把教务系统返回的页面快照存到应用私有目录（`Android/data/cn.gridnova.campus.debug/files/debug/`），用于排查解析偏差。这些快照**不含凭据**，但可能包含课程名、成绩等信息——提交前请自行检查。

---

## 免责

本项目是非官方的个人作品，与西南科技大学无隶属关系。

所有数据来自学校公开提供给学生的教务系统，软件只做本地展示与整理。使用前请确认符合学校相关规定。

---

<div align="center">

**Made by [LiteBlackSheep](https://github.com/MakeBlackSheepGreat)**

如果这个项目帮到了你，给个 ⭐ 就好

</div>
