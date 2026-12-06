# -*- coding: utf-8 -*-
"""从 opendoc 响应里解出 block_datas.related_sheet，dump 其 protobuf 结构。"""
import json, re, sys, base64, zlib, gzip, urllib.request

HAR = r"C:\Users\876762330\Desktop\docs.qq.com.har"


def load_har_obj():
    raw = json.load(open(HAR, encoding="utf-8"))
    for e in raw["log"]["entries"]:
        if "dop-api/opendoc" in e["request"]["url"]:
            t = e["response"]["content"]["text"]
            return json.loads(t[t.find("(") + 1:t.rfind(")")])
    raise SystemExit("opendoc entry not found in HAR")


def unb64z(b64):
    data = base64.b64decode(b64 + "=" * ((4 - len(b64) % 4) % 4))
    if data[:2] in (b"\x78\x01", b"\x78\x9c", b"\x78\xda"):
        return zlib.decompress(data)
    return zlib.decompress(data, -15)


if __name__ == "__main__":
    o = load_har_obj()
    t = o["clientVars"]["collab_client_vars"]["initialAttributedText"]["text"][0]
    blocks = t["block_datas"]
    print("blocks:", len(blocks))
    for i, b in enumerate(blocks):
        print(f"block[{i}] rows<={b.get('end_row_index')} cols<={b.get('end_col_index')} "
              f"keys={list(b.keys())}")
    b0 = blocks[0]
    payload = unb64z(b0["related_sheet"])
    open("block0.pb", "wb").write(payload)
    print("block0 pb bytes:", len(payload))
    s = payload.decode("utf-8", "replace")
    for k in ("序号", "提交日期", "年少血热", "课表默认显示"):
        print(f"  hit {k}: {s.count(k)}")
    attrs = t.get("attribs")
    print("attribs:", json.dumps(attrs, ensure_ascii=False)[:200] if attrs else None)
    mut = t.get("wbMutationMsg")
    print("wbMutationMsg:", (mut[:100] if isinstance(mut, str) else mut))
