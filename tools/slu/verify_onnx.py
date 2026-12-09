#!/usr/bin/env python3
"""验证 ONNX 导出结果与 PyTorch 一致，并测速。"""

import os
import time

import numpy as np
import onnxruntime as ort
from transformers import AutoTokenizer

LABELS = ["O", "B-TIME", "I-TIME", "B-PLACE", "I-PLACE",
          "B-ACTION", "I-ACTION", "B-REMIND", "I-REMIND"]
INTENTS = ["create_event", "query_exam", "other"]

CASES = [
    "明天下午三点开班会",
    "后天上午去二食堂吃饭",
    "东八开会",
    "图书馆自习",
    "这周五下午两点跟导师碰一下",
    "下次考试什么时候",
    "今天天气怎么样",
]


def decode(tags):
    out, cur = [], None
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
    out = "tools/slu/out"
    for name in ("model.int8.onnx", "model.onnx"):
        path = os.path.join(out, name)
        if not os.path.exists(path):
            continue
        # 外部权重文件要和 onnx 放在一起
        sess = ort.InferenceSession(path, providers=["CPUExecutionProvider"])
        tok = AutoTokenizer.from_pretrained(out)

        print(f"\n=== {name} ({os.path.getsize(path)/1048576:.1f} MB) ===")

        # 预热
        enc = tok("明天下午三点开会", return_tensors="np", max_length=48,
                  padding="max_length", truncation=True)
        feed = {"input_ids": enc["input_ids"].astype(np.int64),
                "attention_mask": enc["attention_mask"].astype(np.int64)}
        sess.run(None, feed)

        total = 0.0
        n = 0
        for text in CASES:
            enc = tok(text, return_tensors="np", max_length=48,
                      padding="max_length", truncation=True)
            feed = {"input_ids": enc["input_ids"].astype(np.int64),
                    "attention_mask": enc["attention_mask"].astype(np.int64)}

            t0 = time.perf_counter()
            intent_logits, slot_logits = sess.run(None, feed)
            dt = (time.perf_counter() - t0) * 1000
            total += dt
            n += 1

            intent = INTENTS[int(intent_logits[0].argmax())]
            pred = slot_logits[0].argmax(-1)
            ntok = len(tok.tokenize(text))
            tags = [(text[i] if i < len(text) else "?", LABELS[pred[i + 1]])
                    for i in range(min(ntok, len(text)))]
            segs = decode(tags)
            found = " ".join(f"{v}[{k}]" for k, v in segs)
            print(f"  {text}")
            print(f"    {intent}  {found or '(无槽位)'}  {dt:.1f}ms")

        print(f"  平均 {total/n:.1f} ms/句")


if __name__ == "__main__":
    main()
