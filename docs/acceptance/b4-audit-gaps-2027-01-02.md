# B4 审计剩余缺口复核（2027-01-02，插件 0.5.20 / 宿主 1.41.0）

来源：[SWUST_V511_PARITY_PLAN.md](../plans/SWUST_V511_PARITY_PLAN.md) 第 29 节列出的两项「仍未处理」。

## 1. 实验教务 4 学年全盖当前学期 — 已修（有测试守住）

**流程证据**（`0.5.20/flows.json` 的 `syncAexpFull`，112 步）：

| 步骤 | 作用 |
| --- | --- |
| `s23Year0` … `s23Year3` + `s23Years:set` | 从页面里取 4 个学年的入口，组装成学年数组 |
| `s23FetchYears:repeat` | 按学年逐个抓取（每行带学年/学期标签） |
| `s23RowsCurrentTerm:filter_list` | 只保留当前学期的行，避免 4 个学年混进课表与成绩 |

**测试证据**：`test/swust_plugin_flow_integrity_test.dart` 的「实验教务全量给行打学期标签并按当前学期过滤」断言，本轮把它指向 `0.5.20` 后实跑通过（该文件 7/7）。

## 2. `session_renew_captcha` 空承诺 — 判定为「设计上不可用」，不构成空承诺

| 检查 | 结果 |
| --- | --- |
| 插件是否调用 | `0.5.20` 全量 grep：**0 命中**（没有任何流程把续期当作可用能力） |
| 宿主行为 | `host_broker.dart` 稳定返回 `SESSION_RENEW_UNSUPPORTED`（缺少可重放凭据，属 P7 安全存储前置） |
| 文档 | `docs/PLUGIN_SDK.md` 的「仅验证码续期」条目已写明「宿主侧通道已就绪，但当前没有可重放的登录凭据…调用会稳定返回 `SESSION_RENEW_UNSUPPORTED`」 |

结论：通道保留给未来凭据落盘后的实现，文档与行为一致，**不改**；等 P7 完成后重新评估。

## 3. 本轮质量门

- `flutter test --no-pub test/swust_plugin_flow_integrity_test.dart` → **7/7 通过**（对 0.5.20 实跑）
- `flutter analyze --no-pub lib test` → 无问题
