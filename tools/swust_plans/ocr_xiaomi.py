#!/usr/bin/env python3
"""用 Xiaomi-OCR-0 把培养方案 PDF 转成 OTSL 结构化文本。

## 为什么再加一条 OCR 路线

已有的 rapidocr（ocr_plans.py）够快——7.5 秒一页，但它输出的是**碎片化的
行**：表格每个单元格一行，顺序还乱，合并单元格的信息彻底丢失。课程表要
按列对齐就得靠猜。

Xiaomi-OCR-0 是小米开源的 0.8B 文档理解模型（Qwen3.5 VL 架构），输出
**OTSL**（表格结构标记语言）：

    <fcel>课程名称<fcel>学分<fcel>学时<nl>
    <fcel>入学教育<fcel>0.5<fcel>8<nl>

    fcel = 新单元格  ecel = 空单元格  lcel = 横向合并
    ucel = 纵向合并  xcel = 跨行列  nl = 换行

合并单元格保住了，结构直接能解析。代价是慢：一页 60-100 秒（RTX 5060，
bf16），比 rapidocr 慢十倍左右。

所以分工：**rapidocr 全量粗扫，OCR-0 只啃表格页和扫描件**。

## 用法

    python tools/swust_plans/ocr_xiaomi.py \\
        --pdf raw/某方案.pdf --out out.json --pages 9-14

    python tools/swust_plans/ocr_xiaomi.py --pdf raw/某方案.pdf --out out.json  # 全本

模型默认从 ~/models/models/xiaomi-research--Xiaomi-OCR-0/snapshots/master 读，
可用 --model 覆盖。
"""

import argparse
import json
import os
import sys
import time

os.environ.setdefault("NO_PROXY", "*")

import pymupdf  # noqa: E402
import torch  # noqa: E402
from PIL import Image  # noqa: E402
from transformers import AutoModelForImageTextToText, AutoProcessor  # noqa: E402

DEFAULT_MODEL = os.path.expanduser(
    "~/models/models/xiaomi-research--Xiaomi-OCR-0/snapshots/master"
)

PROMPT = (
    "Extract all information from the main body of the document image and represent it "
    "in markdown format, ignoring headers and footers. Tables should be expressed in OTSL "
    "format, formulas in the document should be represented using LATEX format, and the "
    "parsing should be organized according to the reading order."
)


def parse_range(spec: str, total: int):
    if not spec:
        return list(range(total))
    out = []
    for part in spec.split(","):
        part = part.strip()
        if "-" in part:
            a, b = part.split("-", 1)
            out.extend(range(int(a) - 1, int(b)))
        elif part:
            out.append(int(part) - 1)
    return [i for i in out if 0 <= i < total]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--pdf", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--model", default=DEFAULT_MODEL)
    ap.add_argument("--pages", default="")
    ap.add_argument("--zoom", type=float, default=2.0)
    ap.add_argument("--max-new-tokens", type=int, default=3072)
    args = ap.parse_args()

    if not os.path.isdir(args.model):
        print("找不到模型目录:", args.model, file=sys.stderr)
        return 1

    dev = "cuda" if torch.cuda.is_available() else "cpu"
    print(f"加载模型（{dev}）…", flush=True)
    t0 = time.time()
    proc = AutoProcessor.from_pretrained(args.model)
    model = AutoModelForImageTextToText.from_pretrained(
        args.model, dtype=torch.bfloat16 if dev == "cuda" else torch.float32,
        device_map=dev,
    )
    print("加载耗时 %.1fs" % (time.time() - t0), flush=True)

    doc = pymupdf.open(args.pdf)
    idxs = parse_range(args.pages, doc.page_count)

    # 断点续跑。563 页要十几个小时，中途被杀或断电是常态——
    # 不读回已完成的页就会从头再来一遍。
    pages = {}
    if os.path.exists(args.out):
        try:
            prev = json.load(open(args.out, encoding="utf-8"))
            if prev.get("pdf") == os.path.basename(args.pdf):
                pages = prev.get("pages", {})
                print(f"续跑：已有 {len(pages)} 页，跳过", flush=True)
        except Exception:
            pages = {}

    def flush():
        with open(args.out, "w", encoding="utf-8") as f:
            json.dump({"pdf": os.path.basename(args.pdf), "model": "Xiaomi-OCR-0",
                       "format": "otsl", "pages": pages}, f, ensure_ascii=False, indent=1)

    print(f"共 {doc.page_count} 页，处理 {len(idxs)} 页", flush=True)
    t1 = time.time()
    todo = [i for i in idxs if str(i + 1) not in pages]
    print(f"待处理 {len(todo)} 页（共 {len(idxs)}）", flush=True)

    for n, i in enumerate(todo, 1):
        pix = doc[i].get_pixmap(matrix=pymupdf.Matrix(args.zoom, args.zoom))
        img = Image.frombytes("RGB", (pix.width, pix.height), pix.samples)

        msgs = [{"role": "user", "content": [{"type": "image"},
                                             {"type": "text", "text": PROMPT}]}]
        text = proc.apply_chat_template(msgs, add_generation_prompt=True, tokenize=False)
        inputs = proc(text=[text], images=[img], return_tensors="pt").to(model.device)

        with torch.no_grad():
            out = model.generate(**inputs, max_new_tokens=args.max_new_tokens, do_sample=False)
        res = proc.decode(out[0][inputs["input_ids"].shape[1]:], skip_special_tokens=True)
        pages[str(i + 1)] = res
        flush()

        el = time.time() - t1
        print(f"  {n}/{len(idxs)}  p{i+1}  {len(res)} 字  "
              f"已用 {el:.0f}s  预计剩余 {el / n * (len(idxs) - n):.0f}s", flush=True)

    doc.close()
    print("写入", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
