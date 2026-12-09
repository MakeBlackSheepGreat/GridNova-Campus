#!/usr/bin/env python3
"""训一个中文日程的意图+槽位联合模型。

## 为什么这条路比 LLM 靠谱

查过 BFCL v3 完整榜单：**1B 以下的模型，工具调用准确率天花板 50%**。
Qwen3-0.6B 46.4、LFM2.5-350M 44.1、Gemma 3 1B 只有 16.6。
CMPA-SLU（中文手机助手基准）显示 7B 的槽位 F1 也只有 86%。

**换 LLM 换不出质变。** 但意图分类 + 槽位标注是**判别式任务**，
不需要生成，15.8M 参数的 TinyBERT 就够，而且又快又小。

## 任务

    输入  明天下午三点去二食堂吃饭
    输出  intent=create_event
          slots 明天[TIME] 下午[TIME] 三点[TIME] 二食堂[PLACE] 吃饭[ACTION]

## 结构

TinyBERT 编码器 + 两个头：
    * 意图头：CLS 池化 → 2 分类
    * 槽位头：逐字 → 9 分类（BIO）

两个 loss 相加，联合训练。

## 用法

    python tools/slu/train.py                    # 训练 + 导出 ONNX
    python tools/slu/train.py --dry-run          # 只检查数据
    python tools/slu/train.py --epochs 3         # 快速试跑
"""

import argparse
import json
import os
import sys
import time
from collections import Counter

import numpy as np

LABELS = ["O", "B-TIME", "I-TIME", "B-PLACE", "I-PLACE",
          "B-ACTION", "I-ACTION", "B-REMIND", "I-REMIND"]
LABEL2ID = {l: i for i, l in enumerate(LABELS)}
ID2LABEL = {i: l for l, i in LABEL2ID.items()}

INTENTS = ["create_event", "query_exam", "other"]
INTENT2ID = {x: i for i, x in enumerate(INTENTS)}
ID2INTENT = {i: x for x, i in INTENT2ID.items()}


