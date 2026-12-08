#!/usr/bin/env python3
"""把各学院的培养方案 PDF 解析成结构化的课程表。

## 和合订本的区别

合订本的文本层是坏的，只能 OCR，OCR 出来是碎片（见 parse_plans.py）。
但**学院自己发的 PDF 文本层是好的**——pymupdf 直接就能拿到干净的行，
33 个里 26 个属于这种。

好文本的规律很清楚，一门课是这样一坨：

    2
    XG240010
    大学生心理健康教育
    Psychological health education
    of college students
    2
    32
    20
    12
    1

即：序号 → 课程编号 → 中文名 → 英文名（可能占多行）→ 学分 → 总学时 →
理论 → 实践 → 学期。

所以拿课程编号（[A-Z]{2}\d{6}）当锚点：往前找最近的纯数字当序号、最近的
中文行当中文名；往后把连续的数字收进来，按位置对应学分/学时/学期。

## 用法

    python tools/swust_plans/parse_pdfs.py --raw tools/swust_plans/raw \
        --out tools/swust_plans/courses.json
"""

import argparse
import glob
import json
import os
import re
import sys

import pymupdf

CODE = re.compile(r"^[A-Z]{2,4}\d{5,7}$")
NUM = re.compile(r"^\d+(?:\.\d+)?$")
CN = re.compile(r"[\u4e00-\u9fa5]")

# 表头/分组标题，不能当课程名
NOISE = ("课程名称", "课程编号", "学时", "学分", "序号", "学位课", "开课",
         "课程号", "平台", "模块", "备注", "小计", "合计", "必修", "选修",
         "Course", "Credits", "Hours", "Semester", "No.", "Code", "Name")

# 文件名里的专业与版本
FILE_PAT = re.compile(r"([\u4e00-\u9fa5]{2,20}?)(?:专业|类)?(?:本科)?(?:人才)?培养方案")
VER_PAT = re.compile(r"(20\d{2})\s*(?:版|修订)")


def clean_name(s: str) -> str:
    return re.sub(r"\s+", " ", s).strip()


def is_noise(s: str) -> bool:
    return any(n in s for n in NOISE)


def parse_page(lines):
    rows = []
    for i, raw in enumerate(lines):
        code = raw.strip()
        if not CODE.match(code):
            continue

        # 课程名在课程编号**后面**，不是前面。
        #
        # 一坨长这样：序号 / 课程编号 / 中文名 / 英文名（可多行）/ 学分 / 学时…
        # 一开始按「往前找」写，结果名字全是 None，偶尔还把上一门的
        # 「7 天」当成名字。
        name = None
        for k in range(i + 1, min(len(lines), i + 6)):
            c = lines[k].strip()
            if not c or NUM.match(c) or CODE.match(c) or is_noise(c):
                continue
            if CN.search(c) and len(c) >= 2:
                name = c
                break
            if not CN.search(c) and len(c) > 3:
                break  # 先撞上英文行，说明这门课没有中文名

        # 数字列：从课程名之后开始收，避免把英文名里的数字吃进来
        start = i + 1
        for k in range(i + 1, min(len(lines), i + 8)):
            if lines[k].strip() == name:
                start = k + 1
                break
        nums = []
        for k in range(start, min(len(lines), i + 16)):
            c = lines[k].strip()
            if CODE.match(c):
                break  # 下一门课开始了，别再往下吃
            if NUM.match(c):
                nums.append(c)
            elif nums:
                break

        vals = [float(x) for x in nums]
        credits = vals[0] if len(vals) >= 1 else None
        hours = int(vals[1]) if len(vals) >= 2 else None
        # 学期是列末那个 1-12 的整数。但「7 天」「14 天」这类也会变成数字，
        # 所以只认末尾、且必须 ≤ 12。
        semester = None
        for v in reversed(vals[1:]):
            if 1 <= v <= 12 and v == int(v):
                semester = int(v)
                break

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
    ap.add_argument("--raw", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    files = sorted(glob.glob(os.path.join(args.raw, "*.pdf")))
    plans, skipped = [], []

    for f in files:
        base = os.path.basename(f)
        try:
            doc = pymupdf.open(f)
        except Exception:
            skipped.append((base, "打不开"))
            continue

        pages = [doc[i].get_text().split("\n") for i in range(doc.page_count)]
        doc.close()

        head = "\n".join("\n".join(p) for p in pages[:3])
        # 文本坏掉的（合订本那类）跳过，它们要靠 OCR
        if head.count("\ufffd") > 20 or sum(1 for c in head if "\u4e00" <= c <= "\u9fa5") < 50:
            skipped.append((base, "文本层坏了"))
            continue

        courses, seen = [], set()
        for p in pages:
            for c in parse_page(p):
                if c["code"] in seen:
                    continue
                seen.add(c["code"])
                courses.append(c)

        if not courses:
            skipped.append((base, "没解析出课程"))
            continue

        # 专业名：文件名优先，正文兜底。
        #
        # 计算机学院一页挂了 16 个 PDF，正文首页标题都写着「计算机类本科
        # 人才培养方案」，只用正文会把软件工程、信息安全、大数据全归成
        # 「计算机」；而这些 PDF 的**文件名**是准的（「2024版软件工程专业
        # 培养方案.pdf」）。反过来，材料学院的「…2024版各专业培养方案.pdf」
        # 文件名读不出专业，得靠正文。所以两个都取，按可信度挑。
        mname = FILE_PAT.search(base)
        fname_major = clean_name(mname.group(1)) if mname else None
        if fname_major in ("本科", "版本科", "各", "类", "各专业", "培养"):
            fname_major = None

        title_txt = " ".join(" ".join(p) for p in pages[:2])
        title_txt = re.sub(r"\s+", "", title_txt)[:400]
        tmatch = re.search(
            r"([\u4e00-\u9fa5]{2,16}?)(?:大类)?(?:专业)?(?:本科)?(?:人才)?培养方案",
            title_txt,
        )
        bname_major = clean_name(tmatch.group(1)) if tmatch else None
        if bname_major and (len(bname_major) < 3 or bname_major in ("本科", "培养方案")):
            bname_major = None

        major = fname_major or bname_major
        # 「2024版软件工程」里的「版」、「2022级物联网」里的「级」会粘在专业名
        # 前面（正则把 2024 当数字跳过了，「版」是中文就吃进去了）。
        if major:
            major = re.sub(r"^(?:版|级|年|届)+", "", major).strip()
            major = re.sub(r"(?:大类|类)$", "", major).strip() or major
        mver = VER_PAT.search(title_txt) or VER_PAT.search(base)
        plans.append({
            "file": base,
            "major": major or (FILE_PAT.search(base).group(1) if FILE_PAT.search(base) else None),
            "version": (mver.group(0) if mver else None),
            "pages": len(pages),
            "courses": courses,
            "credits": round(sum(c["credits"] or 0 for c in courses), 2),
        })

    out = {
        "schema": "swust-plans/pdfs/1",
        "plans": plans,
        "skipped": [{"file": f, "reason": r} for f, r in skipped],
    }
    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)

    print(f"解析 {len(plans)} 份方案，跳过 {len(skipped)} 份")
    for p in sorted(plans, key=lambda x: -len(x["courses"])):
        print(f"  {p['major'] or p['file'][:20]:16s} {p['version'] or '':8s} "
              f"{len(p['courses']):3d} 门  {p['credits']:6.1f} 学分")
    print("写入", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
