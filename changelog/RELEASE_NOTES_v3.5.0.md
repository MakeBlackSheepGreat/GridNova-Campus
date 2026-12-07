# 格新校园 v3.5.0

> 西南科技大学本地校园管理中心。以课表为中心，辐射成绩、考试、实验安排。
> 纯本地存储，无云端、无遥测、无广告。

这一版做代码审计后的清理：一个真实缺陷、一批静默吞异常、一处重绘开销，外加 16 个边界测试。

---

## 一、修 `exists()` 把「读不了」当成「不存在」

```dart
// 之前
Future<bool> exists() async {
  try {
    if (await _file.exists()) {
      return await _file.length() > VaultFormat.headerFixedSize;
    }
  } catch (_) {}
  return false;
}
```

权限不足、文件被占用、磁盘 IO 错误——全都静默返回 `false`。用户看到的是「没有数据」，实际数据还在磁盘上，而且**排查时没有任何线索**。

改成区分两种失败并记日志：

```dart
} on FileSystemException catch (e) {
  debugPrint('[vault] 检查文件失败：${e.message} (${e.osError?.errorCode})');
  return false;
} catch (e) {
  debugPrint('[vault] 检查文件失败：$e');
  return false;
}
```

对调用方结论不变（没有可用的库），但出问题时能看到原因。

---

## 二、16 处空 catch 补上意图说明

审计发现 16 个 `catch (_) {}`。逐一看过上下文，**都是有意为之的「最佳努力」**，不是 bug：

| 位置 | 意图 |
|---|---|
| `vault.dart` 备份恢复 | 失败就继续走「文件缺失」分支 |
| `vault.dart` 临时文件清理 | 残留不影响主文件 |
| `vault.dart` destroy | 逐个删，删不掉的留给下次 |
| `session.dart` cookie 解析 | 单条坏了跳过，不拖累其余 |
| `aexp.dart` 预热请求 | 失败不影响后续正常请求 |
| `app_state.dart` 登出 | 服务端不可达也要清本地会话 |
| `debug_recorder.dart` ×5 | 调试记录失败无所谓 |

问题是**没写为什么**——将来维护者看到空 catch 会当成漏写的 bug，或者不敢动。全部补上注释：

```dart
} catch (_) {
  // 最佳努力：服务端登出失败也要清本地会话，忽略。
}
```

---

## 三、课程块加重绘隔离

课表横向翻页时，整个页面重绘。一周 20+ 个课程块，全部重画一遍。

给每个块包 `RepaintBoundary`，隔成独立图层：

- 已渲染的格子直接复用缓存图层
- 只有新滑入的那一列真正重绘

改动只有一层包裹，不影响布局（截图确认过课表渲染完全一致）。

---

## 四、16 个边界测试

新增 `test/robustness_test.dart`，专测「看起来简单但容易写错」的地方——这类逻辑出错时不会崩，只会静默算错一天，最难发现。

**周次换算**
- 第 1 周周一 = 开学日
- 第 1 周周日 = 开学后第 6 天
- 跨月：第 2 周周一 = 9 月 7 日
- 第 15 周周一 = 12 月 7 日（钉住这个反复出现的日期）
- 最后一周不越界

**`inWeek` 语义**
- 空周次集合 = 每周都有（自定义课程的语义，之前写错过一次）
- 指定周次时只在那些周出现

**放假查询**
- 当天、假期中间都命中
- 前一天、后一天不命中
- 带时间的 `DateTime` 也命中（只比日期）
- 单日假期两端正确

**配色稳定性**
- 同名课程种子相同（和 id 无关，跨学期同色）
- 不同课名种子不同
- 空课名不崩

测试总数 **183 → 199**。

---

## 五、审计过但没改的

诚实记录，避免下次重复排查：

| 检查项 | 结论 |
|---|---|
| 大列表虚拟化 | 12 处 `Column + for`，全是月历 42 格、设置项这类小列表，不需要 |
| build 里的 `sort` / `fold` | `credit_page` 的 116 门 fold 是微秒级，`calendar_page` 的 10 条排序同理 |
| 强制解包 `!` | 数据层 11 处，全部有前置 null 检查 |
| Timer / Controller 泄漏 | 无 |
| 数据层查询 | `courseById` 已是 O(1) map，`sessionsAt` 已按学期预索引 |
| `AppState` 巨型类（1523 行） | 拆分收益大但风险高，不在这次范围内 |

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
