#!/usr/bin/env python3
"""从各学院首页自动发现「培养方案」栏目。

手动一个个试域名和路径太慢，而且不少学院把方案藏在二级栏目里。
这个脚本抓首页（以及几个常见的教育栏目页），找锚文本命中
「培养方案 / 培养计划 / 本科培养」的链接，输出候选。

    python tools/swust_plans/discover.py --out tools/swust_plans/sites.json
"""

import argparse
import json
import re
import sys
from urllib.parse import urljoin, urlparse

import requests
import urllib3

urllib3.disable_warnings()

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/120.0 Safari/537.36")

HOSTS = [
    "clxy", "hzxy", "info", "smse", "civil", "cs", "smp", "life", "flc",
    "nd", "law", "tiyu", "yyjs", "marxism", "em", "sem", "wxy", "med",
    "aero", "sky", "jwc",
]

KEY = ("培养方案", "培养计划", "本科培养", "方案")

LINK = re.compile(r"""<a[^>]+href=["']([^"']+)["'][^>]*>(.*?)</a>""", re.I | re.S)
TAG = re.compile(r"<[^>]+>")


def s() -> requests.Session:
    x = requests.Session()
    x.trust_env = False
    x.headers.update({"User-Agent": UA})
    return x


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    args = ap.parse_args()

    sess = s()
    found = {}
    for h in HOSTS:
        base = f"https://{h}.swust.edu.cn"
        try:
            r = sess.get(base, verify=False, timeout=20)
            if r.status_code != 200:
                print(f"  {h:10s} http {r.status_code}")
                continue
        except Exception as e:
            print(f"  {h:10s} {type(e).__name__}")
            continue
        r.encoding = r.apparent_encoding or "utf-8"
        cands = []
        for href, inner in LINK.findall(r.text):
            t = TAG.sub("", inner).strip()
            if not t or len(t) > 20:
                continue
            if any(k in t for k in ("培养方案", "培养计划")):
                u = urljoin(base, href)
                if u not in cands:
                    cands.append(u)
        found[h] = cands
        print(f"  {h:10s} {len(cands)} 个候选")
        for u in cands[:4]:
            print(f"             {u}")

    with open(args.out, "w", encoding="utf-8") as f:
        json.dump(found, f, ensure_ascii=False, indent=1)
    print("写入", args.out)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
