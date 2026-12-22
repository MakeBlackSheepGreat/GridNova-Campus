# 真机升级保数据回归：旧调试包添加合成课程 → 新调试包保留

- 日期：2026-12-22 06:28–06:31；设备：用户在 DevEco 重新启动的 Mate XT2，HDC `127.0.0.1:5555`，展开大屏 3184×2232。仅使用合成测试数据，不涉及真实账号。
- 升级前包：此前已安装的调试 HAP 162,300,083 字节（含通知页 Material 修复）。在空课表页点击“添加自定义课程”，输入合成课程名 **UpgradeCompatTest**，保持默认周一第 1–2 节、1–20 周，点击“添加”；页面实际显示课程块与“已添加自定义课程”提示。证据：`build/verification/gridnova_compat_before_upgrade_course.jpeg`。
- 新包：重新执行 `flutter build hap --debug --no-pub --no-codesign --target-platform ohos-x64`，Hvigor 21.4s，成功生成 162,312,243 字节的调试 HAP（包含通知修复之后的 PTC/源码传输/综合页重排迁移等当前工作区代码）。
- 升级方式：`hdc -t 127.0.0.1:5555 install -r build/ohos/hap/entry-default-unsigned.hap` 成功；未卸载、未清应用数据、未删除设备密钥。启动 EntryAbility 后等待初始化，截图仍显示周一 08:00–09:40 的 **UpgradeCompatTest** 课程块，所在 2026–2027 学年第一学期/第 17 周与升级前一致。证据：`build/verification/gridnova_compat_after_upgrade_course.jpeg`。
- 结论：本次从旧调试包到当前新调试包的真实保留数据覆盖安装未丢失合成课程，支持保险库密文同钥读取；离线旧版 v1 夹具回归另见 [回归基线](P11-test-baseline-fixes.md)。该测试不覆盖正式签名包、跨版本回退降级、所有设备/所有字段，也不替代最终发布审计。
- 当前模拟器课表中保留一条合成课程 UpgradeCompatTest，后续 P11 其他空态截图前应知悉或清理该合成数据。本轮未修改任何凭据、通知权限或真实校务数据。
