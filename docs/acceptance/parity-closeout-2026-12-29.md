# 5.1.1 对齐收尾（2026-12-29）

> 范围：`docs/plans/SWUST_V511_PARITY_MATRIX.md` 的 352 条基准条目。
> 方法：逐条重锚证据（真实代码 / 合成测试 / Android user12 设备），发现真缺口就补宿主能力或制品声明，补不了就明确判为「只能真网验」或「设计取舍」并写明依据。

## 1. 收官状态

| 项 | 值 |
| --- | --- |
| 条目总数 | 352 |
| 已具备 | **332** |
| 部分 | **20** = 2 条只能真网验 + 18 条设计取舍 |
| 缺失 | 0 |

**可离线验证的缺口已全部关闭**；余下 20 条的性质见第 3、4 节。

## 2. 本轮系列实际改了哪些东西

### 宿主能力（协议 1.31.0 → 1.38.0）

| 版本 | 能力 |
| --- | --- |
| 1.32.0 | `button`/`actionRow.tooltip`、`dialog.icon/iconTone`、`request.maxBytes/followRedirects`、页面级与源级 `needsLoginAction`、快照 `schoolCalendar/schoolHolidays` |
| 1.33.0 | `assert.onFail: continue` + `saveOkAs`、`captcha.whenVar`、`dialog.triggerIcon`、`icon.size` 上限 48、图标 `checkCircleFilled` |
| 1.34.0 | `repeat` 循环算子、`request.onHttpError/saveBodyAs/candidates` |
| 1.35.0 | `tag.radius`/`tap.radius` 按声明渲染、新增 `collapsible.radius`（声明即渲染） |
| 1.36.0 | `session_renew_captcha`（当前稳定返回 `SESSION_RENEW_UNSUPPORTED`）、`manage.failureText` |
| 1.37.0 | `formSheet.fields[].action` 字段内联动作、`runFlow` 实时进度接面板、`segmented.pullRefreshActions` + 静默跳过、`group_courses`、上下文 `pullToRefresh` |
| 1.38.0 | `panel.borderAlpha`、`pdf_text`/`parse_table` 步骤级 `onFail: continue`、`normalize_text` |

### 宿主功能修复（非新增能力）

- **课表按学期分档写回**：写回负载支持 `semesterId`，去重键与索引按学期分桶，修掉 `CourseSession.signature` 不含学期导致的「历史学期覆盖当前学期」；旧库空学期只读归一。
- **流程输出可为 null**：`credit_summary` 在无培养方案时故意输出 null，此前会让空保险库下的成绩/学分页整页 onLoad 失败。
- **onLoad 失败可见**：常驻横幅 + 重试，取代一闪而过的 snackbar（正是这处让 0.1.98 的校历回归被一眼定位）。
- **快照档案兜底**：注册表为空时可用已安装清单的 profile，消除「装完要重启才生效」。
- **声明即渲染**：`tag`/`tap`/`collapsible` 圆角此前解析了但渲染写死 G20，现已按声明值渲染（钳 G20 上限）——这是小标签长期显示成药丸的真因。

### 插件（`cn.swust.campus-v2` 0.1.95 → 0.1.106）

12 个版本逐版推进：数据项级同步与部分成功 → UI 全站对齐 → 档案/条件执行/候选链/循环/表单内联/进度/分段下拉/边框透明度/解析降级/文本归一。每版都有 `build --check` 幂等复现 + `verify_v2_0_1_*_parity.dart` 验证器 + `validate_repo` + `validate_v2_chain`。

> 发布签名仍待发布者：私钥不在本机，0.1.96 起均只有源码目录；设备验收用 QA 钥（`ed25519:759620ace4be14e0`）签名，**非发布签名**，`catalog.json` 未登记新版本。

## 3. 只能真网验（2 条）

| 条目 | 唯一观察点 |
| --- | --- |
| `S-08` | 真实 `xsxyqk_cxXsxyqkIndex.html` 响应体里是否自带那三张课程明细表（有则页内直解成立，无则需补 POST） |
| `S-09` | 同上，`SFJHKC` 字段是否存在；表列路径已取到首选源，「四级兜底」本身不构成缺口 |

仓内无脱敏录制夹具，合成夹具只能验证代码路径、不能验证真实页形态——这两条按约定不计入离线通过条件。

## 4. 设计取舍（18 条，逐条依据见矩阵状态列）

分组摘要：

- **凭据边界**：`A-13`（`session_renew_captcha` 故意不接受插件传入账号口令）、`A-27`/`A-34`（会话所有权在宿主，不发 CAS GET 注销、不持 CookieJar）。
- **等价实现**：`A-39`（三条 service URL 内联在各 flow，集中常量表会成为第二处真相）、`A-42`（确定性 UA 轮换）、`A-44`（档案可选字段全仓无消费方）、`A-16`/`A-17`（主题语义色与 maxLines 取舍）、`C-40`（方案头卡只读投影，不加第三个模型）、`C-45`/`C-08`（失败兜底与提示条 token）。
- **死代码/无调用方**：`S-52`（基线 `lib/net/rsa.dart` 在 v5.1.1 无任何调用方）、`S-47`（`HttpResult` 形状由 `assert`+`extract` 达成）。
- **统一规格**：`S-58`（弹窗标题统一 18px）、`S-27`（学期元数据模型无「小学学期」角色）、`S-41`（UA 轮换在制品侧）。

## 5. 复现方式

```pwsh
# 宿主质量门
flutter analyze --no-pub lib test tool
flutter test --no-pub
dart format --output=none --set-exit-if-changed lib test tool

# 插件制品门（在 third_party/swust_plugins_repo 下）
python tools/build_v2_0_1_106.py --check
python tools/validate_repo.py
python tools/validate_v2_chain.py --from 0.1.105 --to 0.1.106
flutter test --no-pub third_party/swust_plugins_repo/tools/verify_v2_0_1_106_parity.dart
dart run tool/plugin_sdk.dart validate third_party/swust_plugins_repo/plugins-v2/cn.swust.campus-v2/0.1.106
```

设备：AVD `gridnova_api36` / user12 隔离档，`install -r` 保留数据；设备证据截图在 `build/ui-audit/`（不进版本控制）。
