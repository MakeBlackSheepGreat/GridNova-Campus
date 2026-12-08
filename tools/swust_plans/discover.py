#!/usr/bin/env python3
"""逐个学院找「培养方案」栏目。

已知的坑：
  - 学院首页导航多是 JS 渲染，直接抓 HTML 的 <a> 往往什么都拿不到
  - 但博达 CMS 的栏目列表页（xxx/list.htm）是静态的，能直接访问
所以这里做两件事：
  1. 抓首页，看锚文本命中「培养方案」的链接
  2. 再抓首页上所有同域 list.htm，逐个查 <title>，命中「培养方案」的收下
"""

import json
import re
import sys
from urllib.parse import urljoin

import requests
import urllib3

urllib3.disable_warnings()

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/120.0 Safari/537.36")

# 从 https://www.swust.edu.cn/jgsz/list.htm 拿到的学院子域
HOSTS = {
    "clxy": "材料与化学学院", "info": "信息与控制工程学院",
    "hzxy": "环境与资源学院", "smse": "制造科学与工程学院",
    "civil": "土木工程与建筑学院", "life": "生命科学与农林学院",
    "cs": "计算机科学与技术学院", "nd": "国防科技学院",
    "smp": "数理学院", "em": "经济管理学院", "law": "法学院",
    "art": "文学与艺术学院", "flc": "外国语学院",
    "marxism": "马克思主义学院", "tiyu": "体育与健康学院",
}

LINK = re.compile(r"""<a[^>]+href=["']([^"']+)["'][^>]*>(.*?)</a>""", re.I | re.S)
TITLE = re.compile(r"<title>(.*?)</title>", re.I | re.S)
TAG = re.compile(r"<[^>]+>")
LISTH = re.compile(r"/\d+/list\.htm$")


def sess():
    s = requests.Session()
    s.trust_env = False
    s.headers.update({"User-Agent": UA})
    return s


def main() -> int:
    out = {}
    s = sess()
    for host, cname in HOSTS.items():
        base = f"https://{host}.swust.edu.cn"
        try:
            r = s.get(base + "/", verify=False, timeout=20)
        except Exception as e:
            print(f"{host:10s} {type(e).__name__}")
            continue
        r.encoding = r.apparent_encoding or "utf-8"
        html = r.text

        hits = []
        # 直接命中：锚文本里有「培养方案」
        for href, inner in LINK.findall(html):
            t = TAG.sub("", inner).strip()
            if "培养方案" in t or "培养计划" in t:
                u = urljoin(base, href)
                if u not in hits:
                    hits.append(u)

        # 兜底：把首页上所有 /NNNN/list.htm 都查一遍标题
        if not hits:
            cands = []
            for href, _ in LINK.findall(html):
                u = urljoin(base, href)
                if LISTH.search(u) and u not in cands:
                    cands.append(u)
            for u in cands[:25]:
                try:
                    q = s.get(u, verify=False, timeout=12)
                except Exception:
                    continue
                q.encoding = q.apparent_encoding or "utf-8"
                mt = TITLE.search(q.text)
                if mt and "培养方案" in TAG.sub("", mt.group(1)):
                    hits.append(u)

        out[host] = {"college": cname, "pages": hits}
        print(f"{host:10s} {len(hits)} 个")
        for u in hits[:3]:
            print(f"             {u}")

    json.dump(out, open("tools/swust_plans/sites.json", "w", encoding="utf-8"),
              ensure_ascii=False, indent=1)
    print("写入 sites.json")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
