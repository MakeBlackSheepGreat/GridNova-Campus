# 格新校园 v3.9.0

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版是架构级的整理：把「学校」抽成一层，顺手砍掉两处明显的性能浪费。

功能上没有任何变化——所有改动都在结构层面。

---

## 一、学校抽象层

### 之前的问题

项目原来把「学校特有」的数据散在三处：

| 位置 | 内容 |
|---|---|
| `core/swust_time.dart` | 作息、校历、法定节假日、时段划分 |
| `fetch/jwglxt.dart` / `aexp.dart` | 教务系统的地址和解析规则 |
| `ui/credit_model.dart` | 通识选修 5 学分这类学分规则 |

`fetch/` 那边其实**已经有抽象了**——`AcademicAdapter` 接口管着几个教务系统，加系统只要实现一个类。但「作息/校历/学分规则」这些**与教务系统无关、只与学校有关**的东西是硬编码的。

想换一所学校，得同时改三处，而且没有清单能告诉你「到底要改哪些」。

### 现在

新增 `lib/school/`：

```
lib/school/
  school.dart          SchoolProfile 抽象 + SchoolRegistry 注册表
  swust_profile.dart   西南科技大学的实现
```

`SchoolProfile` 就是那份清单——一个学校要提供什么，接口里全写着：

```dart
abstract class SchoolProfile {
  String get id;
  String get name;
  String get shortName;

  Uri get casBaseUrl;           // 认证
  String? get vpnHint;

  List<SourceKind> get sourceKinds;   // 教务系统

  Schedule get defaultSchedule;       // 作息
  Map<String, TermDate> get calendar; // 校历
  List<SwustHoliday> get holidays;    // 节假日
  List<PeriodBand> get bands;         // 时段

  List<GeneralRequirement> get generalRequirements;  // 学分规则
  List<CampusLink> get campusLinks;                  // 常用入口
}
```

上层通过 `AppState.school` 拿，不再直接引用 `swustCalendar` / `swustHolidays` 这些常量。

**校历页已经改造完**：学期列表和放假安排都走 `state.school`，页面里不再出现 `swust` 字样。

### 接新学校的流程

1. 写 `lib/school/<id>_profile.dart`，实现 `SchoolProfile`
2. 在 `registerBuiltinSchools()` 里注册
3. 如果教务系统也不同，再写一个 `AcademicAdapter`
4. `data/`、`sync/`、`ui/` 绝大部分不用动

完整示例和约定写在 `docs/ARCHITECTURE.md`。

### 两个抽象层的分工

容易混，这里说清楚：

| 层 | 接口 | 换它意味着 |
|---|---|---|
| 学校 | `SchoolProfile` | 换一所学校 |
| 教务系统 | `AcademicAdapter` | 换一个教务系统 |

同一所学校可以有多个教务系统（西科就有三个），换学校也不一定换教务系统（另一所也用正方的话 `JwglxtAdapter` 直接复用）。

---

## 二、启动速度

### 每次冷启动都全量扫一遍

`_ensureDefaults()` 负责启动时的数据纠错：补默认数据源、清掉早期误抓的课程。它每次启动都跑，即使这些迁移早就完成了——要遍历 `sources`、`sessions`、`courses` 三个集合。数据攒到几百门课以后，这是启动里最不值得的一段。

**改法**：给 `AppSettings` 加 `migrationVersion`。迁移跑完写回版本号，下次启动看到版本够了直接 return。

```dart
static const int _migrationVersion = 1;

if (repo.document.settings.migrationVersion >= _migrationVersion) {
  return false;   // 已经迁过了，不用再扫
}
```

以后每加一条启动期迁移，`_migrationVersion` +1 即可。

---

## 三、动画流畅度

### 同步时整棵树在重建

`HomePage.build` 里读了 `state.syncProgress`，而 `syncProgress` 在同步过程中每秒更新十几次。结果是**每次进度变化都重建整个 home**——包括课表、成绩、综合、设置四个页面的外壳。

同步的时候切页面会感觉钝，根子在这里。

**改法**：把进度条改成自己订阅。

```dart
class _SyncBar extends StatelessWidget {
  Widget build(BuildContext context) {
    final progress = context.select<AppState, SyncProgress?>((s) => s.syncProgress);
    if (progress == null) return const SizedBox.shrink();
    ...
  }
}
```

现在进度变化只重建那一条 60px 高的横条，四个页面不受影响。

---

## 四、架构文档

新增 `docs/ARCHITECTURE.md`：

- 分层图与依赖方向
- 两个抽象层的分工
- **接一所新学校的完整流程**（含代码模板）
- 数据标准化约定（`FetchBundle`、`CourseSession` 只存规则不存日期）
- 性能约定（启动延迟、迁移版本号、`select` vs `watch`、`RepaintBoundary`）
- 已知技术债清单

---

## 五、测试

211 个测试全过，功能行为没变。

---

## 升级说明

**从 v2.1.1 起签名已固定**，可以直接覆盖安装。

---

## 下载

| 平台 | 文件 | 说明 |
|---|---|---|
| Android | `*-android-arm64-v8a.apk` | **推荐**。绝大多数手机选这个，体积最小 |
| Android | `*-android-armeabi-v7a.apk` | 老机型（32 位）选这个 |
| Android | `*-android-x86_64.apk` | 模拟器 / x86 平板选这个 |
| Android | `*-android-universal.apk` | 分不清架构就选它，体积最大但一定能跑 |
| iOS | `*-ios-unsigned.zip` | **未签名**，需要自备证书重签才能装真机 |
| Windows | `*-windows-x64.zip` | 解压后运行 `gridnova_campus.exe` |
| Linux | `*-linux-x64.tar.gz` | 解压后运行 `bundle/gridnova_campus` |
| macOS | `*-macos.zip` | 首次打开需在「系统设置 → 隐私与安全性」里放行 |

---

## 校验

下载后可核对 SHA256：

```
sha256sum *
```

---

## 数据安全

所有数据存在本机，不上传任何服务器，不采集任何使用数据。

抓取时直连学校系统，不经过第三方服务器。

数据用 AES-256-GCM 加密，密钥托管在系统密钥库。打开应用不需要密码，但把数据文件拷到别的设备也解不开。

---

**作者**：LiteBlackSheep
**鸣谢**：年少血热 · 旧梦 · 风吹雨
**协议**：MIT
**项目**：https://github.com/MakeBlackSheepGreat/GridNova-Campus