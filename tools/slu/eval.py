#!/usr/bin/env python3
"""用真实口语测泛化能力。

训练集是模板生成的，F1 99.85% 说明不了什么——模型可能只是背下了
模板。这里用**完全没见过**的真实说法测，才看得出真实水平。

测试集故意包含：
  * 训练集里没有的动词、地点
  * 口语省略（「三食堂吃个饭」没有「去」）
  * 语序变化（「跟导师碰一下，周五下午两点」）
  * 模糊表达（「待会儿」「下周找个时间」）
"""

import json
import sys
import os

import numpy as np
import torch
import torch.nn as nn
from transformers import AutoTokenizer, AutoModel, AutoConfig

LABELS = ["O", "B-TIME", "I-TIME", "B-PLACE", "I-PLACE",
          "B-ACTION", "I-ACTION", "B-REMIND", "I-REMIND"]
INTENTS = ["create_event", "query_exam", "other"]

# 真实口语测试集。全部是训练集里没有的原句。
CASES = [
    # 常见
    "明天下午三点开班会",
    "后天上午去二食堂吃饭",
    "下周三之前把实验报告交了",
    "这周五下午两点跟导师碰一下",
    "明早八点图书馆占座",
    "晚上七点半去操场跑步",
    "下周一上午十点交作业",
    "今晚九点宿舍楼下集合",
    "周三中午和室友聚餐",
    # 口语省略
    "三食堂吃个饭",
    "东八开会",
    "图书馆自习",
    "操场跑步",
    # 语序倒装
    "跟导师碰一下，周五下午两点",
    "把材料交了，下周一之前",
    # 带提醒
    "提醒我十分钟后取快递",
    "明天下午两点开会提前半小时提醒",
    # 模糊
    "待会儿去开个会",
    "下周找个时间去教务处",
    "月底前把论文初稿写完",
    # 查考试
    "下次考试什么时候",
    "高数期末考是哪天",
    "操作系统考试在哪考",
    # 非日程
    "今天天气怎么样",
    "你好",
]


class JointModel(nn.Module):
    def __init__(self, model_path, hidden):
        super().__init__()
        self.encoder = AutoModel.from_pretrained(model_path)
        self.drop = nn.Dropout(0.1)
        self.intent_head = nn.Linear(hidden, len(INTENTS))
        self.slot_head = nn.Linear(hidden, len(LABELS))

    def forward(self, input_ids, attention_mask):
        out = self.encoder(input_ids=input_ids,
                           attention_mask=attention_mask)
        seq = self.drop(out.last_hidden_state)
        pooled = self.drop(out.last_hidden_state[:, 0])
        return self.intent_head(pooled), self.slot_head(seq)


def decode(tags):
    """BIO → 片段列表。"""
    out = []
    cur = None
    for ch, t in tags:
        if t.startswith("B-"):
            if cur:
                out.append(cur)
            cur = [t[2:], ch]
        elif t.startswith("I-") and cur and cur[0] == t[2:]:
            cur[1] += ch
        else:
            if cur:
                out.append(cur)
                cur = None
    if cur:
        out.append(cur)
    return out


def main():
    base = "tools/slu/base"
    ckpt = "tools/slu/out/best.pt"
    if not os.path.exists(ckpt):
        print("先训练：python tools/slu/train.py", file=sys.stderr)
        return 1

    config = AutoConfig.from_pretrained(base)
    hidden = config.hidden_size
    tokenizer = AutoTokenizer.from_pretrained(base)

    model = JointModel(base, hidden)
    model.load_state_dict(torch.load(ckpt, map_location="cpu"))
    model.eval()

    ok = 0
    for text in CASES:
        enc = tokenizer(text, max_length=48, padding="max_length",
                        truncation=True, return_tensors="pt")
        with torch.no_grad():
            intent_logits, slot_logits = model(enc["input_ids"],
                                               enc["attention_mask"])
        intent = INTENTS[intent_logits.argmax(-1).item()]
        pred = slot_logits.argmax(-1)[0].numpy()

        # 去掉特殊 token 的位置
        n = len(tokenizer.tokenize(text))
        tags = [(text[i] if i < len(text) else "?", LABELS[pred[i + 1]])
                for i in range(min(n, len(text)))]
        segs = decode(tags)
        found = " ".join(f"{v}[{k}]" for k, v in segs)
        hit = "OK  " if segs else "MISS"
        if segs:
            ok += 1
        print(f"{hit} {text}")
        print(f"    {intent}  {found if found else '(无槽位)'}")

    print(f"\n有槽位输出：{ok}/{len(CASES)}")


if __name__ == "__main__":
    raise SystemExit(main())
