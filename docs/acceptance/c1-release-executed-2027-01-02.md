# C1 正式发版记录：cn.swust.campus-v2 0.5.21（2027-01-02）

> 这是 v2 链在 0.1.95（2026-12-28）之后第一次用**正式发布者私钥**签名并上架。
> 发布者：`ed25519:c152c23e418c28d8`（catalog 与 0.1.95 同身份，老用户不会被当成「首次信任新发布者」）。

## 1. 发版参数

| 项 | 值 |
| --- | --- |
| 版本 | `0.5.21`（channel `beta`） |
| 制品 digest | `a19cbe14c5a731541604e08fa42ba3b085cc1409db80e1b69fbdff895fe390c5` |
| 制品大小 | 835,583 B（catalog `sizeBytes`） |
| 制品文件 SHA-256 | `3a0f1f4d02d5…`（catalog `sha256`，与安装弹窗显示一致） |
| 离线包 | `plugin.gnplugin.zip`（4 个条目，逐字节与磁盘一致） |
| hostRange | `>=1.41.0 <2.0.0`（与 manifest 同步） |
| 支持宿主 | `>=5.2.0-pre.9 <6.0.0` |

## 2. 执行记录

```powershell
# 彩排（临时副本，正式密钥）：exit 0
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.21 `
  -KeyPath C:\Users\876762330\.gridnova\publisher\swust-market\signing-key.json -Rehearse

# 正式发版（写版本目录 + 更新 catalog）
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.21 `
  -KeyPath C:\Users\876762330\.gridnova\publisher\swust-market\signing-key.json
```

过程中脚本补了一步此前缺失的动作：把 `publisher.json` 复制进版本目录（`validate_repo` 会查，缺它直接判定「未签名版本不得进入目录」）。

## 3. 仓库校验

```
OK catalog plugins=1 validated
v2 chain 0.4.0..0.5.21 versions=30 errors=0 regressions=0
OK v2 chain validated
```

插件仓已推送 GitHub：`44d85c3..73bb0cf`（AtomGit 按用户指示跳过）。

## 4. 设备验收（真机 320244685900）

流程：插件管理「保留数据卸载」→ 插件商店「添加发现仓库」粘贴插件仓库链接（自动定位到 `raw.githubusercontent.com/.../catalog.json`）→ 安装 0.5.21。

安装弹窗显示：`版本 0.5.21 · 来自 西南科技大学校本插件市场`、`发布者 ed25519:c152c23e418c28d8`、`该发布者已被你信任`、`制品 SHA-256: 3a0f1f4d02d5…`。

安装后九项断言：

| 断言 | 结果 |
| --- | --- |
| `activeVersion` = 0.5.21 | PASS |
| `enabled` = true | PASS |
| `source` 以 `https://` 开头 | PASS（`https://github.com/MakeBlackSheepGreat/GridNova-Campus-SWUST-Plugins`） |
| `packages/` 含 `0.5.21.gnplugin` 与 `.sig.json` | PASS |
| `state.json` 可读 | PASS |
| 进程存活 / 无 FATAL | PASS |
| `previousVersion` / 会话文件 | INFO（卸载后 `previousVersion` 为空、会话文件缺失，属预期） |

截图：`build/release/mgr1.png`（卸载前）、`store2.png`/`store3.png`（商店卡片与发布者）、`install1.png`（确认弹窗含 SHA-256）、`build/release/` 下其余步骤图。

## 5. 影响与遗留

- **会话需要重新登录**：卸载插件会清掉 `plugin_sessions.sbk`（插件私有数据保留，但会话文件属于插件身份绑定范围）。B3 的设备复核正好需要这次登录。
- **AtomGit 未推**：用户明确指示不管；catalog 里仍保留 AtomGit 仓库描述，但本次只推了 GitHub。
- **channel 仍是 beta**：catalog 里该条目沿用 `beta`，正式转正需要单独决定（会改变用户端默认可见性）。
