#!/usr/bin/env python3
"""把 OCR 出来的单份方案解析成课程表。

复用 parse_plans.py 的课程号锚定逻辑（那个是给合订本写的），但这里每份
PDF 就是一个专业，不需要按「3.X 专业」再分组。
"""

import glob
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(__file__))
from parse_plans import parse_courses  # noqa: E402

VER = re.compile(r"(20\d{2})\s*版")
MAJOR = re.compile(r"([\u4e00-\u9fa5]{2,16}?)(?:大类)?(?:专业)?(?:本科)?(?:人才)?培养方案")


def main() -> int:
    src = sys.argv[1] if len(sys.argv) > 1 else "tools/swust_plans/ocr_batch"
    out = sys.argv[2] if len(sys.argv) > 2 else "tools/swust_plans/courses_ocr.json"

    plans = []
    for f in sorted(glob.glob(os.path.join(src, "*.json"))):
        base = os.path.basename(f)[:-5]
        data = json.load(open(f, encoding="utf-8"))
        pages = data["pages"]

        courses, seen = [], set()
        for pno in sorted(pages, key=int):
            for c in parse_courses(pages[pno]):
                if c["code"] in seen:
                    continue
                seen.add(c["code"])
                c["page"] = int(pno)
                # OCR 出来的数字列顺序会乱，个别课会把学时（32/48/224）当成
                # 学分，于是出现「通信工程 743.5 学分」这种。单门课学分不可能
                # 超过 20（最高是毕业设计 14），超了就置空，别污染统计。
                if c["credits"] is not None and not (0 < c["credits"] <= 20):
                    c["credits"] = None
                courses.append(c)

        mt = MAJOR.search(base)
        mv = VER.search(base)
        major = mt.group(1) if mt else base[:12]
        major = re.sub(r"^(?:版|级|年|届)+", "", major).strip()
        name = "[\u4e00-\u9fa5]{2,10}"

        plans.append({
            "file": base + ".pdf",
            "major": major,
            "version": mv.group(0) if mv else None,
            "source": "ocr",
            "courses": courses,
            "credits": round(sum(c["credits"] or 0 for c in courses), 2),
        })

    with open(out, "w", encoding="utf-8") as f:
        json.dump({"schema": "swust-plans/ocr-courses/1", "plans": plans}, f,
                  ensure_ascii=False, indent=1)

    print(f"解析 {len(plans)} 份")
    for p in plans:
        print(f"  {p['major']:16s} {p['version'] or '':8s} {len(p['courses']):3d} 门 {p['credits']:6.1f} 学分")
    print("写入", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
