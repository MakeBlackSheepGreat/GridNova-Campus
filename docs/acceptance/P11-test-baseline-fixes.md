# P11 回归基线：四条既有失败清零，全量 622/622 通过

- 日期：2026-12-22。状态：**P11 仍未完成**（仅回归基线取得进展）；整体目标 active，未创建提交。
- 全量命令：`flutter test --no-pub --reporter expanded --timeout 30s`
- 实测结果：**622/622 全部通过，退出码 0**；`build/final_green_full_test.log`、`build/final_green_full_test.exit` 位于本地忽略目录。此前 P5/P8/P9 记录中的 618/622、612/616 等为各检查点历史结果，以本次修复后全量结果为准。

## 修复内容

### 1. 欢迎页旧断言（app_test 三条）

- 当前 `lib/ui/welcome_page.dart` 已按精简欢迎页实现：标题“欢迎使用格新校园”，两条说明“无需登录也能用”“数据只存本机”，提供“开始使用”与“从备份恢复”，不再要求滚动阅读旧长文。旧测试仍断言不存在的“开始前请读完这份说明，它关系到你的数据安全”“不需要密码”“这是什么”，属于过时断言。
- `test/app_test.dart` 更新为验证当前欢迎页标题、核心说明、无学校专属字样、开始/恢复按钮可用；“创建保险库”用例验证当前空课表标题“自定义课表”与包含“还没有课程。”的空态说明；横屏用例选取当前入口“添加自定义课程”，仍断言操作入口底部高于底栏顶部。

### 2. 通知页真实产品缺陷（1 条）

- `lib/ui/notification_page.dart` 的 `_Card` 原使用带背景/边框 `Container` 包住包含 `ListTile` 与 `ExpansionTile` 的列，Flutter 断言背景装饰会遮住 ListTile/ink splash，展开与收起连续触发异常。
- 改为 `Material(color: surfaceContainer, shape: RoundedRectangleBorder(radius 14, side: outline), clipBehavior: Clip.antiAlias)` 承载，保留圆角背景与边框，同时让点击反馈绘制在正确的 Material 上。这是对实际界面反馈问题的修复，未放宽或跳过测试。

## 验证

- `flutter test --no-pub test/app_test.dart test/notification_page_status_test.dart`：全部通过。
- 全量 Flutter：**622/622 通过**。
- `flutter analyze --no-pub lib/ui/notification_page.dart test/app_test.dart test/notification_page_status_test.dart`：无问题；相关文件已格式化。
- 调试模拟器导航与截图基线仍见 [展开大屏实测](P11-expanded-baseline.md)。通知修复后增量 HAP 已构建成功（Hvigor 21.1s，162,300,083 字节）。用户经 DevEco 恢复模拟器后已保留数据安装最新包并完成真机复验：通知页滚动、展开“提醒预览”显示“暂无待提醒事项”、折叠均正常，详见 [重建与恢复记录](P11-notification-device-note.md)。外屏/半折等形态仍未验证。

## 全量静态分析告警清零：重排回调迁移（2026-12-22）

- `lib/ui/campus_hub_page.dart` 的 `ReorderableListView.builder` 原用已弃用 `onReorder`，并手工在 `newIndex > oldIndex` 时减一。当前 Flutter 要求 `onReorderItem`，该回调已按移除旧项后的目标索引调整，继续手工减一会造成向下拖动错位。
- 迁移为 `onReorderItem` 并抽出 `reorderCampusEntryIds(source,oldIndex,newIndex)`：校验边界、移除旧项后按已调整索引插入，不重复扣减。`test/campus_hub_reorder_test.dart` 覆盖向下、向上、原地三种情况并确认输入列表未被修改，**1/1 通过**。
- `flutter analyze --no-pub` 全项目：**No issues found**；原先唯一的 `campus_hub_page.dart:216 deprecated_member_use` 已清零。全量测试结果见本轮汇总。

## Release AOT 未签名构建基线（2026-12-22 07:34）

- 执行 flutter build hap --release --no-pub --no-codesign --target-platform ohos-x64：Hvigor assembleHap 成功，耗时 61.0s，输出 build/ohos/hap/entry-default-unsigned.hap 43,839,943 字节（约41.8MB）。日志 build/r42_release.log、退出标记 build/r42_release.exit。
- 这是未签名 release 编译产物，没有安装到模拟器，也没有对外发布；设备仍运行此前保留数据安装的 debug 包。未签名产物不能视为可发布包，正式签名、签名身份、安装升级、release 远程调试端口关闭探测、权限/隐私/许可证审计和真实外屏/半折验收均未执行。
- 该产物覆盖了同路径先前 debug HAP；如需再安装调试包应重新执行 debug 构建。源码与设备现有安装不受影响。

## Release AOT 实机运行与升级数据验证（2026-12-22 07:36）

- 将 43,839,943 字节未签名 release AOT HAP 通过 hdc install -r 保留数据安装到 127.0.0.1:5555，安装成功；aa start EntryAbility 成功。等待6秒后实机截图 build/verification/gridnova_r43_release_runtime.jpeg：应用直接进入课表主界面，显示2026–2027学年第一学期第17周及合成课程 UpgradeCompatTest（周一第1-2节），无 debug 加载环、白屏或崩溃。
- 证明当前 release AOT 产物能在该模拟器实际启动，并可从 debug 包保留数据升级读取同一保险库。模拟器当前安装的是未签名 release 编译产物；这不代表可对外分发，签名/签名身份/应用市场安装/其他真机仍未验证。
- 未执行：release 远程调试端口关闭的进程/端口级验证、正式签名包安装、权限/隐私/许可证审计、外屏紧凑/半折/旋转。P11 仍未完成。

## Release AOT 调试端口关闭只读探测（2026-12-22 07:36）

- 设备当前运行未签名 release AOT 包，`ps -ef` 显示应用进程 PID 2879、UID 20020065。`hdc fport ls` 为空。
- 只读检查 `/proc/2879/net/tcp` 与 `tcp6`，过滤该应用 UID 20020065：仅看到两条状态 `08`（CLOSE_WAIT）的出站连接（对端端口 443），没有状态 `0A`（LISTEN）的套接字；系统 `netstat -ltnp` 中监听项也均不能归属该 UID（PID 列 -）。未发现 debug 包常见的应用侧 VM Service/调试 TCP 监听。
- 限制：`/proc/2879/fd` 对该 shell 返回 Permission denied，无法做 fd→inode 一对一核对；结果来自进程 UID 与内核 TCP 表只读过滤。它支持当前未签名 release AOT 包未开放应用监听端口，但不等于对正式签名包的发布审计，也尚未检查 UDP/其他系统调试通道。正式签名包安装后需重复端口探测并完成权限/隐私/许可证审计。
