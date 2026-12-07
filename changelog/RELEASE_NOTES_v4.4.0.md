# v4.4.0

删掉自动锁定，修好备份的导出与恢复。

## 一、自动锁定：净损失，已删除

这段代码看着像安全功能，实际什么都不保护。

本应用**没有主密码**。密钥由系统密钥库托管，`Vault.open()` 直接从
`keyStore.read()` 取，不需要任何输入。自动锁定的行为是：

```dart
// 无操作 N 分钟后
lock();                    // 清掉内存里的密钥与明文

// main.dart 紧接着：
if (state.vaultState == VaultState.locked && !_autoReopenTried) {
  _autoReopenTried = true;
  state.openVault();       // 立刻重新读盘解开
}
```

原注释自己就写了：「设备绑定模式下，锁定只是清内存，重新进入应用会自动再解开」。

**净效果**：用户看不到任何变化，但每次都要重新做一遍 PBKDF2 派生 +
AES 解密。零安全收益，纯开销。

留着它还有坏处：设置里写着「无操作 10 分钟后锁定」，让人以为数据受保护。
实际上任何人拿到解锁的手机，打开应用就能看——这才是需要说清的事实。

### 删了什么

| 项 | 说明 |
|---|---|
| `AppSettings.autoLockMinutes` | 字段 + JSON 读写 |
| `_autoLockTimer` / `_scheduleAutoLock()` | 定时器 |
| `_touch()` / `noteActivity()` / `lastActivity` | 只为重置计时存在的死代码 |
| 设置页「自动锁定」条目 + `_pickAutoLock()` | UI |

### 保留了什么

`lock()` 和 `VaultState.locked` 保留——它们是两条真实路径需要的：

- `destroy()`：销毁数据前先抹内存
- `dispose()`：进程退出时减少密钥驻留
- 打开失败（密钥读不到、文件损坏）时确实是「打不开」，不是伪造的状态

## 二、导出备份：之前导出了，但你拿不到

原来写进 `state.dataDir`：

```dart
final path = '${dir.path}/gridnova-campus-backup-$stamp.json';
```

Android 上那是 `/data/data/cn.gridnova.campus/files/`——应用私有目录，
其他应用无权访问，用户在文件管理器里也翻不到。**「导出」等于没有导出。**

改成走 SAF（和 .ics 导出同一套 `FilePicker.saveFile`）：

```dart
final saved = await FilePicker.saveFile(
  fileName: name,
  bytes: utf8.encode(text),
  mimeType: 'application/json',
  dialogTitle: '保存备份',
);
```

**实测**：弹出系统文件选择器，默认定位「下载」，保存后文件真的写出来了：

```
-rw-rw---- 84420  /sdcard/Download/gridnova-campus-backup-2026-12-08T00-32-37.json
{ "schemaVersion": 2, "profile": { "studentNo": null, ... } }
```

## 三、从备份恢复：扫的是沙盒里的目录

原来 `dir.listSync()` 扫应用私有目录里的 `.json`。同样的问题——
用户从别的手机拷来的备份永远不在那里。

而且文案和实现对不上：筛选 `.json`，提示语写「没有找到 .sbk 备份文件」。

改成 `FilePicker.pickFile` 让用户自己挑。Android 上返回的是 content:// URI，
拿不到真实路径，所以新增 `importPlaintextText(String)`，先读成字符串再解析。

## 四、这个应用的安全边界（说清楚）

| 项 | 真实作用 |
|---|---|
| 数据加密 | **真的**。`vault.sbk` 是 AES-256-GCM 密文，拷走解不开 |
| 数据密钥 | 事实说明：密钥在系统密钥库，与设备绑定，无法导出 |
| 导出备份 | 明文 JSON（名字就写着「请自己妥善保管」），修完才真能拿到 |
| 从备份恢复 | 用本机密钥重新加密，换机迁移的唯一通道 |
| 销毁本地数据 | 真的删文件 |
| ~~自动锁定~~ | 零作用，已删 |

**换机 = 数据打不开**，这是当前设计的必然结果：没有主密码，密钥跟着设备。
能跨设备的只有明文 JSON 备份。这一点在界面文案里写清楚了。

## 五、验证

258 个测试全过，`flutter analyze` 无问题。真机验证：

- 设置 → 安全：只剩 4 项，无「自动锁定」
- 导出：写到 `/sdcard/Download/`，84 KB 明文 JSON
- 导入：系统文件选择器弹出，定位「下载」
