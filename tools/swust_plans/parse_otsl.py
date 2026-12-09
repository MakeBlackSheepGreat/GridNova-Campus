#!/usr/bin/env python3
"""把 Xiaomi-OCR-0 的 OTSL 输出解析成课程表。

## OTSL 好在哪

rapidocr 出来的是碎片行——表格每个单元格一行、顺序还乱，课程名和学分
混在一起，只能靠「课程号当锚点、往后凑数字」去猜列位置，学分经常读成
学时（通信工程一度算出 743.5 学分）。

OTSL 保留了表格结构：

    <fcel>序号<fcel>课程编号<fcel>课程名称<fcel>学分<fcel>学时<fcel>开课学期<nl>
    <fcel>1<fcel>XG160010<fcel>入学教育Entrance education<fcel>0.5<fcel>8<fcel>1<nl>

一门课一行，列是对齐的，按位置取就行。合并单元格有 lcel（横）、ucel（纵）
占位，不会错位。

## 用法

    python tools/swust_plans/parse_otsl.py --src tools/swust_plans/ocr0 \\
        --out tools/swust_plans/courses_ocr0.json
"""

import argparse
import glob
import json
import os
import re
import sys

CELL = re.compile(r"<(fcel|ecel|lcel|ucel|xcel)>")
NL = re.compile(r"<nl>")
CN_ONLY = re.compile(r"^[\u4e00-\u9fa5\s（）()、\-—·\.,，。]+")
NUM = re.compile(r"^\d+(?:\.\d+)?$")

VER = re.compile(r"(20\d{2})")
MAJOR = re.compile(r"\d+\.([\u4e00-\u9fa5]{2,20}?)(?:专业)")

# 表头里出现这些词，说明这一行是课程表开头或分组标题
NOISE = ("课程名称", "课程编号", "序号", "学分", "学时", "开课学期",
         "总学时", "理论", "实践", "必修", "选修", "平台", "模块",
         "小计", "合计", "备注", "学分合计")


def split_rows(text: str):
    rows = []
    for line in text.split("<nl>"):
        if not line.strip():
            continue
        cells = []
        # 第一个 <fcel> 之前可能有正文
        parts = re.split(r"<(?:fcel|ecel|lcel|ucel|xcel)>", line)
        head = parts[0].strip()
        for p in parts[1:]:
            cells.append(p.strip())
        if head and len(cells) == 0:
            continue
        rows.append(cells)
    return rows


def cn_name(s: str) -> str:
    """从「入学教育Entrance education」里取出中文部分。

    不能只匹配开头连续的中文——「大学体育1-运动基础」会在数字处断开，
    六个体测学期全被截成「大学体育」，去重时当成同一门，最后只剩一个。

    英文翻译都以 3 个以上连续字母开头（Entrance / Sports / Military），
    按这个切；「程序设计基础B（C语言）」里的单字母 B、C 不受影响。
    """
    s = s.replace("\n", " ").strip()
    m = re.search(r"[A-Za-z]{3,}", s)
    if m:
        s = s[: m.start()]
    return s.strip(" ·—-　")


def parse_page(text: str):
    """从一页里提取课程行。"""
    out = []
    for cells in split_rows(text):
        if len(cells) < 5:
            continue
        # 表头和分组标题**不用关键词判**。
        #
        # 一开始写的是「整行含『理论』『实践』就跳过」，结果
        # 「思想政治理论课实践教学」这种正经课程全被当成标题杀了——
        # 电气那份只解析出 77 门、157 学分，比实际少了一大截。
        #
        # 靠硬条件更靠谱：学分列必须是 0-20 的数字。表头那行是
        # 「学分Credits」，分组标题是「-」或空，自然过不了。

        # 按 OTSL 的常见排布：序号 | 编号 | 名称 | 学分 | 总学时 | 理论 | 实践 | 学期
        # 但列数不固定（合并单元格会少），所以先找「第 4 个是数字」的位置
        idx = None
        for i in range(1, min(5, len(cells))):
            if NUM.match(cells[i]) and i + 2 < len(cells):
                idx = i
                break
        if idx is None:
            continue

        name = cn_name(cells[idx - 1])
        if not name or len(name) < 2:
            continue

        try:
            credit = float(cells[idx])
        except ValueError:
            continue
        # 单门课学分不可能超过 20
        if not 0 < credit <= 20:
            continue

        hours = None
        for j in range(idx + 1, min(idx + 4, len(cells))):
            if NUM.match(cells[j]):
                hours = int(float(cells[j]))
                break

        semester = None
        if len(cells) > idx + 1:
            last = cells[-1]
            if NUM.match(last):
                v = float(last)
                if 1 <= v <= 12 and v == int(v):
                    semester = int(v)

        code = cells[idx - 2] if idx - 2 >= 0 else ""
        if not re.match(r"^[A-Z]{2,4}\d{5,7}$", code):
            code = None

        # 学位课：表格第 9 列（序号|编号|名称|学分|总学时|理论|实践|学期|学位课）。
        #
        # 空 <ecel> 拆出来是空串 = 不是学位课；有内容（★/√/学位）= 是。
        # 整行不到 9 格说明这份表压根没这一列，此时**置 null 而不是 false**——
        # 「不知道」和「确认不是」不能混，混了就会把全部课标成非学位课。
        is_degree = None
        if len(cells) >= 9:
            is_degree = bool(cells[8].strip())

        out.append({"code": code, "name": name, "credits": credit,
                    "hours": hours, "semester": semester,
                    "isDegree": is_degree})
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", default="tools/swust_plans/ocr0")
    ap.add_argument("--out", default="tools/swust_plans/courses_ocr0.json")
    args = ap.parse_args()

    plans = []
    for f in sorted(glob.glob(os.path.join(args.src, "*.json"))):
        base = os.path.basename(f).replace(".otsl.json", "")
        data = json.load(open(f, encoding="utf-8"))
        pages = data["pages"]

        courses, seen = [], set()
        for pno in sorted(pages, key=int):
            for c in parse_page(pages[pno]):
                key = (c["name"], c["credits"], c["semester"])
                if key in seen:
                    continue
                seen.add(key)
                c["page"] = int(pno)
                courses.append(c)

        mt = re.search(r"^\d+([\u4e00-\u9fa5]+?)专业", base)
        mv = VER.search(base)
        plans.append({
            "file": base + ".pdf",
            "major": mt.group(1) if mt else base[:10],
            "version": mv.group(0) if mv else None,
            "source": "xiaomi-ocr-0",
            "courses": courses,
            "credits": round(sum(c["credits"] or 0 for c in courses), 2),
        })

    with open(args.out, "w", encoding="utf-8") as f:
        json.dump({"schema": "swust-plans/ocr0/1", "plans": plans}, f,
                  ensure_ascii=False, indent=1)

    print(f"解析 {len(plans)} 份")
    for p in plans:
        print(f"  {p['major']:14s} {len(p['courses']):3d} 门 {p['credits']:7.1f} 学分")
    print("写入", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
