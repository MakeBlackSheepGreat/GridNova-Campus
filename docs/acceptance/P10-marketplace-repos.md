# 西南科技大学校本插件市场仓库与商店入口（2026-12-22）

## 已实际创建的公开仓库

- GitHub：https://github.com/MakeBlackSheepGreat/GridNova-Campus-SWUST-Plugins
- AtomGit：https://atomgit.com/MakeBlackSheepGreat/GridNova-Campus-SWUST-Plugins
- 两仓同一 main 历史；包含 catalog.json、SPEC.md、MIGRATION.md、README.md、.gitattributes 与首个签名插件。GitHub raw 与 AtomGit API raw 均已实际取回验证。

## 首个校本插件

- 名称：西南科技大学校园入口索引；id cn.swust.campus-index；功能类型 page，所属 campus；版本 0.1.0。
- 简介：校内常用教学与校园服务入口的离线说明，不登录、不读取校内数据。
- 安装包 plugin.gnplugin：1775 字节，SHA-256 ef67b6feb8f36e648c300772d0447d06457601c3dd289cfb2836dc3cc333d41f；Ed25519 发布者 ed25519:c152c23e418c28d8；许可证 MIT。GitHub raw 与 AtomGit raw 实测字节/摘要一致。
- 权限 []；不采集账号、Cookie、课程/成绩、位置、行为；只包含静态说明与一个声明式提示。新签发私钥保存在用户目录 ~/.gridnova/publisher/swust-market，未入仓、未输出到文档。
- 市场 catalog 规范记录名称、简介、功能、大小、摘要、签名、发布者、功能类型/所属、权限与隐私。应用商店页可拉取 GitHub 优先/AtomGit 回退索引并展示这些信息。

## 必须明确的未完成项

- “西南科技大学相关的所有插件”目前没有全部外置：主应用中的新教务抓取、旧教务、实验教务、aTrust/校园网入口行为、校历规则等仍是宿主旧业务。MIGRATION.md 登记迁移清单，未伪装成可安装插件。本仓库当前只有 1 个真实的静态入口说明插件。
- 应用商店只是一个新页面，尚未重新构建安装到模拟器；安装按钮明确禁用，真实下载→验签→用户确认→PluginMarketplace 安装→运行时加载尚未端到端接线。因此当前可获取元数据与制品，尚不能从商店一键安装。
- 现有 P1 外部运行时也未接入正式应用 UI，首个包的静态说明页无法在旧应用里实际显示。P10 仍 active，不是全部校本外挂完成。


## 多发现仓库与自动检查策略（2026-12-22 增补）

- 新增 lib/plugins/marketplace/marketplace_discovery.dart：官方 GitHub/AtomGit 两个发现源默认启用；用户可新增最多20个 catalog.json HTTPS 地址，仅允许 raw.githubusercontent.com 或 api.atomgit.com、无凭据/片段，名称1..40字符，URL 去重；可逐源启停/移除（至少保留一个）。
- 设置保险库 AppSettings 新增增量字段 pluginMarketConfig，缺省 '{}'，旧库/旧设置读取自动回退官方双源、每日1440分钟、立即到期。PluginMarketplaceConfig 持久化仓库列表、自动检查开关、间隔（6/12/24/72小时或7天）与上次检查时间。
- 商店页：展示并管理发现仓库；从所有启用仓库合并读取 catalog（按 id@version 去重，失败源不影响其他源）；打开商店时若开启自动检查且距上次成功检查已超过间隔则自动检查；下拉/重试执行手动检查并更新上次检查时间。保存通过 AppState.updatePluginMarketConfig 写保险库。
- 限制：自动检查是打开插件商店时的到期触发，未实现系统后台定时任务/WorkManager、应用启动静默检查或推送通知；安装按钮仍禁用；新页面尚未重建真机 HAP。marketplace_discovery/旧保险库兼容/管理页相关定向测试通过。


## 默认核心真机核对（2026-12-22 09:19–09:21）

- debug HAP 重构建并保留数据安装到127.0.0.1:5555：Hvigor约17s，161,705,635字节后清理市场入口学校品牌重建成功。实机主界面截图 build/verification/gridnova_r56_core_home.jpeg：展开屏侧栏仅“课表/设置”，旧合成课程 UpgradeCompatTest 保留。
- 初版设置截图发现插件商店副标题仍出现具体学校名称，已改为“浏览可选第三方插件 · 功能、权限与隐私声明”。最终 build/verification/gridnova_r56_core_clean_settings.jpeg：插件商店/管理、外观交互、课表与通知（仅提醒）可见；无账号与同步、无培养方案、无AI/MCP入口、入口无学校品牌字样。
- 仅核对默认界面；lib底层校本源码仍在，第三方动态装载与打包未完成。

## 2026-12-22 后续调整：用户端只展示 AtomGit 单源

- 发布仍以 GitHub 仓库为主、同步到 AtomGit；应用内插件商店只默认展示 `official-atomgit` 一个官方社区源，不再把 GitHub 镜像源列为第二个发现仓库。
- `PluginMarketplaceConfig.decode` 对旧版保存的 `official-github` + `official-atomgit` 双源配置自动收敛为单个 `official-atomgit`（显示名统一为「官方社区源（AtomGit）」，保留原启停状态），自定义来源保留；缺失配置时回退到该单源。
- 本段取代上方“官方 GitHub/AtomGit 两个发现源默认启用”的旧行为描述，其他历史记录保持原样。
