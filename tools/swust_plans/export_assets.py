#!/usr/bin/env python3
"""把解析出来的课程表导出成应用能读的 assets。

产出 assets/plans/swust/<专业>.json，格式：

    {
      "major": "电气工程及其自动化",
      "college": "信息与控制工程学院",
      "version": "2024",
      "totalCredits": 229.8,
      "courses": [
        {"code": "XG160010", "name": "入学教育", "credit": 0.5,
         "hours": 8, "semester": 1}
      ]
    }

## 为什么不用学位课名单的旧格式

原来的 DegreeCoursePlan 只存「学位课」（code/name/credit 三字段），因为
教务系统不返回学位课字段，只能靠 PDF 找。但现在手上有整份课程表，能做的
不止是标「是不是学位课」——可以算学分进度、按学期排课表。

所以格式扩成完整课程表，学位课标记留作后续（PDF 的表格里有「学位课」列，
解析器还没提取）。
"""

import json
import os
import re
import sys

OUT = "assets/plans/swust"

# 专业 → 学院，从 majors.json 来
COLLEGE = {}
KNOWN = set()


def load_college_map():
    if not os.path.exists("tools/swust_plans/majors.json"):
        return
    for c in json.load(open("tools/swust_plans/majors.json", encoding="utf-8"))["colleges"]:
        for m in c["majors"]:
            COLLEGE[m] = c["name"]
            KNOWN.add(m)


def fix_major(raw: str) -> str:
    """用官方专业名白名单校正。

    解析器是按「…专业培养方案」这个模式截的，非贪婪匹配经常截短：
    「计算机科学与技术专业」变成「计算机」，「数学与应用数学」变成「数学」。
    拿 77 个官方专业名比对一遍，取能对上的最长那个。
    """
    if not raw:
        return raw
    best = ""
    for k in KNOWN:
        if (k in raw or raw in k) and len(k) > len(best):
            best = k
    return best or raw


def ver_of(v):
    if not v:
        return None
    m = re.search(r"(20\d{2})", v)
    return m.group(1) if m else None


def sync_asset_manifest() -> None:
    """把 assets 目录里实际存在的 json 写回 Dart 的 _assetFiles。"""
    dart = "lib/school/degree_courses.dart"
    if not os.path.exists(dart):
        return
    files = sorted(os.listdir(OUT))
    paths = [f"{OUT}/{f}" for f in files if f.endswith(".json")]
    if not paths:
        return
    src = open(dart, encoding="utf-8").read()
    m = re.search(
        r"  static const List<String> _assetFiles = \[\n[\s\S]*?\n  \];", src
    )
    if not m:
        print("  警告：没找到 _assetFiles，跳过同步")
        return
    body = "\n".join(f"    '{p}'," for p in paths)
    block = f"  static const List<String> _assetFiles = [\n{body}\n  ];"
    open(dart, "w", encoding="utf-8").write(src[: m.start()] + block + src[m.end():])
    print(f"  同步 _assetFiles：{len(paths)} 项")


def main() -> int:
    load_college_map()
    os.makedirs(OUT, exist_ok=True)

    srcs = []
    # 三个来源，优先级从高到低：
    #   courses.json       原生文本 PDF 解析（最准）
    #   courses_ocr0.json  Xiaomi-OCR-0 的 OTSL 解析（扫描件用这个）
    #   courses_ocr.json   rapidocr 的碎片行解析（兜底，学分常有偏差）
    # 同专业同版本只留课程最多的那份，所以天然按上面的顺序取优。
    for p in ("tools/swust_plans/courses.json",
              "tools/swust_plans/courses_ocr0.json",
              "tools/swust_plans/courses_lower_split.json",
              "tools/swust_plans/courses_ocr.json"):
        if os.path.exists(p):
            srcs.extend(json.load(open(p, encoding="utf-8"))["plans"])

    # 这些「专业名」是解析噪音，不是真的专业：
    #   「本科」「版本科」——文件名里的通用词被当成了专业名
    #   「信息学院」——学院名，不是专业
    BAD = ("本科", "版本科", "各", "类", "学院", "专业", "培养", "方案", "各专业")

    written, seen = 0, {}
    for plan in srcs:
        major = fix_major((plan.get("major") or "").strip())
        if not major or len(major) < 2:
            continue
        if major in BAD or any(b == major for b in BAD):
            continue
        # 单份方案学分不可能超过 400（最多的核工程大类 342）
        if (plan.get("credits") or 0) > 400:
            continue
        ver = ver_of(plan.get("version"))
        key = f"{major}-{ver or 'unknown'}"
        # 同专业同版本有多份时，**先出现的赢**——srcs 已按来源可信度排好序：
        # 原生文本 > OCR-0 的 OTSL > rapidocr 的碎片行。
        #
        # 之前是按「课程数最多」取，结果 rapidocr 那份学分虚高（电气 229.8，
        # 真实约 195）却因为拆得碎、行数反而多，把 OCR-0 的 178.5 挤掉了。
        if key in seen:
            continue

        courses = []
        for c in plan["courses"]:
            nm = (c.get("name") or "").strip()
            if not nm:
                continue
            item = {
                "code": c.get("code"),
                "name": nm,
                "credit": c.get("credits"),
                "hours": c.get("hours"),
                "semester": c.get("semester"),
            }
            # isDegree 只有三态：true / false / 不知道（不写这个键）。
            # 写成 false 会把「这份方案没这一列」误当成「确认不是学位课」。
            if c.get("isDegree") is not None:
                item["isDegree"] = c["isDegree"]
            courses.append(item)
        if not courses:
            continue

        seen[key] = {
            "major": major,
            "college": COLLEGE.get(major),
            "version": ver,
            "totalCredits": round(sum(c["credit"] or 0 for c in courses), 2),
            "courses": courses,
        }

    used = set()
    for key, data in seen.items():
        base = re.sub(r'[\\/:*?"<>|]', "_", f"{data['major']}-{data['version'] or 'v0'}")
        name, n = base, 1
        while name in used:
            n += 1
            name = f"{base}-{n}"
        used.add(name)
        with open(os.path.join(OUT, name + ".json"), "w", encoding="utf-8") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
        written += 1

    # 同步 lib/school/degree_courses.dart 里的 _assetFiles 清单。
    #
    # Flutter 不支持目录枚举，42 个路径必须显式列出。手工维护必然出错——
    # v4.13.1 就翻过一次：重命名了某个文件、又重新导出了一遍，清单里还
    # 留着旧名字，于是 rootBundle.loadString 抛「Unable to load asset」，
    # 把整个测试套件卡死（异常发生在 await 之后，被当成 pending async）。
    sync_asset_manifest()

    print(f"写出 {written} 份方案到 {OUT}/")
    for key, data in sorted(seen.items(), key=lambda kv: -(kv[1]["totalCredits"] or 0))[:20]:
        print(f"  {data['major']:20s} {data['version'] or '-':6s} "
              f"{len(data['courses']):3d} 门 {data['totalCredits']:6.1f} 学分")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
