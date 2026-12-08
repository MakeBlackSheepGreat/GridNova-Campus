# 培养方案抓取

## 现在的数据

| 文件 | 内容 |
|---|---|
| `majors.json` | **17 个本科学院、77 个本科专业**（含专业代码、设置年份、学位门类） |
| `plans.json` | 各学院培养方案页面标题与日期 |
| `innovation_classes.json` | 交叉培养创新实践班新增 10 个班的详情 |
| `raw_html/` | 抓下来的原始页面文本，改解析逻辑时不用重抓 |

数据来源：

- 学院与专业：`jwc.swust.edu.cn/12247/list.htm`、`www.swust.edu.cn/2024/0418/c2a193406/page.htm`（数据截止 2026-04）
- 交叉班：`jwc.swust.edu.cn/bjjs/list.htm`（25 个，2 页）

## 版本与年级的对应

```
2022、2023 级 → 2022 版
2024、2025 级 → 2024 版
2026 级      → 2026 版
```

很多学院同时挂着多版（材料与化学有 2026/2024修订/2024/2019 四代），
取用时按学生入学年份选，不能一律取最新。

## 抓取通道的限制

这台机器**直连不了** `*.swust.edu.cn`：`requests`、`curl -k`、
`Invoke-WebRequest -SkipCertificateCheck` 全部 SSL 握手失败。

唯一能用的是 `web_fetch`（走 DSH 的抓取服务）。它有两个硬限制：

1. **只返回正文文本，没有链接** —— 拿不到附件 PDF 的地址
2. **抓不了 PDF** —— 请求文件会 404

所以附件下载必须在能访问校园网的机器上做，见下面的 `fetch.py`。

## 附件从哪来

两条路：

**一、学院网站**：`fetch.py`（需要校园网）

```bash
python tools/swust_plans/fetch.py --out tools/swust_plans/raw
```

**二、教务处合订本 PDF**：学校每年发一本，含全部专业的方案。
2024 版分上下册，下册是 36-55 大类，563 页。

## 合订本 PDF 的坑

那本 PDF 的**文本层是坏的**：字体用了自定义 CID 且没有 ToUnicode 表，
`pymupdf`、`pdfplumber`、`pdfminer` 三个库提取出来全是替换字符（`U+FFFD`），
信息已经丢了，靠编码转换救不回来。

只能 OCR。已验证可行：

```bash
python tools/swust_plans/ocr_plans.py --pdf <合订本.pdf> --pages 10-30
```

用的 `rapidocr_onnxruntime`，中文置信度 0.97-1.00，一页约 5 秒。
563 页全量约 45 分钟。

## 还没做的

- `plans.json` 只有标题和日期，**没有附件直链**（通道限制）
- 30 个学院里只抓了 9 个（其余没有公开的培养方案栏目）
- 材料与化学学院第 2 页是动态加载，`list2.htm` 拿不到内容
- 「智能+」创新实践班的详情页没搜到

