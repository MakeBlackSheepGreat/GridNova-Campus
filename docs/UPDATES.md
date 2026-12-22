# 应用更新

应用在「设置 → 检查更新」提供手动检查和下载入口；正式构建在保险库解锁后延迟 4 秒自动检查一次。更新模块位于 `lib/update/`，不读取或上传保险库数据。

## 更新源

| 渠道 | 读取方式 | 说明 |
| --- | --- | --- |
| GitHub | `api.github.com/repos/.../releases/latest` | 读取最新正式版；附件摘要来自 Release API 的 `digest` 字段 |
| AtomGit | `web-api.atomgit.com/api/v2/projects/.../releases` | 读取公开仓库的 Release 列表，忽略预发布并挑选版本号最高的正式版；附件取 `assets.links`，摘要取 `sha256`；其 `size` 字段是取整后的 KB，不用作字节长度，精确长度取下载响应的 Content-Length |

AtomGit 走网页端使用的 v2 接口，是因为 `api.atomgit.com/api/v5` 的匿名请求会被归到共享机器人账号，实测触发过 429 限流。两个接口都只读公开发行版元数据；若平台调整接口或返回字段，更新会报「格式异常」并保留手动打开发行版页面的入口。

## 自动判定

`UpdateRegionResolver` 对语言/地区、时区和网络观察一起计分，默认阈值 3.0，达到阈值选 AtomGit，否则选 GitHub：

| 信号 | 计分 |
| --- | --- |
| 系统首选语言为中文（`zh*`） | +1.0 |
| 系统地区为中国大陆（`CN`）；否则显式简体中文脚本 `Hans` | +1.5；否则 +0.75 |
| 时区名称匹配中国常用时区（`Asia/Shanghai`、`Asia/Chongqing`、`Asia/Harbin`、`Asia/Urumqi`、`China Standard Time`、`中国标准时间` 等） | +3.0 |
| 仅 UTC 偏移为 +8、时区名称无法确认 | +0.75 |
| 两个源都可达，AtomGit 比 GitHub 快 300 ms 以上；反向同理 | +1.0 / -1.0 |

网络可达性优先级最高：只有一方可达时直接选可达的一方，不再看语言得分。自动模式会并发请求两个源，延迟差不足 300 ms 视为接近。首选源请求失败或暂无正式版时，若另一个源有正式版则自动回退并在更新页说明原因；手动指定更新源时不回退。

设备信号来自系统首选语言列表、`DateTime` 时区信息，以及 Android 原生提供的 `Build.SUPPORTED_ABIS` 与 IANA 时区 id。判定只是更新下载路由的启发式，不用于账号、内容或统计；用户可以在更新页把偏好固定为「优先 AtomGit」或「优先 GitHub」。

## 版本与发行包

- 只接受 `v主版本.次版本.修订号` 形式的正式版；预发布不推送给稳定版用户。版本按数字比较，构建元数据不参与比较。
- 按运行平台匹配附件后缀：Android 依次匹配当前设备 ABI（arm64-v8a / armeabi-v7a / x86_64），没有精确匹配时回退 universal；Windows 匹配 `-windows-x64.zip`，Linux 匹配 `-linux-x64.tar.gz`，macOS 匹配 `-macos.zip`，iOS 匹配 `-ios-unsigned.ipa`。
- 正式版 Android 只要发现新版本且匹配到 APK，就可以在应用内下载并交给系统安装程序。Windows、Linux、macOS、iOS 当前只打开发行版页面；iOS 安装包未签名，桌面端不自动替换正在运行的程序。
- 调试构建可手动检查版本，但不自动下载/覆盖安装：Android 调试包的包名和签名与正式包不同，自动安装会变成并存的两个应用。调试构建启动时也不自动联网检查。

## 下载与安装安全

- 只下载发行版 API 返回的 HTTPS 附件地址；下载到应用临时目录的 `updates/`，先写 `.part` 文件。
- 校验下载响应声明的字节长度；平台提供 SHA-256 时逐块计算并比对（GitHub 的 `digest`、AtomGit 的 `sha256`），失败时删除临时文件并拒绝安装。
- Android 原生桥接只接受 `cache/updates/` 下的 `.apk`，通过 `FileProvider` 临时授予系统安装程序读取权限；安装确认始终由 Android 系统完成，应用不做静默安装。
- 首次需要「安装未知应用」权限时，原生侧打开当前应用的授权页，返回应用后点「继续安装」。正式包之间能否覆盖升级最终由 Android 的包名与签名校验决定。

## 设置与持久化

`AppSettings` 新增 `autoCheckUpdates`（默认 `true`）和 `updateSource`（默认 `auto`，可为 `atomgit` / `github`）。旧保险库缺少这两个字段时使用默认值，备份/迁移会带走偏好，不包含任何更新下载内容。

## 发布

更新检查依赖两个平台的 Release 都已发布。发版时打 `v*` 标签并同时推送到 GitHub 与 AtomGit；GitHub Actions 的 `release` 任务创建 GitHub Release 后，`atomgit-release` 任务使用 `ATOMGIT_TOKEN` 在 AtomGit 创建同名发行版并上传全部发行附件。若 AtomGit 尚无可用 Release，中文用户检查更新会自动回退到 GitHub 并在更新页说明。

**测试预发布**：tag 带预发布后缀（例如 `v5.2.0-pre.4`）时，发布流水线将 GitHub Release 与 AtomGit 发行版都标为预发布，并同样产出 HarmonyOS arm64 未签名 HAP、Android/iOS/Windows/Linux/macOS 附件。自动更新不会读取这些版本：GitHub 只取 `/releases/latest` 的正式版，AtomGit 解析时跳过 `isPrerelease`/`prerelease` 条目；稳定版用户只会看到正式版。预发布安装包仅用于从发行版页面手动下载测试。

## 验证边界

自动化测试 `test/update_test.dart` 使用模拟 HTTP 响应和临时目录，覆盖版本比较、ABI 选包、综合判定、两源解析、回退、下载摘要/大小校验与安装触发状态机。Android 系统安装界面、真实网络环境判定和 AtomGit 生产线附件同步仍需在正式构建/真机上验收。