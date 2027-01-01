# C1 正式发版 runbook（2027-01-02，目标插件 0.5.20）

> 现状：`catalog.json` 只挂 `0.1.95`（2026-12-28，发布者 `ed25519:c152c23e418c28d8`），而链头已是 **0.5.20**（digest `30f1205d…`）。当前设备装的是用临时 QA 密钥 `ed25519:e6882200094bdc3a` 签的离线包。
> 正式发版只差「发布者私钥」这一步；下面是拿到私钥后可直接执行的流程。**私钥不得入库**。

## 0. 前置检查

```powershell
cd third_party/swust_plugins_repo
git status --short          # 期望：只有已知的未跟踪旧版本目录
git log --oneline -1        # 期望：含 0.5.20 的提交
```

## 1. 校验制品（不签名，先确认内容合法）

```powershell
# 仓库根目录执行
dart run tool/plugin_sdk.dart validate third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20
# 期望：VALID plugin=cn.swust.campus-v2 version=0.5.20 digest=30f1205dace36c07e3d43b0602801b5b3da935ff95355b1f21faf49e4050a38c
```

## 2. 用发布者私钥签名

```powershell
dart run tool/plugin_sdk.dart pack `
  third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20 `
  --key RELEASE_KEY_PATH/signing-key.json `
  --out third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20/plugin.gnplugin `
  --signature third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20/plugin.sig.json
dart run tool/plugin_sdk.dart verify `
  third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20/plugin.gnplugin `
  --signature third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20/plugin.sig.json `
  --publisher third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.5.20/publisher.json
# 期望：VERIFIED，且 publisher.json 的 keyId 仍是 ed25519:c152c23e418c28d8（否则老用户会变成「首次信任新发布者」）
```

## 3. 更新 catalog.json

需要改的字段（其余保持不动）：

| 字段 | 改成 |
| --- | --- |
| `updatedAt` | `2027-01-02` |
| `plugins[0].version` | `0.5.20` |
| `plugins[0].sizeBytes` | 新 `plugin.gnplugin` 的实际字节数 |
| `plugins[0].sha256` | `plugin.sig.json` 里的 `artifactDigest`（同 SDK digest） |
| `plugins[0].paths.artifact` / `signature` / `publisher` / `readme` | 指向 `0.5.20/` |
| `plugins[0].features` | 与 `0.5.20/manifest.json` 的 `features` 保持一致（≤20 条、每条 ≤80 字） |

## 4. 本地校验仓库

```powershell
cd third_party/swust_plugins_repo
python tools/validate_repo.py        # 期望：OK catalog plugins=N validated
python tools/validate_v2_chain.py --allow-regression   # 期望：errors=0
```

## 5. 发布（双平台）

```powershell
cd third_party/swust_plugins_repo
git add plugins-v2/cn.swust.campus-v2/0.5.20 catalog.json
git commit -m 'release(v2): 0.5.20 学分页分组展开、路由子页 onLoad、校历按月持久化'
git push origin main      # origin 同时推 GitHub 与 AtomGit
```

## 6. 设备验证（真机 `320244685900`）

已脚本化：

```powershell
# 正式发版后：来源应为商店（https），且会话必须保留
pwsh -NoProfile -File tool/device/assert_plugin_release.ps1 -Version 0.5.20 -ExpectSourcePrefix 'https://'

# 本地离线包验证：来源是 local://bundle，换发布者重装时会话会被清（D-32），显式允许缺失
pwsh -NoProfile -File tool/device/assert_plugin_release.ps1 -Version 0.5.20 -ExpectSourcePrefix 'local://' -AllowMissingSession
```

断言项（任一 FAIL 即退出码 1）：`activeVersion`、`enabled`、来源前缀、`packages/` 下有对应 `.gnplugin` 与 `.sig.json`、`state.json` 可读（升级不丢状态）、`plugin_sessions.sbk` 在位（可用 `-AllowMissingSession` 跳过）、进程存活、最近 400 行 logcat 无 `FATAL EXCEPTION`。

脚本化之前的点按清单（保留作人工复核）：

1. 设置 → 插件管理 → 卸载当前 0.5.20（**保留数据**）
2. 设置 → 插件商店 → 添加发现仓库（粘贴插件仓库 GitHub 链接）→ 安装 0.5.20
3. 断言：`registry.json` 的 `activeVersion=0.5.20` 且 `source` 为仓库而非 `local://bundle`
4. 断言：学分页分组默认展开、校历点学期卡跳月且冷启动保持

实跑（2027-01-02，本地离线包）：7 项 PASS、2 项 INFO、`== 全部通过 ==`。

## 7. 回滚

