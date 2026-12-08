#!/usr/bin/env python3
"""扫每个学院首页里所有 list.htm 栏目，按 <title> 找培养方案。

学院首页导航是 JS 渲染的，<a> 的可见文字抓不到；但**链接本身**在 HTML 里
（/NNNN/list.htm）。所以退一步：把首页上所有这种链接抓一遍，看哪个页面的
<title> 写着「培养方案」。
"""

import re
import sys
from urllib.parse import urljoin

import requests
import urllib3

urllib3.disable_warnings()

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/120.0 Safari/537.36")

HOSTS = {
    "em": "经济管理学院", "art": "文学与艺术学院", "smse": "制造科学与工程学院",
    "flc": "外国语学院", "life": "生命科学与农林学院", "smp": "数理学院",
    "law": "法学院", "clxy": "材料与化学", "info": "信息与控制",
    "hzxy": "环境与资源", "civil": "土木与建筑", "cs": "计算机",
    "nd": "国防科技", "marxism": "马克思主义", "tiyu": "体育与健康",
}

LISTS = re.compile(r"(/\d+/list\.htm)")
TITLE = re.compile(r"<title>(.*?)</title>", re.I | re.S)
TAG = re.compile(r"<[^>]+>")


def main() -> int:
    s = requests.Session()
    s.trust_env = False
    s.headers.update({"User-Agent": UA})

    for host, cname in HOSTS.items():
        base = f"https://{host}.swust.edu.cn"
        try:
            r = s.get(base + "/", verify=False, timeout=20)
            r.encoding = r.apparent_encoding or "utf-8"
        except Exception as e:
            print(f"{host:9s} {type(e).__name__}")
            continue

        paths = list(dict.fromkeys(LISTS.findall(r.text)))
        hits = []
        for p in paths[:40]:
            u = urljoin(base, p)
            try:
                q = s.get(u, verify=False, timeout=10)
                q.encoding = q.apparent_encoding or "utf-8"
            except Exception:
                continue
            mt = TITLE.search(q.text)
            t = TAG.sub("", mt.group(1)).strip() if mt else ""
            if "培养方案" in t or "培养计划" in t:
                hits.append((u, t))

        print(f"{host:9s} ({cname}) 扫 {len(paths)} 栏，命中 {len(hits)}")
        for u, t in hits:
            print(f"           {u}   [{t[:20]}]")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
