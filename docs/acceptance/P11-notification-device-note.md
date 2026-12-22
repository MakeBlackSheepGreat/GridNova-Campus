# P11 调试包重建与模拟器恢复记录（2026-12-22）

- 状态：全量测试 622/622 通过；**模拟器当前离线，最新修复包尚未在设备安装复验**。P11 保持 pending，整体目标 active。

## 最新构建

- 通知页 `_Card` 修复后执行 `flutter build hap --debug --no-pub --no-codesign --target-platform ohos-x64` 成功：Hvigor 约 21.1s，`build/ohos/hap/entry-default-unsigned.hap` 162,300,083 字节，写入时间 2026-12-22 05:42:31。最新全量测试 622/622、退出码 0。
- 未安装此最新 HAP：安装前模拟器已离线。模拟器数据盘与应用此前保留数据安装的旧调试包仍在实例目录，但需要重新启动设备才能验证。

## 误触与恢复尝试

1. 在尝试查看 DevEco 模拟器窗口工具栏的更多菜单时，桌面坐标点击误触电源按钮，原 Emulator 进程退出、`hdc` 从 Connected 变为 Offline。误触已在会话中立即告知用户；未卸载应用、未清数据、未删除虚拟磁盘。
2. 按原实例参数直接重启新 Emulator 进程：QEMU 能开始启动，但约 30 秒后被 crash service 结束。实例日志显示 `[TraceTool] Trace pipe is not prepared` 与 `KillEmulator`，直接命令行启动缺少 DevEco 持有的 trace 通道。
3. 使用 harmony-next 技能 `hvd_manager.py launch` 带 trace 通道启动：该脚本在该 Windows Python 上使用 `socket.AF_UNIX` 抛 `AttributeError`，未能运行。未修改技能脚本或系统 Python。
4. 尝试通过 CUA 选择 DevEco Studio 以从 IDE 设备管理器恢复；应用访问请求超时，未获授权，按工具要求不再重试该应用。DevEco Studio 桌面窗口未被改动。

## 当前需要

- 模拟器需由用户在 DevEco Studio 的设备管理器中重新启动（或给出可用的 Windows trace pipe 启动方式）。设备上线后应使用 `hdc install -r` 安装最新 HAP，再实测通知页滚动、展开预览与普通页面的点击反馈；外屏紧凑/双折形态仍未验证。
- 本轮没有将 622/622 测试全绿或 HAP 构建成功表述为 P11 完成。全量测试记录见 [回归基线修复](P11-test-baseline-fixes.md)，既有展开大屏证据仍保留在 [展开大屏实测](P11-expanded-baseline.md)。

## 追加恢复尝试：Windows 命名管道（2026-12-22 05:50）

- 在 `build/` 创建仅用于诊断的临时 Node 脚本，监听 `\\.\pipe\gridnova-p11-restore`；按技能 `build_emulator_command` 给出的正式 CLI 参数启动：`Emulator.exe -hvd "Mate XT2" -path <deployed> -t gridnova-p11-restore -imageRoot <Sdk> -hdcport 10100`。
- 命名管道实际收到两次连接（317、362 字节），说明 trace 握手可以建立；Emulator 进程保持约 22 秒后，crash service 上报 `EMULATOR_SNAPSHOT_BOOT_FAILED`（API 26.0.1 / HarmonyOS 7.0.0.130 / triplefold / x86_64），随后自动结束。没有执行清数据、恢复出厂、删除虚拟磁盘或禁用快照等破坏性操作。
- 临时 Node 管道任务已请求取消；设备仍 Offline。下一步需要用户从 DevEco Studio 设备管理器启动，或修复/清理该模拟器快照（由用户决定是否可重置模拟器）。最新 HAP 仍未安装。

## 已恢复并完成通知页实机复验（2026-12-22 06:01–06:03）

- 用户自行从 DevEco Studio 重新启动 Mate XT2；新实例的 HDC 监听端口为 **5555**。
- `hdc tconn 127.0.0.1:5555` 连接成功，`bootevent.boot.completed=true`。
- 使用 `hdc -t 127.0.0.1:5555 install -r build/ohos/hap/entry-default-unsigned.hap` 成功保留数据覆盖安装包含通知修复的最新包（162,300,083 字节），再启动 EntryAbility 成功。冷启动首次截图为初始化进度环，等待后进入空课表页。
- 在展开大屏上按实际布局点击设置→滚动→提醒，实际进入通知页。页面上半部通知权限/提醒开关正常绘制；继续上滑看到“提醒预览”“系统排程状态（Android 排程状态暂不可用，点刷新重试）”等卡片。
- 点击“提醒预览”展开后可见“暂无待提醒事项”，卡片背景/边框正常，未出现此前 ListTile/DecoratedBox ink 断言或闪退；再次点击可折叠恢复。证据保存在本地忽略目录：
  - `build/verification/gridnova_latest_notification.jpeg`（通知页上半部）
  - `gridnova_latest_notification_scrolled.jpeg`（滚动到提醒预览/系统排程状态）
  - `gridnova_latest_notification_expanded.jpeg`（展开空提醒预览）
  - `gridnova_latest_notification_collapsed.jpeg`（折叠后）
- 未点击通知权限授权、测试通知、重新排程或修改任何开关；仅做设置导航、滚动与展开/折叠。模拟器现保持在线，不清理应用数据。
