#!/usr/bin/env python3
"""从培养方案 PDF 里抽出「学位课」名单。

方案文档里的课程表长这样（列头顺序各学院略有出入）：

    课程类别 | 课程性质 | 课程代码 | 课程名称 | 学分 | 总学时 | ... | 学期 | 学位课

我们只关心：课程代码、课程名称、学分、以及「学位课」列是否为「是」/「√」。

依赖 pdfplumber：
    pip install pdfplumber

用法：
    python parse.py --raw raw --out ../../assets/plans/swust
"""
import argparse
import json
import os
import re
import sys

try:
    import pdfplumber
except ImportError:
    print("需要 pdfplumber：pip install pdfplumber", file=sys.stderr)
    sys.exit(2)

# 表头里用来定位各列的关键词。列顺序在不同学院之间不一样，
# 所以按表头文字找索引，不写死位置。
COL_HINTS = {
    "code": ("课程代码", "课程编号", "代码"),
    "name": ("课程名称", "课程名"),
    "credit": ("学分",),
    "degree": ("学位课",),
}

# 「学位课」列的取值。各学院写法不一，这里尽量宽松。
DEGREE_TRUE = {"是", "√", "✓", "Y", "y", "1", "●", "★"}


def find_col(header: list[str], key: str) -> int | None:
    hints = COL_HINTS[key]
    for i, cell in enumerate(header):
        text = (cell or "").replace("\n", "").strip()
        for h in hints:
            if h in text:
                return i
    return None


def parse_pdf(path: str) -> list[dict]:
    courses: list[dict] = []
    with pdfplumber.open(path) as pdf:
        for page in pdf.pages:
            for table in page.extract_tables() or []:
                if not table or len(table) < 2:
                    continue

                # 表头可能跨多行，取前两行拼一下再找列。
                header = [
                    ((table[0][i] or "") + (table[1][i] or ""))
                    if len(table) > 1 else (table[0][i] or "")
                    for i in range(len(table[0]))
                ]
                idx_code = find_col(header, "code")
                idx_name = find_col(header, "name")
                idx_credit = find_col(header, "credit")
                idx_degree = find_col(header, "degree")

                if idx_name is None or idx_degree is None:
                    continue

                for row in table[2:]:
                    if not row or len(row) <= idx_degree:
                        continue
                    name = (row[idx_name] or "").replace("\n", "").strip()
                    flag = (row[idx_degree] or "").replace("\n", "").strip()
                    if not name or flag not in DEGREE_TRUE:
                        continue

                    code = ""
                    if idx_code is not None and len(row) > idx_code:
                        code = (row[idx_code] or "").replace("\n", "").strip()

                    credit = None
                    if idx_credit is not None and len(row) > idx_credit:
                        raw = (row[idx_credit] or "").replace("\n", "").strip()
                        m = re.search(r"\d+(?:\.\d+)?", raw)
                        if m:
                            credit = float(m.group())

                    # 课程名里常带换行和多余空格
                    name = re.sub(r"\s+", "", name)
                    courses.append({
                        "code": code or None,
                        "name": name,
                        "credit": credit,
                    })
    return courses


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--raw", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    if not os.path.isdir(args.raw):
        print(f"找不到目录：{args.raw}", file=sys.stderr)
        return 1

    os.makedirs(args.out, exist_ok=True)
    total = 0

    for fn in sorted(os.listdir(args.raw)):
        if not fn.lower().endswith(".pdf"):
            continue
        path = os.path.join(args.raw, fn)
        try:
            courses = parse_pdf(path)
        except Exception as e:  # noqa: BLE001
            print(f"  FAIL {fn}: {e}")
            continue

        if not courses:
            print(f"  --   {fn}: 没找到学位课列（表头可能不同，需要补 COL_HINTS）")
            continue

        # 去重：同一门课可能在「必修」「选修」两张表里各出现一次
        seen: dict[str, dict] = {}
        for c in courses:
            key = c["name"]
            if key not in seen:
                seen[key] = c

        payload = {
            "major": fn.rsplit(".", 1)[0],
            "college": None,       # 需要人工补
            "version": "2024",
            "degreeCourses": list(seen.values()),
        }
        dest = os.path.join(args.out, f"{payload['major']}.json")
        with open(dest, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False, indent=2)
        print(f"  OK   {fn} -> {len(seen)} 门学位课")
        total += len(seen)

    print(f"\n合计 {total} 门。产物在 {args.out}")
    print("记得人工核对 college 字段，以及版本号对不对。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
