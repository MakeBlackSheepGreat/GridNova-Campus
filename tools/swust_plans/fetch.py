#!/usr/bin/env python3
"""抓取各学院培养方案页面与附件。

## 为什么之前抓不到

这台机器的环境变量里挂着全局代理：

    HTTP_PROXY=http://127.0.0.1:7890
    NO_PROXY=localhost,127.0.0.1,...   ← 不含 swust.edu.cn

于是 curl / requests 全都走代理，而代理连不上校园网，报 SSL 握手失败。
绕过代理（curl --noproxy '*'）之后，同一个页面 0.07 秒就回来了。

所以这个脚本用 `trust_env=False` 的 Session，彻底不看代理环境变量。

## 用法

    python tools/swust_plans/fetch.py --out tools/swust_plans/raw
    python tools/swust_plans/fetch.py --out raw --pages <url1> <url2>

不传 --pages 就用内置的学院方案页清单。
"""

import argparse
import json
import os
import re
import sys
import time
from urllib.parse import urljoin, unquote

import requests
import urllib3

urllib3.disable_warnings()

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
      "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0 Safari/537.36")

# 各学院的培养方案栏目。第 2 页的 list2.htm 一并列出——很多站点分页是静态的。
PAGES = {
    "clxy": ["https://clxy.swust.edu.cn/pyfa/list.htm",
             "https://clxy.swust.edu.cn/pyfa/list2.htm"],
    "nd": ["https://nd.swust.edu.cn/1562/list.htm"],
    "hzxy": ["https://hzxy.swust.edu.cn/1881/list.htm"],
    "life": ["https://life.swust.edu.cn/2113/list.htm"],
    "cs": ["https://cs.swust.edu.cn/bkspy/list.htm"],
    "law": ["https://law.swust.edu.cn/2024/1224/c7088a210690/page.htm"],
    "info": ["https://info.swust.edu.cn/2026/1202/c12635a248526/page.htm",
             "https://info.swust.edu.cn/2025/0902/c12635a221548/page.htm",
             "https://info.swust.edu.cn/2025/0902/c12635a221547/page.htm"],
    "jwc_bjjs": ["https://jwc.swust.edu.cn/bjjs/list.htm",
                 "https://jwc.swust.edu.cn/bjjs/list2.htm"],
}

# 附件后缀。培养方案常见 pdf/doc/docx/xls/xlsx。
EXT = (".pdf", ".doc", ".docx", ".xls", ".xlsx", ".zip", ".rar")

LINK = re.compile(r"""<a[^>]+href=["']([^"']+)["'][^>]*>(.*?)</a>""",
                  re.I | re.S)
TAG = re.compile(r"<[^>]+>")

# 详情页。列表页里没有直接挂附件，要先点进详情页（博达 CMS 的 /YYYY/MMDD/
# cNNNNaNNNNNN/page.htm）。
DETAIL = re.compile(r"^/(?:19|20)\d{2}/\d{4}/c\d+a\d+/page\.htm$")

# 附件不一定挂在 <a href> 上。这套 CMS 的详情页是把 PDF 塞进预览器里，
# 走的是 <img src> 或 <iframe src>——只找 href 会一个都抓不到。
ANYREF = re.compile(r"""(?:href|src|data|data-src)=["']([^"']+\.(?:pdf|doc|docx|xls|xlsx|zip|rar))["']""",
                    re.I)


def session() -> requests.Session:
    s = requests.Session()
    # 关键：不看 HTTP_PROXY / HTTPS_PROXY / ALL_PROXY
    s.trust_env = False
    s.headers.update({"User-Agent": UA})
    return s


def text_of(html: str) -> str:
    return TAG.sub("", html).strip()


