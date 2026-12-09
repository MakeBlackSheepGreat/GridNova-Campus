#!/usr/bin/env python3
"""把 CMPA-SLU 转成我们的 BIO 格式。

## 为什么用这个数据集

CMPA-SLU 是 EMNLP 2026 的中文手机助手 SLU 基准，7820 条真实用户输入，
247 个意图、74 个槽位。它的价值在于：

  1. **真实语料**，不是模板生成的——这正是我们最缺的；
  2. 有 1133 条「其他意图」，是天然的负样本；
  3. 日程/闹钟相关的 434 条里，时间表达极其丰富：
     「明天中午十二点」「下周三下午4点」「2023年12月25日下午四点」
     「周末8点」「每天下午三点半」「10月10日下午三点」……

## 格式差异

CMPA-SLU 是生成式标注：

    input:  请把今天下午四点的瑜伽课改到六点
    output: 修改日程: [时间: 今天下午六点, 事件: 瑜伽课]

我们的是 BIO：

    {"text": ..., "intent": ..., "slots": [[start, end, label], ...]}

所以要做两件事：
  1. 意图映射（247 → 我们的 3 类）
  2. 槽位值在原文里定位（值可能是改写过的时间，如「六点」→「今天下午六点」）
"""

import json
import os
import re
import sys

# ── 意图映射 ────────────────────────────────────────────────
#
# 我们只关心三类：建日程、查考试、其他。
#
# 「设置闹钟」和「设置日程」都归到 create_event——对用户来说都是
# 「提醒我某件事」，没必要分。
#
# 「查询日程」「查询闹钟」归 other——我们这个应用不支持查询，
# 与其让它误判成建日程，不如明确说不支持。
INTENT_MAP = {
    "设置日程": "create_event",
    "设置闹钟": "create_event",
    "打开闹钟": "create_event",      # 「帮我激活早上八点半的闹钟」实际是要建
    "查询日程": "other",
    "查询闹钟": "other",
    "修改日程": "other",             # 不支持改，先归 other
    "删除日程": "other",
    "关闭闹钟": "other",
    "删除闹钟": "other",
    "倒计时": "other",
    "设置日期时间": "other",
}

# 槽位名映射。CMPA-SLU 用「时间/事件/起始时间」，我们统一成 TIME/ACTION。
SLOT_MAP = {
    "时间": "TIME",
    "起始时间": "TIME",
    "事件": "ACTION",
}

# 这个数据集里没有地点槽位（手机助手场景不关心去哪），
# 所以 PLACE 只能靠我们自己补。


def parse_output(out):
    """解析 '修改日程: [时间: 今天下午六点, 事件: 瑜伽课]'。"""
    m = re.match(r"^([^:：]+)[:：]\s*\[(.*)\]\s*$", out.strip())
    if not m:
        return None, []
    intent = m.group(1).strip()
    body = m.group(2).strip()
    slots = []
    if body:
        for part in body.split(","):
            part = part.strip()
            if not part:
                continue
            mm = re.match(r"^([^:：]+)[:：]\s*(.+)$", part)
            if mm:
                slots.append((mm.group(1).strip(), mm.group(2).strip()))
    return intent, slots


def locate(text, value):
    """在原文里定位槽位值。

    值可能和原文不完全一致——数据集里有些值是被改写过的
    （「六点」写成「今天下午六点」）。所以按长度从长到短试，
    找到最长的能匹配上的子串。
    """
    if value in text:
        i = text.find(value)
        return i, i + len(value)

    # 逐级缩短：去掉日期前缀、时段前缀
    candidates = [value]
    for pref in ("今天", "明天", "后天", "大后天", "昨天", "今晚", "明早",
                 "上午", "下午", "中午", "晚上", "凌晨", "早上"):
        if value.startswith(pref):
            candidates.append(value[len(pref):])

    for c in candidates:
        if c and c in text:
            i = text.find(c)
            return i, i + len(c)
    return None


def convert(rows):
    out = []
    stat = {"keep": 0, "no_intent": 0, "no_slot": 0}

    for r in rows:
        text = (r.get("input") or "").strip()
        if not text:
            continue

        raw_intent, raw_slots = parse_output(r.get("output", ""))
        if raw_intent is None:
            stat["no_intent"] += 1
            continue

        # 「其他意图」直接是负样本
        if raw_intent == "其他意图":
            out.append({"text": text, "intent": "other", "slots": []})
            stat["keep"] += 1
            continue

        intent = INTENT_MAP.get(raw_intent)
        if intent is None:
            # 不在我们关心范围内的意图，当负样本——总比误判成建日程好
            out.append({"text": text, "intent": "other", "slots": []})
            stat["keep"] += 1
            continue

        spans = []
        for name, value in raw_slots:
            label = SLOT_MAP.get(name)
            if label is None:
                continue
            loc = locate(text, value)
            if loc is None:
                continue
            spans.append([loc[0], loc[1], label])

        # 重叠的槽位要去掉——BIO 不允许同一位置有两个标签
        spans.sort(key=lambda s: (s[0], -(s[1] - s[0])))
        clean = []
        last_end = -1
        for s in spans:
            if s[0] >= last_end:
                clean.append(s)
                last_end = s[1]

        if intent == "create_event" and not clean:
            stat["no_slot"] += 1
            continue

        out.append({"text": text, "intent": intent, "slots": clean})
        stat["keep"] += 1

    return out, stat


def main():
    src = "tools/slu/data/cmpa/full/Full_Category"
    out = "tools/slu/data/cmpa_bio.jsonl"

    all_rows = []
    for f in ("Train_Data_Full_Category.json",
              "Val_Data_Full_Category.json",
              "Test_Data_Full_Category.json"):
        p = os.path.join(src, f)
        if not os.path.exists(p):
            print(f"缺文件：{p}", file=sys.stderr)
            continue
        with open(p, encoding="utf-8") as fh:
            all_rows.extend(json.load(fh))

    print(f"载入 {len(all_rows)} 条")
    rows, stat = convert(all_rows)
    print(f"转换后 {len(rows)} 条  {stat}")

    # 去重
    seen = set()
    uniq = []
    for r in rows:
        if r["text"] in seen:
            continue
        seen.add(r["text"])
        uniq.append(r)
    print(f"去重后 {len(uniq)} 条")

    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "w", encoding="utf-8") as fh:
        for r in uniq:
            fh.write(json.dumps(r, ensure_ascii=False) + "\n")

    from collections import Counter
    intents = Counter(r["intent"] for r in uniq)
    labels = Counter(s[2] for r in uniq for s in r["slots"])
    print(f"意图: {dict(intents)}")
    print(f"槽位: {dict(labels)}")
    print(f"→ {out}")

    # 抽样
    print("\n=== 抽样 ===")
    for r in uniq[:5]:
        marks = " ".join(f"{r['text'][s:e]}[{lb}]" for s, e, lb in r["slots"])
        print(f"  [{r['intent']}] {r['text']}")
        print(f"      {marks or '(无槽位)'}")


if __name__ == "__main__":
    main()