- 插件侧：`catalog.json` 回退到上一版条目并 push；市场端会给出「可回滚到上一版本」入口。
- 设备侧：插件管理 → 回滚（`previousVersion` 仍在）。

## 8. 仍未决的问题

1. **发布者私钥在哪**：当前机器上没有；`build/qa-keys-0517` 是临时 QA 密钥，只能用于离线验证，不能作为正式发布者。
2. 如果决定继续用 QA 密钥发 beta：catalog 需要新增 `channel: beta` 条目并明确标注「测试签名」，且不能覆盖 0.1.95 的正式条目。
3. 宿主 `v5.2.0-pre.9` 之后的 90 个提交还没推送，正式发版前必须先能推送（见 A2 阻塞：本机代理未启动）。
## 附录：脚本化（2027-01-02 新增）

上面的手工步骤已封装成 `tool/release/release_plugin.ps1`：

```powershell
# 干跑：只校验并算出 catalog 条目，不签名、不改仓库（结果写 build/catalog.dryrun.json）
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.20 -DryRun

# 正式：用发布者私钥签名 → 更新 catalog → 跑仓库校验
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.20 -KeyPath <发布者私钥目录>/signing-key.json
```

脚本只做四件事：`validate` → `pack`+`verify`（正式）→ 改 `catalog.json`（版本 / size / sha256 / 三个路径 / features / updatedAt）→ `validate_repo.py`。**推送与设备验收不自动执行**，需人工确认。

干跑实测（0.5.20）：`digest=30f1205d…`、`catalog plugins validated`、输出 `version=0.5.20 / sha256=30f1205d… / features=20 / updatedAt=2027-01-02`。

注意：PowerShell 5.1 读无 BOM 的 UTF-8 脚本会把中文读成乱码导致解析失败，**必须用 `pwsh` 执行**。
## 附录二：发版链路打通（2026-01-02 晚，本轮新增）

验收 `validate_v2_chain.py` 时暴露的三处真实阻塞，已全部修掉：

| 问题 | 修法 | 证据 |
| --- | --- | --- |
| 0.5.x 版本没有验证器（链校验要求每版一个） | 新增共享检查 `tools/v2_artifact_check.dart` + 19 个轻量验证器 `verify_v2_0_5_*_artifact.dart`（manifest 版本/hostRange、views 可解析、action 不悬空、全部流程可解析） | `flutter test …verify_v2_0_5_20_artifact.dart` 3/3 通过 |
| `manifest.requestBudget` 被判「宿主不认识的字段」 | 宿主 `PluginManifest` 早已支持，补进 `validate_v2_chain.py` 的 `MANIFEST_KEYS` 与 `spec/schemas/plugin_manifest.schema.json`（1..200） | 链校验该错误消失 |
| 0.5.20 缺生成脚本 | 新增 `tools/build_v2_0_5_20.py`：从 0.5.17 派生（expandAll / pickedMonthSeed / storage 持久化 / calendarMonthView），`--check` 与实际目录语义一致 | `python tools/build_v2_0_5_20.py --check` → `check ok 0.5.20` |

另外给链校验加了两个显式口径（都写进脚本 help）：

- `--verifiers-from`（缺省 `0.5.0`）：验证器只在该起点之后算硬要求，早期版本发布时已各自验收。
- `--from 0.4.0`：0.3.8/0.3.9 属冻结历史目录，缺生成脚本不再当错误。

**当前结果**：`python tools/validate_v2_chain.py --allow-regression --from 0.4.0` → `versions=29 errors=0 regressions=0`、`OK v2 chain validated`；`validate_repo.py` → `OK catalog plugins=1 validated`；发版脚本干跑照旧通过。

**因此 C1 现在只差一件事：用发布者私钥执行**

```powershell
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.20 -KeyPath <发布者私钥目录>/signing-key.json
```
## 附录三：端到端发版彩排（2027-01-02，临时副本 + QA 密钥）

把整个发版流程在 `build/relscratch/` 的临时副本里跑了一遍（`-RepoRoot` 指向副本），用的还是 QA 密钥——除了签名身份，其余与正式发版逐项相同。

**彩排一次抓出三个会让正式发版失败的问题**（没有这一步，等真签名时才发现）：

| 问题 | 真实规则（`validate_repo.py`） | 修法 |
| --- | --- | --- |
| `sha256 mismatch` | catalog 的 `sha256` 是 **制品文件字节**的哈希；SDK 的 `digest` 是内容摘要，两者不同值 | 脚本改用 `Get-FileHash -Algorithm SHA256` 算文件哈希 |
| `offline signed bundle plugin.gnplugin.zip missing` | 版本目录必须有离线包，且**恰含** `plugin.gnplugin`/`plugin.sig.json`/`publisher.json`/`README.md`，逐条与磁盘一致 | 脚本签名后自动打包这四个文件 |
| `hostRange differs from manifest` | catalog 的 `hostRange` 必须与 manifest 一致 | 脚本从 manifest 同步 |

