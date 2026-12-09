#!/usr/bin/env python3
"""合并模板语料与 CMPA-SLU 真实语料。

## 为什么必须混合

两边各有短板：

  模板语料   10 万条，覆盖广，但**不是真人说的**——
             分布和真实输入有差距，而且没有地点的多样性。
  CMPA-SLU   7803 条真实语料，但只有 138 条建日程，
             而且**完全没有地点槽位**（手机助手不关心去哪）。

单用任一边都会偏。混合后：
  * 真实语料的用词习惯、句式变化
  * 模板语料的地点覆盖和量级

## 配比

真实语料不能原样全用——7665 条 other 会把模型压成「什么都不做」。
所以按比例采样：

  create_event   模板 8 万 + CMPA 全部 138
  query_exam     模板 1 万
  other          模板 2 万 + CMPA 采样 1.5 万（重复以配平）
"""

import json
import os
import random
import sys


def load(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def main():
    rng = random.Random(42)

    syn_path = "tools/slu/data/synthetic.jsonl"
    cmpa_path = "tools/slu/data/cmpa_bio.jsonl"
    out = "tools/slu/data/merged.jsonl"

    if not os.path.exists(syn_path):
        print(f"缺 {syn_path}，先跑 gen_corpus.py", file=sys.stderr)
        return 1

    syn = load(syn_path)
    cmpa = load(cmpa_path) if os.path.exists(cmpa_path) else []
    print(f"模板语料 {len(syn)} 条")
    print(f"CMPA 语料 {len(cmpa)} 条")

    syn_ce = [r for r in syn if r["intent"] == "create_event"]
    syn_qe = [r for r in syn if r["intent"] == "query_exam"]
    syn_ot = [r for r in syn if r["intent"] == "other"]

    cmpa_ce = [r for r in cmpa if r["intent"] == "create_event"]
    cmpa_ot = [r for r in cmpa if r["intent"] == "other"]

    print(f"  模板: create_event={len(syn_ce)} query_exam={len(syn_qe)} other={len(syn_ot)}")
    print(f"  CMPA: create_event={len(cmpa_ce)} other={len(cmpa_ot)}")

    # 配比原则：真实语料权重更高。
    #
    # 模板语料 10 万条是合成的，分布和真人输入有差距——量大但价值低。
    # CMPA 7803 条是真实用户说的，价值高。所以把模板降采样，
    # 让真实语料占到 30% 左右。
    #
    # 模板降采样：
    #   create_event  66304 → 24000
    #   query_exam    11315 → 6000
    #   other         22381 → 6000
    rng.shuffle(syn_ce)
    rng.shuffle(syn_qe)
    rng.shuffle(syn_ot)
    syn_ce = syn_ce[:24000]
    syn_qe = syn_qe[:6000]
    syn_ot = syn_ot[:6000]

    # CMPA 全用，不降采样——每一条都是真实用户说的。
    #
    # create_event 只有 138 条，重复 5 倍提高存在感，
    # 否则被 2.4 万条模板淹没。
    cmpa_ce_x5 = cmpa_ce * 5

    merged = syn_ce + syn_qe + syn_ot + cmpa_ce_x5 + cmpa_ot
    rng.shuffle(merged)

    # 按文本去重（同一条可能既来自模板又来自 CMPA）
    seen = set()
    uniq = []
    for r in merged:
        key = (r["text"], r["intent"])
        if key in seen:
            continue
        seen.add(key)
        uniq.append(r)

    print(f"\n合并后 {len(uniq)} 条")

    with open(out, "w", encoding="utf-8") as f:
        for r in uniq:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")

    from collections import Counter
    intents = Counter(r["intent"] for r in uniq)
    labels = Counter(s[2] for r in uniq for s in r["slots"])
    print(f"意图: {dict(intents)}")
    print(f"槽位: {dict(labels)}")
    print(f"→ {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
