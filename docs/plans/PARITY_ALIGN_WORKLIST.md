# v5.1.1 全量对齐工作单（2027-01-01 生成）

范围：矩阵 352 条中评级为「部分」的 **20** 条；其余 316 条按行首词已是「已具备」（其中 243 条证据引用 0.1.x 制品，按现行 0.4.1 需重新取证）。

## 分类统计

| 类型 | 条数 |
| --- | ---: |
| UI 偏差（改视图或组件） | 7 |
| 其他（逐条判断） | 6 |
| 内部形态差异（需judge是否可改判） | 6 |
| 缺设备证据（上机取证即可） | 1 |

## 逐条清单

| 编号 | 条目 | 处置类型 |
| --- | --- | --- |
| C-08 | 数据过期提示：分组键为「未安排」且课程数>30 时显示提示条、「同步」按钮；文案「有 N | UI 偏差（改视图或组件） |
| C-40 | `DegreeCoursePlan` 字段与序列化：major/college/vers | 其他（逐条判断） |
| C-45 | 培养方案 PDF 获取前置与候选发现：缺专业 issue「未获取到学籍专业，请重新全量同 | UI 偏差（改视图或组件） |
| A-13 | 同步执行：全量→`SyncScope.full`、轻量→`SyncScope.weekl | 其他（逐条判断） |
| A-16 | 数据源卡外观与开关：已启用 accent 边框；类型图标/颜色 jwglxt 蓝 `sc | 内部形态差异（需judge是否可改判） |
| A-17 | 数据源卡进度与错误：同步中显示进度条+progress.message；否则有 last | 内部形态差异（需judge是否可改判） |
| A-27 | `CasConfig` 常量：origin `http://cas.swust.edu. | 内部形态差异（需judge是否可改判） |
| A-31 | `loginWithSms`：校验失败文案「手机号格式不正确」「请输入短信动态码」；进度 | UI 偏差（改视图或组件） |
| A-34 | `isSessionAlive` 复用 `ensureService` 结果；`logo | UI 偏差（改视图或组件） |
| A-38 | 错误文案提取 `_errorText`：按 `#msg/.alert-danger/.e | UI 偏差（改视图或组件） |
| A-39 | `CasServices` 常量与映射：jwglxt、matrix、aexp（`/swu | 内部形态差异（需judge是否可改判） |
| A-42 | `SyncUserAgents`：`roll()` 随机组合 mobile+deskto | 缺设备证据（上机取证即可） |
| A-44 | 学校档案身份与认证：id `swust`、name「西南科技大学」、shortName「 | 内部形态差异（需judge是否可改判） |
| S-08 | 培养方案课程抓取：学号取 `profile.studentNo`，空则 GET `/xb | 其他（逐条判断） |
| S-09 | `parsePlanCourse` 字段映射：`KCMC`名称、`KCH`代码、`XF` | 其他（逐条判断） |
| S-27 | aexp 学期元数据：名称「第一/第二/小学学期」；开学日优先 `builtinTerm | 内部形态差异（需judge是否可改判） |
| S-41 | `syncAll`：每轮开始 `CasConfig.rollUserAgents()`； | UI 偏差（改视图或组件） |
| S-47 | `HttpResult`：statusCode/url/bytes/headers/bo | 其他（逐条判断） |
| S-52 | RSA 公钥解析：`RsaPublicKeySpec.fromBase64` 去空白/换 | 其他（逐条判断） |
| S-58 | 调课表单头部与范围：标题「调课」17px；右上「修改历史」按钮；副标题「课程名 · 第  | UI 偏差（改视图或组件） |

## 执行顺序建议

1. **缺设备证据**：一轮一批，真机上机截图 + 读 `state.json`，取到即改判「已具备」。
2. **UI 偏差**：改插件 `views.json` 或宿主组件，出包上机对照，改一条升一条。
3. **内部形态差异**：逐条给出「为什么不影响用户可见行为」的证据，能改判的改判，不能的在矩阵写明理由，不留模糊的「部分」。
4. 全部 33 条处理完后，再按模块抽验 243 条 0.1.x 证据项，把仍在当前制品上成立的重新标注证据来源。

## 逐条进展
- A-42 / A-44 / A-27 / A-13 / A-16 / A-38 已改判为已具备（2027-01-01，矩阵 335 已具备 / 14 部分 / 3 未标注）。
- **A-31 证伪**：0.4.1 的 flows.json 里既没有「手机号格式不正确」也没有「请输入短信动态码」，矩阵记的「0.1.82 已改基准原文」在 0.2.x 重基线时丢失，必须重做；与 A-17 一起改一次出包。


- **A-39 核验中**：0.4.1 flows.json 里 exp/stuIndex.jsp（aexpHome）与 studentPortal（matrix）以字面量存在；sso/zfiotlogin 与 swust/ 未按原样命中，需按 URL 编码形态（%2F、%2Fsso%2F）再核，未定案。
- S-47 已改判（TransportResponse 等价承载 HttpResult 字段），矩阵 336/13/3。


- **A-17 进展（2026-01-01 15:45）**：0.4.3 已把三张源卡的 statusDetail 节点统一 maxLines: 2（10 处），装机 ctiveVersion=0.4.3；仍缺「上次成功 N 分钟前」独立行——views 里现在只有全局 lastSuccessfulSyncText，没有按源的 lastSync 变量，需宿主在页面数据里补一个按源字段后才能加行，故 A-17 暂保持「部分」。

