# -*- coding: utf-8 -*-
"""检查 sheet 数据消息里每个 cell 元素的字段组成，判断行列定位方式。"""
import sys
sys.path.insert(0, ".")
from pb_dump import try_parse, printable

data = open("block0.pb", "rb").read()
top = try_parse(data)

def walk(buf, path, depth=0, target_depth=3):
    parsed = try_parse(buf)
    if parsed is None:
        return
    for field, wt, val in parsed:
        p = path + [(field, wt, len(val) if isinstance(val, bytes) else val)]
        if wt == 2 and isinstance(val, bytes):
            sub = try_parse(val)
            if sub is not None and depth < target_depth:
                print("  " * depth + f"[{field}] msg({len(val)}) @{p}")
                walk(val, p, depth + 1, target_depth)
            elif len(val) == 1993:
                pass

# 找到长度为 1993 的 field-5 消息
def find_msg(buf, want_len, path="root"):
    for field, wt, val in (try_parse(buf) or []):
        if wt == 2 and isinstance(val, bytes):
            if len(val) == want_len:
                print(f"FOUND len={want_len} at {path}.{field}")
                return val
            r = find_msg(val, want_len, f"{path}.{field}")
            if r is not None:
                return r
    return None

target = find_msg(data, 1993)
if target is None:
    print("not found; listing field-5 message lengths")
    raise SystemExit

cells = try_parse(target)
print("children:", len(cells))
from collections import Counter
print("field histogram:", Counter(f for f, w, v in cells))
print("\nfirst 25 children:")
for i, (field, wt, val) in enumerate(cells[:25]):
    if wt == 2:
        sub = try_parse(val)
        desc = []
        if sub:
            for f2, w2, v2 in sub:
                if w2 == 2:
                    s = printable(v2)
                    desc.append(f"[{f2}]={'%r' % s if s else v2.hex()}")
                else:
                    desc.append(f"[{f2}]wt{w2}={v2}")
        else:
            s = printable(val)
            desc.append(repr(s) if s else val.hex())
        print(f"  #{i} [{field}] len={len(val)} :: " + " ".join(desc))
    else:
        print(f"  #{i} [{field}] wt{wt}={val}")
