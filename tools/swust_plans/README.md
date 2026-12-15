# 培养方案抓取与解析

## 产出

| 文件 | 内容 |
|---|---|
| `raw/` | 本地抓取的原始材料，运行抓取脚本后生成，已从 Git 跟踪中排除 |
| `courses.json` | **19 份培养方案的结构化课程表** |
| `majors.json` | 17 个学院、77 个本科专业 |
| `innovation_classes.json` | 交叉班 25 个（应用已内置） |
| `plans_2024_lower.ocr.json` | 合订本下册 563 页 OCR 全文 |

## 抓取：代理是元凶

这台机器的环境变量里挂着全局代理：

```
HTTP_PROXY=http://127.0.0.1:7890
NO_PROXY=localhost,127.0.0.1,...   ← 不含 swust.edu.cn
```

于是 `curl`、`requests` 全走代理，而代理连不回校园网，报 SSL 握手失败。
**绕过代理之后同一个页面 0.07 秒就回来了**，一直是代理在坏事。

```python
s = requests.Session()
s.trust_env = False   # 关键：不看 HTTP_PROXY / HTTPS_PROXY / ALL_PROXY
```

## 附件在哪：两层 + 非 href

下载链路：**列表页 → 详情页 → 附件**，而且附件不一定在 `<a href>` 上。

这套博达 CMS 把 PDF 塞进页面内嵌的预览器里，走的是 `<img src>`：

```html
<img src="/_upload/article/files/d1/22/.../xxx.pdf">
```

只找 `href` 会一个都抓不到。要匹配 `href|src|data|data-src`。

```bash
python tools/swust_plans/fetch.py --out tools/swust_plans/raw
```

原始抓取文件和页面快照仅用于本地解析，仓库不再保存完整抓取副本。自动化测试使用精简 PDF 样本 `test/fixtures/software_engineering_curriculum.pdf`。

## 解析：学院自己发的 PDF 文本是好的

合订本的文本层坏了（自定义 CID、无 ToUnicode），只能 OCR。
但**学院网站上的单份 PDF 文本层正常**，33 个里 26 个可以直接提取。

一门课在文本里是这样一坨：

```
2
XG240010           ← 课程编号，当锚点
大学生心理健康教育    ← 中文名（在编号后面）
Psychological health education
2                  ← 学分
32                 ← 总学时
20                 ← 理论
12                 ← 实践
1                  ← 学期
```

```bash
python tools/swust_plans/parse_pdfs.py \
  --raw tools/swust_plans/raw --out tools/swust_plans/courses.json
```

## 字段可信度

| 字段 | 可信度 |
|---|---|
| `code` 课程编号 | **高**（正则锚点，不会错） |
| `name` 课程名 | **高**（编号下一行的中文） |
| `credits` 学分 | **高**（数字列第一个） |
| `hours` 总学时 | **高**（数字列第二个） |
| `semester` 学期 | **中**（89/95 有值，个别错位） |

学分中位数、总学分（120-228）都和真实培养方案对得上。

学期偶有错位，原因是个别表格里「7 天」「14 天」这类值会被读成数字，
挤占了位置。要用学期做统计的话，建议先按 `code` 抽查几门。

## 14 份没解析出来

- 7 份「文本层坏了」：扫描件或 CID 字体，要走 OCR（`ocr_plans.py`）
- 7 份「没解析出课程」：格式和模板不同（如国标文件、表格是图片）

## 其他脚本

| 脚本 | 用途 |
|---|---|
| `ocr_plans.py` | 坏文本层 PDF 的 OCR（合订本用这个） |
| `parse_plans.py` | 合订本 OCR 结果的课程提取（课程号锚定） |
| `fetch.py` | 学院页面与附件抓取 |
| `parse_pdfs.py` | 正常 PDF 的课程表解析 |
