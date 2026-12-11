# v4.26.2

> ⚠️ **本版本没有产出安装包。**
>
> 那次提交漏跑了 `dart format`，CI 的「格式检查」步骤失败，后续打包全部跳过。
> 代码本身没问题——**v4.26.3 及以后已包含这里的全部修复**，请下载最新版本。
>
> 保留这份说明是因为它记录了一次真实的数据丢失事故和根因分析，有参考价值。

修一次真实发生的数据丢失。

## 事故

2026-12-12 00:25，真机上 `vault.sbk` 凭空消失，只剩 `vault.sbk.bak`。
重启后应用显示「我已读完，创建本地数据」——看起来像所有数据都没了。

实际数据完好：`.bak` 是 58,670 字节的完整保险库。

## 两个原因

### 一、写入不是原子的

```dart
// 旧代码
if (await _file.exists()) {
  await _file.rename(_backup.path);   // ← 主文件被搬走
}
await _tmp.rename(_file.path);        // ← 新文件才就位
```

两步之间有个窗口期，**主文件是不存在的**。进程在这个窗口里被杀
（force-stop、低内存回收、系统重启），目录里就只剩 `.bak`。

「rename 是原子操作」只保证单次 rename，不保证「搬走旧的 + 搬入新的」
这两步合起来原子。

改成 copy：

```dart
if (await _file.exists()) {
  await _file.copy(_backup.path);     // 主文件全程存在
}
await _tmp.rename(_file.path);
```

### 二、备份恢复的代码走不到

`open()` 里本来就有「主文件不存在就从备份恢复」的逻辑，但启动流程是：

```dart
// Vault.init()
if (!await exists()) {
  _state = VaultState.empty;   // ← 只看主文件
  return _state;               // ← 直接返回，open() 根本不会被调用
}
final result = await open();   // 备份恢复在这里面
```

于是恢复逻辑成了死代码。

改成先试备份再判空：

```dart
if (!await exists() && await _backup.exists()) {
  await _backup.copy(_file.path);
}
if (!await exists()) {
  _state = VaultState.empty;
  return _state;
}
```

## 验证

真机端到端：删掉 `vault.sbk` 只留 `.bak`，重启 → 主文件自动恢复，
直接进课表（不是引导页），数据完整。

新增 `vault_robustness_test.dart` 3 个用例：

| 用例 | 守什么 |
|---|---|
| 写完一次之后主文件和备份都在 | 保存不会留下空窗 |
| 主文件被删、只剩备份，init 要能恢复 | 本次事故的回归 |
| 主文件和备份都没了才算真的没有 | 不误报「有数据」 |

> 测试里三个 `Vault` 实例必须共用一个 `InMemoryKeyStore`——它代表本机
> 系统密钥库。每次新建等于换了台设备，备份恢复出来也解不开。

## 顺带

- 调课按钮从「其他时段」之后挪到「本节课日期」之后，课多时不用滚到底
- 调课记录在详情里显示「这节是调课来的：原为周X 第 N-M 节」
- 调课记录在课表格子右上角加小圆点标记

