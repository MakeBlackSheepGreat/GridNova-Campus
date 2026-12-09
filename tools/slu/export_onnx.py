#!/usr/bin/env python3
"""导出 ONNX 并量化到 int8。

Flutter 侧用 onnxruntime 加载，不需要 torch。
"""

import os
import sys

import torch
import torch.nn as nn
from transformers import AutoTokenizer, AutoModel, AutoConfig

LABELS = ["O", "B-TIME", "I-TIME", "B-PLACE", "I-PLACE",
          "B-ACTION", "I-ACTION", "B-REMIND", "I-REMIND"]
INTENTS = ["create_event", "query_exam", "other"]


class JointModel(nn.Module):
    def __init__(self, base, hidden):
        super().__init__()
        self.encoder = AutoModel.from_pretrained(base)
        self.drop = nn.Dropout(0.1)
        self.intent_head = nn.Linear(hidden, len(INTENTS))
        self.slot_head = nn.Linear(hidden, len(LABELS))

    def forward(self, input_ids, attention_mask):
        out = self.encoder(input_ids=input_ids,
                           attention_mask=attention_mask)
        seq = self.drop(out.last_hidden_state)
        pooled = self.drop(out.last_hidden_state[:, 0])
        return self.intent_head(pooled), self.slot_head(seq)


def main():
    base = "tools/slu/base"
    ckpt = "tools/slu/out/best.pt"
    out = "tools/slu/out"
    if not os.path.exists(ckpt):
        print("先训练", file=sys.stderr)
        return 1

    config = AutoConfig.from_pretrained(base)
    model = JointModel(base, config.hidden_size)
    model.load_state_dict(torch.load(ckpt, map_location="cpu"))
    model.eval()

    tok = AutoTokenizer.from_pretrained(base)
    tok.save_pretrained(out)

    dummy = tok("明天下午三点开会", return_tensors="pt", max_length=48,
                padding="max_length", truncation=True)

    onnx_path = f"{out}/model.onnx"
    torch.onnx.export(
        model,
        (dummy["input_ids"], dummy["attention_mask"]),
        onnx_path,
        input_names=["input_ids", "attention_mask"],
        output_names=["intent_logits", "slot_logits"],
        dynamic_axes={
            "input_ids": {0: "batch", 1: "seq"},
            "attention_mask": {0: "batch", 1: "seq"},
            "intent_logits": {0: "batch"},
            "slot_logits": {0: "batch", 1: "seq"},
        },
        opset_version=17,
    )
    size = os.path.getsize(onnx_path) / 1048576
    print(f"ONNX → {onnx_path}  {size:.1f} MB")

    # int8 动态量化
    try:
        from onnxruntime.quantization import quantize_dynamic, QuantType
        q_path = f"{out}/model.int8.onnx"
        quantize_dynamic(onnx_path, q_path, weight_type=QuantType.QInt8)
        qsize = os.path.getsize(q_path) / 1048576
        print(f"int8 → {q_path}  {qsize:.1f} MB")
    except ImportError:
        print("跳过量化（缺 onnxruntime）")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