def load(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def to_bio(text, slots):
    """字符区间 → 逐字 BIO 标签。

    中文按字切分：BERT 的中文 tokenizer 本来就是字级的，不需要分词。
    """
    tags = ["O"] * len(text)
    for start, end, label in slots:
        for i in range(start, min(end, len(text))):
            tags[i] = ("B-" if i == start else "I-") + label
    return tags


def split(rows, dev_ratio=0.1, test_ratio=0.1, seed=42):
    rng = np.random.RandomState(seed)
    idx = rng.permutation(len(rows))
    n = len(rows)
    n_test = int(n * test_ratio)
    n_dev = int(n * dev_ratio)
    return ([rows[i] for i in idx[n_test + n_dev:]],
            [rows[i] for i in idx[n_test:n_test + n_dev]],
            [rows[i] for i in idx[:n_test]])


def stats(rows, name):
    intents = Counter(r["intent"] for r in rows)
    labels = Counter()
    for r in rows:
        for t in to_bio(r["text"], r["slots"]):
            labels[t] += 1
    print(f"[{name}] {len(rows)} 条  意图={dict(intents)}")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", default="tools/slu/data/synthetic.jsonl")
    ap.add_argument("--out", default="tools/slu/out")
    ap.add_argument("--epochs", type=int, default=5)
    ap.add_argument("--batch", type=int, default=64)
    ap.add_argument("--lr", type=float, default=5e-5)
    ap.add_argument("--max-len", type=int, default=48)
    ap.add_argument("--model", default="ckiplab/bert-tiny-chinese")
    ap.add_argument("--dry-run", action="store_true")
    args = ap.parse_args()

    if not os.path.exists(args.data):
        print(f"找不到语料：{args.data}", file=sys.stderr)
        print("先跑：python tools/slu/gen_corpus.py 100000", file=sys.stderr)
        return 1

    rows = load(args.data)
    print(f"载入 {len(rows)} 条")
    train, dev, test = split(rows)
    stats(train, "train")
    stats(dev, "dev")
    stats(test, "test")

    if args.dry_run:
        print("\n--dry-run，只检查数据。")
        for r in test[:3]:
            tags = to_bio(r["text"], r["slots"])
            pairs = [f"{c}/{t}" for c, t in zip(r["text"], tags) if t != "O"]
            print(f"  {r['text']}  →  {' '.join(pairs)}")
        return 0

    # ── 依赖 ──
    try:
        import torch
        import torch.nn as nn
        from torch.utils.data import Dataset, DataLoader
        from transformers import AutoTokenizer, AutoModel, AutoConfig
    except ImportError as e:
        print(f"\n缺依赖：{e}", file=sys.stderr)
        print("pip install torch transformers onnx onnxruntime", file=sys.stderr)
        return 1

    device = torch.device("cuda" if torch.cuda.is_available() else "cpu")
    print(f"\n设备：{device}")

    print(f"载入编码器 {args.model} …")
    tokenizer = AutoTokenizer.from_pretrained(args.model)
    config = AutoConfig.from_pretrained(args.model)
    hidden = config.hidden_size
    print(f"  hidden={hidden}  layers={config.num_hidden_layers}")

    class JointDataset(Dataset):
        def __init__(self, items):
            self.items = items

        def __len__(self):
            return len(self.items)

        def __getitem__(self, i):
            r = self.items[i]
            text = r["text"]
            tags = to_bio(text, r["slots"])
            enc = tokenizer(
                text, max_length=args.max_len, padding="max_length",
                truncation=True, return_tensors=None,
            )
            # 把字符级 BIO 对齐到 token 级。
            #
            # 中文 BERT 基本是一字一 token，但 [CLS]/[SEP] 和个别
            # 生僻字会被切开，所以不能直接按 index 对。
            word_ids = enc.word_ids() if hasattr(enc, "word_ids") else None
            label_ids = []
            if word_ids is None:
                # 退化路径：按 token 顺序对（中文够用）
                ids = enc["input_ids"]
                for j, tok in enumerate(ids):
                    if j == 0 or j >= len(tags) + 1:
                        label_ids.append(-100)
                    else:
                        label_ids.append(LABEL2ID[tags[j - 1]])
            else:
                prev = None
                for w in word_ids:
                    if w is None or w == prev:
                        label_ids.append(-100)
                    else:
                        label_ids.append(LABEL2ID[tags[w]]
                                          if w < len(tags) else -100)
                    prev = w

            label_ids = label_ids[:args.max_len]
            label_ids += [-100] * (args.max_len - len(label_ids))

            return {
                "input_ids": torch.tensor(enc["input_ids"], dtype=torch.long),
                "attention_mask": torch.tensor(enc["attention_mask"],
                                               dtype=torch.long),
                "slot_labels": torch.tensor(label_ids, dtype=torch.long),
                "intent": torch.tensor(INTENT2ID[r["intent"]],
                                       dtype=torch.long),
            }

    class JointModel(nn.Module):
        def __init__(self):
            super().__init__()
            self.encoder = AutoModel.from_pretrained(args.model)
            self.drop = nn.Dropout(0.1)
            self.intent_head = nn.Linear(hidden, len(INTENTS))
            self.slot_head = nn.Linear(hidden, len(LABELS))

        def forward(self, input_ids, attention_mask):
            out = self.encoder(input_ids=input_ids,
                               attention_mask=attention_mask)
            seq = self.drop(out.last_hidden_state)
            pooled = self.drop(out.last_hidden_state[:, 0])
            return self.intent_head(pooled), self.slot_head(seq)

    model = JointModel().to(device)
    n_param = sum(p.numel() for p in model.parameters())
    print(f"参数量 {n_param/1e6:.1f}M")

    train_dl = DataLoader(JointDataset(train), batch_size=args.batch,
                          shuffle=True, num_workers=0)
    dev_dl = DataLoader(JointDataset(dev), batch_size=args.batch,
                        num_workers=0)

    opt = torch.optim.AdamW(model.parameters(), lr=args.lr)
    ce = nn.CrossEntropyLoss(ignore_index=-100)
    ce_intent = nn.CrossEntropyLoss()

    best_f1 = 0.0
    os.makedirs(args.out, exist_ok=True)

    for epoch in range(1, args.epochs + 1):
        model.train()
        t0 = time.time()
        total_loss = 0.0
        for batch in train_dl:
            ids = batch["input_ids"].to(device)
            mask = batch["attention_mask"].to(device)
            slot_y = batch["slot_labels"].to(device)
            intent_y = batch["intent"].to(device)

            intent_logits, slot_logits = model(ids, mask)
            loss = (ce(slot_logits.view(-1, len(LABELS)), slot_y.view(-1))
                    + ce_intent(intent_logits, intent_y))

            opt.zero_grad()
            loss.backward()
            opt.step()
            total_loss += loss.item()

        # ── 验证 ──
        model.eval()
        tp = fp = fn = 0
        intent_ok = 0
        intent_n = 0
        with torch.no_grad():
            for batch in dev_dl:
                ids = batch["input_ids"].to(device)
                mask = batch["attention_mask"].to(device)
                slot_y = batch["slot_labels"]
                intent_y = batch["intent"].to(device)

                intent_logits, slot_logits = model(ids, mask)
                pred = slot_logits.argmax(-1).cpu().numpy()
                gold = slot_y.numpy()

                intent_ok += (intent_logits.argmax(-1) == intent_y).sum().item()
                intent_n += len(intent_y)

                for p_row, g_row in zip(pred, gold):
                    for p, g in zip(p_row, g_row):
                        if g == -100:
                            continue
                        if p != 0 and g != 0:
                            if p == g:
                                tp += 1
                            else:
                                fp += 1
                                fn += 1
                        elif p != 0 and g == 0:
                            fp += 1
                        elif p == 0 and g != 0:
                            fn += 1

        prec = tp / (tp + fp) if tp + fp else 0.0
        rec = tp / (tp + fn) if tp + fn else 0.0
        f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
        acc = intent_ok / intent_n if intent_n else 0.0

        print(f"epoch {epoch}  loss={total_loss/len(train_dl):.4f}  "
              f"意图准确率={acc:.4f}  槽位F1={f1:.4f}  "
              f"{time.time()-t0:.0f}s")

        if f1 > best_f1:
            best_f1 = f1
            torch.save(model.state_dict(), f"{args.out}/best.pt")
            tokenizer.save_pretrained(args.out)
            print(f"  ↑ 保存（F1 {f1:.4f}）")

    print(f"\n最佳槽位 F1 = {best_f1:.4f}")
    print(f"权重 → {args.out}/best.pt")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
