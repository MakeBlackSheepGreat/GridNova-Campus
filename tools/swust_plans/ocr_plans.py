#!/usr/bin/env python3
"""把合订本培养方案 PDF 转成文本。

## 为什么必须 OCR

学校发的培养方案合订本（如「本科人才培养方案2024--下册」）文本层是坏的：
字体用了自定义 CID 且没有 ToUnicode 表。pymupdf / pdfplumber / pdfminer
三个库提取出来全是 U+FFFD 替换字符，信息在提取那一刻就丢了，靠编码转换
（latin-1 → gbk 之类）救不回来。

只能渲染成图再 OCR。

## 用法

    python tools/swust_plans/ocr_plans.py --pdf 下册.pdf --out out.json
    python tools/swust_plans/ocr_plans.py --pdf 下册.pdf --pages 10-30 --out part.json

--pages 用 1 基页码（和 PDF 阅读器显示的一致），不传就是全本。

## 输出

    {
      "pdf": "下册.pdf",
      "pages": { "10": ["行1", "行2", ...], ... }
    }

按行保存，不做表格重建——表格结构在 OCR 后是散的，重建要按具体版式写
规则，不同学院还不一样。先拿到文本，后续按需解析。
"""

import argparse
import json
import os
import sys
import time

import numpy as np
import pymupdf
from rapidocr_onnxruntime import RapidOCR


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
    ap.add_argument("--out", default=None)
    ap.add_argument("--pages", default="")
    ap.add_argument("--zoom", type=float, default=2.2, help="渲染倍率，2.2 足够表格")
    args = ap.parse_args()

    if not os.path.exists(args.pdf):
        print("找不到 PDF:", args.pdf, file=sys.stderr)
        return 1

    doc = pymupdf.open(args.pdf)
    idxs = parse_range(args.pages, doc.page_count)
    ocr = RapidOCR()
    pages = {}
    out = args.out or (os.path.splitext(args.pdf)[0] + ".ocr.json")

    def flush():
        # 边跑边落盘：563 页要 45 分钟，中途崩了或被杀，前面白做。
        with open(out, "w", encoding="utf-8") as f:
            json.dump(
                {"pdf": os.path.basename(args.pdf), "pages": pages},
                f,
                ensure_ascii=False,
                indent=1,
            )

    print(f"共 {doc.page_count} 页，本次处理 {len(idxs)} 页", flush=True)
    t0 = time.time()
    for n, i in enumerate(idxs, 1):
        pix = doc[i].get_pixmap(matrix=pymupdf.Matrix(args.zoom, args.zoom))
        img = np.frombuffer(pix.samples, dtype=np.uint8).reshape(
            pix.height, pix.width, pix.n
        )
        if pix.n == 4:
            img = img[:, :, :3]
        res, _ = ocr(img)
        pages[str(i + 1)] = [t for _, t, _ in (res or [])]
        if n % 10 == 0 or n == len(idxs):
            flush()
            el = time.time() - t0
            print(
                f"  {n}/{len(idxs)}  已用 {el:.0f}s  预计剩余 {el / n * (len(idxs) - n):.0f}s",
                flush=True,
            )
    doc.close()
    flush()
    print("写入", out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
