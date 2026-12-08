#!/usr/bin/env python3
"""把 OCR 出来的合订本方案切成「专业 → 课程」结构。

## 为什么要这么解析

合订本 PDF 的文本层是坏的（见 ocr_plans.py），OCR 出来是**碎片化的行**：
表格的每个单元格单独一行，顺序还被打乱。没有坐标，没法按列对齐。

所以用**课程号当锚点**：课程号是 `[A-Z]{2,4}\d{5,7}` 这种固定形状，
在一堆中文和英文里一眼就能认出来。以它为中心，往前找最近的中文行当课程名，
往后收连续的纯数字行当学分/学时/学期。

这套规则在样本页上命中率很高（21 页 11 门、22 页 16 门、23 页 17 门），
但对跨页断开的表格、以及「学分」列被 OCR 读成带单位的情况会漏。
漏的宁可不要，也不能瞎填——课程表错一行，学分统计就全错。

## 用法

    python tools/swust_plans/parse_plans.py \
        --ocr tools/swust_plans/plans_2024_lower.ocr.json \
        --out tools/swust_plans/courses_2024_lower.json
"""

import argparse
import json
import re
import sys

CODE = re.compile(r"^[A-Z]{2,4}\d{5,7}$")
NUM = re.compile(r"^\d+(?:\.\d+)?$")
CN = re.compile(r"[\u4e00-\u9fa5]")
# 「3.1软件工程专业」——章节号 + 专业名，且整行以「专业」收尾。
#
# 必须整行匹配：正文里到处是「2.1掌握扎实的专业知识」，只按前缀找会把它
# 当成专业标题，于是后面的课全挂到假专业上。
HEAD = re.compile(r"^\s*\d\.\d+\s*([\u4e00-\u9fa5（）()、]{2,18}专业)\s*$")

# 大类锚点：「36（中册）计算机类」「37医学影像技术专业」。
#
# 这本册子是按「大类」编的，每个大类内部的专业又重新从 3.1 开始编号。
# 只认 3.X 的话，两个专业锚点之间那些页会全归给前一个专业——
# 于是出现「会计学 749 门课」这种明显不对的数。
BIG = re.compile(r"^\s*(\d{2})\s*[（(]?\s*([\u4e00-\u9fa5（）()、]{4,24}(?:专业|类))\s*$")

# 正文句子里的「专业」不算标题。
HEAD_STOP = ("掌握", "能够", "具有", "具备", "了解", "熟悉", "运用", "培养",
             "毕业要求", "培养目标")

# 这些行是表头或分组标题，不能当课程名
NOISE = ("课程名称", "课程编号", "学时", "学分", "序号", "学位课", "开课", "学期",
         "课程号", "平台", "模块", "备注", "小计", "合计", "必修", "选修")


def is_noise(s: str) -> bool:
    return any(n in s for n in NOISE)


def parse_courses(lines):
    rows = []
    for i, raw in enumerate(lines):
        code = raw.strip()
        if not CODE.match(code):
            continue

        name = None
        for k in range(i - 1, max(-1, i - 7), -1):
            cand = lines[k].strip()
            if not cand or CODE.match(cand) or NUM.match(cand):
                continue
            if not CN.search(cand) or len(cand) < 2 or is_noise(cand):
                continue
            name = cand
            break

        nums = []
        for k in range(i + 1, min(len(lines), i + 9)):
            c = lines[k].strip()
            if NUM.match(c):
                nums.append(c)
            elif nums:
                break

        # nums 的常见排布：学分, 总学时, 理论, 实践, 学期
        credits = float(nums[0]) if len(nums) >= 1 else None
        hours = int(float(nums[1])) if len(nums) >= 2 else None
        semester = None
        if len(nums) >= 3:
            try:
                last = float(nums[-1])
                if 1 <= last <= 12 and last == int(last):
                    semester = int(last)
            except ValueError:
                pass

        rows.append({
            "code": code,
            "name": name,
            "credits": credits,
            "hours": hours,
            "semester": semester,
        })
    return rows


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--ocr", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    data = json.load(open(args.ocr, encoding="utf-8"))
    pages = data["pages"]

    # 1) 先标出每个专业的起始页
    # 两种页首：
    #   大类页  p7   「计算机类本科人才培养方案」
    #   专业页  p10  「计算机类本科人才培养方案」/「3.1软件工程专业」
    #
    # 只有一个专业的大类直接就是大类页（p68「医学影像技术专业本科人才培养
    # 方案」），所以两种都要当锚点，否则从会计学到环境设计那一百多页全归
    # 给会计学。
    heads = []
    for pno in sorted(pages, key=int):
        head_lines = pages[pno][:3]
        got = False

        # 先看有没有「X.X XX专业」这种专业级标题
        for ln in head_lines:
            m = HEAD.match(ln)
            if not m:
                continue
            name = m.group(1)
            if any(s in name for s in HEAD_STOP):
                continue
            heads.append((int(pno), name))
            got = True
            break
        if got:
            continue

        # 再看大类页：「XX类本科人才培养方案」「医学影像技术专业本科人才培养方案」
        for ln in head_lines:
            if "本科人才培养方案" not in ln:
                continue
            name = ln.split("本科人才培养方案")[0].strip()
            if not name or len(name) < 2 or len(name) > 20:
                continue
            if any(s in name for s in HEAD_STOP):
                continue
            heads.append((int(pno), name))
            break

    # 2) 逐页解析课程，归属到最近的那个专业
    courses = []
    for pno in sorted(pages, key=int):
        prof = None
        for hp, hn in heads:
            if hp <= int(pno):
                prof = hn
            else:
                break
        for c in parse_courses(pages[pno]):
            c["page"] = int(pno)
            c["profession"] = prof
            courses.append(c)

    by_prof = {}
    for c in courses:
        by_prof.setdefault(c["profession"] or "(未归属)", []).append(c)

    out = {
        "schema": "swust-plans/courses/1",
        "source": args.ocr,
        "professions": [
            {"name": k, "courses": len(v),
             "credits": round(sum(c["credits"] or 0 for c in v), 2)}
            for k, v in sorted(by_prof.items(), key=lambda kv: -len(kv[1]))
        ],
        "courses": courses,
    }
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)

    print(f"专业 {len(by_prof)} 个，课程 {len(courses)} 条")
    for p in out["professions"][:15]:
        print(f"  {p['name']}  {p['courses']} 门  {p['credits']} 学分")
    print("写入", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
