#!/usr/bin/env python3
"""把下册合订本的课程按专业拆开。

合订本一册装了十几个大类的方案，每个大类下面又分 2-3 个专业。页首有两种：

    大类页   ## 计算机类本科人才培养方案
    专业页   ## 计算机类本科人才培养方案  /  3.1软件工程专业

所以按页扫一遍页首，记下每个专业从第几页开始，再把课程归到最近的那个。
"""

import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from parse_otsl import parse_page  # noqa: E402

HEAD1 = re.compile(r"^##\s*(.+?本科人才培养方案)\s*$", re.M)
HEAD2 = re.compile(r"^(\d\.\d+\s*[\u4e00-\u9fa5]{2,18}专业)\s*$", re.M)
STOP = ("掌握", "能够", "具有", "具备", "了解", "熟悉", "运用", "培养", "毕业要求")


def main() -> int:
    src = "tools/swust_plans/ocr0_lower/lower_tables.otsl.json"
    out = "tools/swust_plans/courses_lower_split.json"
    if len(sys.argv) > 1:
        src = sys.argv[1]

    data = json.load(open(src, encoding="utf-8"))
    pages = data["pages"]

    # 1) 专业边界从**全本 rapidocr** 的结果里找，不能用 OTSL 自己。
    #
    # 因为 OTSL 只跑了含「学位课」列的 235 页——专业标题所在的那页往往
    # 没有课程表，就被跳过了。靠 OTSL 自己找边界，一个都找不到。
    ref = json.load(open("tools/swust_plans/plans_2024_lower.ocr.json", encoding="utf-8"))
    refpages = ref["pages"]

    heads = []
    for pno in sorted(refpages, key=int):
        # 目录页（p1-p6）会读出「生物医学工程专业」这种假标题，跳过
        if int(pno) < 7:
            continue
        lines = refpages[pno][:4]
        # 页眉里也有「计算机类本科人才培养方案」，但那些页的正文是表格。
        # 只有整页没有表格标记的才算标题页，否则 p12/p14 的页眉会把
        # p10 的「软件工程专业」冲掉。
        if any("<fcel>" in x for x in refpages[pno][:3]):
            continue
        got = None
        for ln in lines:
            m2 = re.match(r"^\s*\d\.\d+\s*([\u4e00-\u9fa5]{2,18}专业)\s*$", ln)
            if m2 and not any(s in m2.group(1) for s in STOP):
                got = m2.group(1)
                break
        if not got:
            for ln in lines:
                if "本科人才培养方案" in ln:
                    cand = ln.split("本科人才培养方案")[0].strip()
                    if 2 <= len(cand) <= 20 and not any(s in cand for s in STOP):
                        got = cand
                    break
        if got:
            heads.append((int(pno), got))

    # 2) 逐页解析，归到最近的专业
    by_major = {}
    cur = None
    for pno in sorted(pages, key=int):
        # pno 是 JSON 的字符串 key，p 是 int——直接比永远不等，
        # 之前就是这么写成 0 个专业的。
        for p, name in heads:
            if p == int(pno) and name:
                cur = name
                break
        if cur is None:
            continue
        for c in parse_page(pages[pno]):
            c["page"] = pno
            by_major.setdefault(cur, []).append(c)

    # 3) 去重
    plans = []
    for major, courses in by_major.items():
        seen, uniq = set(), []
        for c in courses:
            k = (c["name"], c["credits"], c["semester"])
            if k in seen:
                continue
            seen.add(k)
            uniq.append(c)
        if not uniq:
            continue
        plans.append({
            "major": major,
            "version": "2024",
            "source": "xiaomi-ocr-0 (lower)",
            "courses": uniq,
            "credits": round(sum(c["credits"] or 0 for c in uniq), 2),
            "degreeCount": sum(1 for c in uniq if c.get("isDegree")),
        })

    plans.sort(key=lambda x: -len(x["courses"]))
    with open(out, "w", encoding="utf-8") as f:
        json.dump({"schema": "swust-plans/lower-split/1", "plans": plans}, f,
                  ensure_ascii=False, indent=1)

    print(f"拆出 {len(plans)} 个专业")
    for p in plans:
        print(f"  {p['major']:20s} {len(p['courses']):4d} 门 "
              f"{p['credits']:7.1f} 学分  学位课 {p['degreeCount']}")
    print("写入", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
