# P5/P10 垂直切片验收：插件商店真实安装与管理（2026-12-22）

- 状态：本切片完成；P5、P10 阶段仍未结项。
- 范围：从已启用的 GitHub/AtomGit 发现仓库目录下载制品，校验摘要、发布者指纹与 Ed25519 签名，用户确认发布者与权限后持久安装；应用内查看已安装第三方插件并启停、卸载（回滚按钮在有上一版本时出现）。
- 不包含：第三方插件声明式页面正式运行入口、生产更新差异 UI、权限升级重新确认 UI、失败中断恢复、P6–P9 新功能。

## 代码与行为

- `lib/plugins/marketplace/plugin_store_service.dart`：宿主安装服务。解析目录 `repositories[].rawBase/refQuery` 与条目相对 `paths`；只按目录根声明的镜像拉取，依次校验制品大小、SHA-256、包身份、目录 keyId、publisher.json 公钥指纹与 Ed25519 签名；全失败返回原因。信任发布者持久化到应用私有目录 `plugin_store/trusted_publishers.json`，市场数据在 `plugin_store/marketplace/`。
- `lib/plugins/marketplace/plugin_marketplace.dart`：新增按 id 排序的异步 `list()`，复用既有队列避免绕过加载。
- `lib/ui/state/app_state.dart`：懒加载并关闭 `PluginStoreService`。
- `lib/ui/plugin_store_page.dart`：合并目录时保留来源信息；安装/更新按钮先下载验签，再弹确认显示已验发布者指纹、权限、SHA-256 与来源；取消不写信任、不安装；成功后显示已安装版本/启停状态。
- `lib/ui/plugin_manager_page.dart`：内置插件下方展示第三方插件 id、版本、启停状态与来源；可切换启用、执行回滚（有上一版本时）、保留数据卸载或清除数据并卸载。
- `analysis_options.yaml`：主干分析排除已撤出的 `third_party/**`；`test/plugin_navigation_migration_test.dart` 移除未使用导入。

## 自动化验证

- `flutter analyze --no-pub`：**No issues found!**（退出码 0）。
- `flutter test --no-pub`：**651/651 通过，退出码 0**。
- 新增 `test/plugin_store_service_test.dart`（4 条）：本地回环来源的下载验签、用户未批准不安装不写信任、重启后信任与安装保留、停用/启用、默认卸载保留数据与清除数据卸载；篡改制品/错误公钥/换签名均在写入前拒绝；首个镜像 404 时回退第二镜像，合成 v0.1.0→v0.2.0 更新再回滚到 0.1.0；拒绝绝对路径和点段遍历。
- 新增 `test/plugin_store_ui_test.dart`（2 条）：商店点击安装后弹出确认，核对首次信任提示与指纹，取消不写信任；确认后显示已安装；插件管理页展示第三方插件并停用、保留数据卸载。

## 鸿蒙模拟器实机验证

- 环境：`hdc list targets` → `127.0.0.1:5555`（emulator）。产物 `build/ohos/hap/entry-default-unsigned.hap`，161,816,243 字节，debug 未签名；`hdc -t 127.0.0.1:5555 install -r` 保留数据安装并启动。原有合成课程 `UpgradeCompatTest` 在升级和重启后保留。
- 10:05–10:09 通过官方 GitHub 发现源（`raw.githubusercontent.com/MakeBlackSheepGreat/GridNova-Campus-SWUST-Plugins/main/catalog.json`）显示 `西南科技大学校园入口索引` v0.1.0，权限无，发布者 `ed25519:c152c23e418c28d8`。
- 点击安装后真实下载并验证成功，确认弹窗显示版本/来源、发布者指纹、首次信任提示、权限、SHA-256 `ef67b6feb8f36e648c300772d0447d06457601c3dd289cfb2836dc3cc333d41f`；点击“信任并安装”后商店显示“已安装 0.1.0 · 已启用”。
- 插件管理页显示“第三方插件 · 1”、`cn.swust.campus-index`、来源 GitHub；切换停用后显示“已停用”。`aa force-stop` 后重新启动并进入插件管理，仍显示“已停用”（停用状态持久化），合成课程仍在。
- 重新启用后点击卸载，弹窗提供取消/保留数据卸载/清除数据并卸载；选择“保留数据卸载”后显示“第三方插件 · 0”和“尚未安装第三方插件”。
- 返回商店重新点击安装，确认弹窗显示“该发布者已被你信任”，确认后重新安装成功并显示“已安装 0.1.0 · 已启用”。
- 本地证据（忽略目录，不入库）：`build/verification/gn_main.png`、`gn_install_dialog.png`、`gn_installed.png`、`gn_manager_thirdparty.png`、`gn_manager_disabled_restart.png`、`gn_uninstall_dialog.png`、`gn_uninstalled.png`、`gn_store_final.png` 及对应布局树 JSON。

## 未在本切片验证 / 后续

- 实机仅走官方 GitHub 源；AtomGit 制品镜像未在实机单独走通（镜像回退与签名/摘要逻辑由合成本地回环测试覆盖）。
- 实机官方仓库当前只有一个版本，真实更新→回滚未在设备上演示；服务层更新/回滚用合成 v0.1.0/v0.2.0 已测。
- 安装后尚无正式 UI 运行声明式插件页面（`DeclarativePage` 与运行时已存在，宿主提示/授权接线未完成），因此本次用户可见收益止于可信安装、管理、数据边界。
- 数据保留仅核对市场行为与测试夹具，未在模拟器沙箱内读取插件私有文件；清除数据并卸载的实机点击路径未走（由单元测试覆盖 purgeData）。
- 未创建 git 提交或推送；工作区仍保留此前未提交改动与本次改动。