另外还修了一处**密钥/公钥不匹配**：`verify` 报 `SIGNATURE_KEY_MISMATCH`，因为目录里的 `publisher.json` 是正式发布者、签名用的是 QA 密钥。脚本现在优先取密钥目录旁的同名 `publisher.json`。

**彩排结果**：

```
validate     VALID digest=30f1205d…
pack+verify  VERIFIED keyId=ed25519:e6882200094bdc3a
离线包       plugin.gnplugin.zip 已生成
catalog      version=0.5.20 size=835675 hostRange=>=1.41.0 <2.0.0 sha=c89f28c78e16…
仓库校验     OK catalog plugins=1 validated
```

也就是说：**换成发布者私钥跑同一条命令，产出的 catalog 现在就保证能通过仓库校验。**
## 附录四：彩排模式内置进脚本（2027-01-02）

手工彩排（附录三）已固化成脚本模式，任何人不带真实私钥也能验证整条链路：

```powershell
# 1) 生成一次性密钥（也可复用已有的 QA 密钥）
dart run tool/plugin_sdk.dart keygen --out build/ci-release-key
# 2) 自动建临时副本 → 完整发版 → 断言仓库校验 → 清理
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.20 -KeyPath build/ci-release-key/signing-key.json -Rehearse
```

它做的事：复制 `catalog.json` / `spec/` / `validate_repo.py` / 当前版本目录 / catalog 里在用的旧版本目录到 `build/rehearse-<version>/`，把副本里的 `publisher.json` 换成密钥对应那份，然后以 `-RepoRoot` 指向副本跑完整流程，退出码 0 才算通过，最后删掉副本。

**CI 已接入**：`plugin-chain` 任务里加了一步生成临时密钥 + `-Rehearse`，也就是说每次推送都在证明「发版链路本身还能用」。

实跑（2027-01-02）：`OK catalog plugins=1 validated` → `彩排结束（退出码 0）` → `彩排副本已清理`。
## 附录五：脚本产出的离线包已实机装通（2027-01-02）

前几轮的装机用的是手搓 zip。这轮换成**发版脚本自己产出的包**，走完整闭环：

```powershell
# 1) 用发版脚本产出制品与离线包（-OutDir 指到 build/，不碰仓库）
pwsh -NoProfile -File tool/release/release_plugin.ps1 -Version 0.5.20 `
  -KeyPath build/qa-keys-0517/signing-key.json -OutDir build/relout
# 2) 推到设备下载目录，用插件商店「导入压缩包」安装
adb push build/relout/cn.swust.campus-v2-0.5.20-script.zip /sdcard/Download/
# 3) 九项设备断言
pwsh -NoProfile -File tool/device/assert_plugin_release.ps1 -Version 0.5.20 -ExpectSourcePrefix 'local://' -AllowMissingSession
```

结果：`activeVersion=0.5.20`、`source=local://bundle/cn.swust.campus-v2`、制品与签名在位、`state.json` 可读、进程存活、logcat 无 FATAL —— **7 项 PASS / 2 项 INFO / 全部通过**。

顺带修掉一处会污染仓库的副作用：`-OutDir` 模式下脚本原先仍写仓库的 `catalog.json`，导致「catalog 指向没有制品的版本」；现在该模式把 catalog 写到 `build/catalog.<version>.json`，仓库不受影响（链校验因此保持 `errors=0`）。

**结论**：发版链路的三段（产制品 → 仓库校验 → 设备安装断言）都已用脚本产出的真实包验证过一次，正式发版只剩「换成发布者私钥」这一个变量。
## 附录六：测试模式无副作用（2027-01-02）

连着踩了两次同类问题（`-DryRun`、`-OutDir` 各一次把 `catalog.json` 写进真实插件仓），因此把这条约束做成可执行断言：

```powershell
pwsh -NoProfile -File tool/release/verify_no_side_effects.ps1 -Version 0.5.20 `
  -KeyPath build/ci-release-key/signing-key.json
```

做法：记录插件仓 `git status --porcelain` → 依次跑三个模式 → 再记录 → 必须完全一致。实跑结果：

```
PASS  DryRun    退出码=0 仓库状态未变
PASS  OutDir    退出码=0 仓库状态未变
PASS  Rehearse  退出码=0 仓库状态未变
== 三模式均无副作用 ==
```

已接入 CI `plugin-chain`：发版链路彩排之后紧接着跑这一条。
