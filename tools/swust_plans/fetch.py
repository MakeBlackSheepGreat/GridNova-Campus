#!/usr/bin/env python3
"""按 colleges.json 下载各学院的培养方案。

当前环境到 *.swust.edu.cn 的 SSL 全部失败，这个脚本是给
「能访问学校站点」的环境（校园网 / VPN）准备的。

用法：
    python fetch.py --index colleges.json --out raw
"""
import argparse
import json
import os
import ssl
import sys
import urllib.request

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
      "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120 Safari/537.36")


def fetch(url: str, timeout: int = 45) -> bytes:
    # 学校站点用自签/中间证书的情况常见，跳过校验只为拿到内容。
    ctx = ssl.create_default_context()
    ctx.check_hostname = False
    ctx.verify_mode = ssl.CERT_NONE
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout, context=ctx) as r:
        return r.read()


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--index", required=True)
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    with open(args.index, encoding="utf-8") as f:
        index = json.load(f)

    os.makedirs(args.out, exist_ok=True)
    ok = fail = skip = 0

    for c in index["colleges"]:
        page = c.get("planPage")
        if not page:
            print(f"  skip {c['name']}（未定位方案页）")
            skip += 1
            continue
        try:
            body = fetch(page)
        except Exception as e:  # noqa: BLE001
            print(f"  FAIL {c['name']}: {e}")
            fail += 1
            continue

        dest = os.path.join(args.out, f"{c['id']}_planpage.html")
        with open(dest, "wb") as f:
            f.write(body)
        print(f"  OK   {c['name']} -> {dest} ({len(body)} bytes)")
        ok += 1

    print(f"\n完成：成功 {ok}，失败 {fail}，跳过 {skip}")
    print("下一步：从下载到的页面里找出 PDF 链接，再抓 PDF。")
    return 0 if fail == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