def safe(name: str) -> str:
    name = unquote(name)
    name = re.sub(r'[\\/:*?"<>|]', "_", name)
    return name[:120]


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--pages", nargs="*", default=None)
    ap.add_argument("--no-download", action="store_true")
    ap.add_argument("--sleep", type=float, default=0.3)
    ap.add_argument("--max-detail", type=int, default=40,
                    help="每个列表页最多进多少个详情页")
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    s = session()

    targets = {}
    if args.pages:
        for i, u in enumerate(args.pages):
            targets[f"page{i}"] = [u]
    else:
        targets = PAGES

    manifest = []
    for group, urls in targets.items():
        for url in urls:
            try:
                r = s.get(url, verify=False, timeout=45)
            except Exception as e:
                print(f"  FAIL {url}\n        {type(e).__name__}: {e}")
                continue
            r.encoding = r.apparent_encoding or "utf-8"
            print(f"  OK   {url}  {r.status_code} {len(r.text)} 字")

            html_path = os.path.join(args.out, f"{group}_{safe(url.split('/')[-1] or 'index')}.html")
            with open(html_path, "w", encoding="utf-8") as f:
                f.write(r.text)

            # 第一层（常被漏掉）：列表页自己就挂着附件。
            #
            # 计算机学院的 bkspy/list.htm 就是这样——PDF 直接列在页面上，
            # 点开详情页反而是空的。一开始只在这里找 page.htm 详情链接、
            # 附件全从详情页里捞，于是整页的 pdf 一个都没抓到。
            for full in dict.fromkeys(urljoin(url, h) for h in ANYREF.findall(r.text)):
                if any(m["url"] == full for m in manifest):
                    continue
                # 附件名优先用页面上的锚文本，没锚文本就用文件名
                label = ""
                for href, inner in LINK.findall(r.text):
                    if href and urljoin(url, href) == full:
                        label = text_of(inner)[:120]
                        break
                manifest.append({
                    "group": group,
                    "page": url,
                    "pageTitle": "",
                    "title": label or unquote(full.split("/")[-1]),
                    "url": full,
                })

            # 第二层：列表页里的详情页链接
            details = []
            for href, inner in LINK.findall(r.text):
                full = urljoin(url, href)
                path = "/" + full.split("://", 1)[-1].split("/", 1)[-1]
                if DETAIL.match(path) and full not in details:
                    details.append(full)
            print(f"       详情页 {len(details)} 个")

            # 第二层：进详情页找附件
            for durl in details[:args.max_detail]:
                try:
                    d = s.get(durl, verify=False, timeout=45)
                except Exception as e:
                    print(f"       FAIL detail {durl}: {type(e).__name__}")
                    continue
                d.encoding = d.apparent_encoding or "utf-8"
                dname = os.path.join(args.out, f"detail_{safe(durl.split('/')[-2])}.html")
                with open(dname, "w", encoding="utf-8") as f:
                    f.write(d.text)

                title = ""
                mt = re.search(r"<title>(.*?)</title>", d.text, re.S | re.I)
                if mt:
                    title = text_of(mt.group(1))[:80]

                found = [urljoin(durl, h) for h in ANYREF.findall(d.text)]
                for full in dict.fromkeys(found):
                    if any(m["url"] == full for m in manifest):
                        continue
                    manifest.append({
                        "group": group,
                        "page": durl,
                        "pageTitle": title,
                        "title": title or unquote(full.split("/")[-1]),
                        "url": full,
                    })
                time.sleep(args.sleep)

            if args.no_download:
                continue

            for item in [m for m in manifest if m["group"] == group and "saved" not in m and "error" not in m]:
                # 锚文本常常已经带后缀（「…方案.pdf」），直接拼会变成 .pdf.pdf
                stem = re.sub(r"\.(pdf|docx?|xlsx?|zip|rar)$", "", safe(item["title"]), flags=re.I)
                fn = stem + os.path.splitext(item["url"].split("?")[0])[1]
                dest = os.path.join(args.out, fn)
                if os.path.exists(dest) and os.path.getsize(dest) > 1024:
                    item["saved"] = dest
                    continue
                try:
                    a = s.get(item["url"], verify=False, timeout=120, allow_redirects=True)
                    if a.status_code == 200 and len(a.content) > 1024:
                        with open(dest, "wb") as f:
                            f.write(a.content)
                        item["saved"] = dest
                        item["bytes"] = len(a.content)
                        print(f"       ↓ {fn}  {len(a.content)//1024} KB")
                    else:
                        item["error"] = f"http {a.status_code}"
                except Exception as e:
                    item["error"] = f"{type(e).__name__}"
                time.sleep(args.sleep)

    with open(os.path.join(args.out, "downloads.json"), "w", encoding="utf-8") as f:
        json.dump({"pages": targets, "items": manifest}, f, ensure_ascii=False, indent=1)

    got = [m for m in manifest if m.get("saved")]
    print(f"\n附件 {len(got)}/{len(manifest)} 个下载成功")
    for m in got:
        print(f"  {m['group']:10s} {m.get('bytes',0)//1024:6d} KB  {os.path.basename(m['saved'])}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
