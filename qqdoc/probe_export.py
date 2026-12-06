# -*- coding: utf-8 -*-
"""探测腾讯文档表格的导出/数据接口（带登录 Cookie）。"""
import json, re, urllib.request, gzip, urllib.error

HAR = r"C:\Users\876762330\Desktop\docs.qq.com.har"
raw = json.load(open(HAR, encoding="utf-8"))
cookie = None
for e in raw["log"]["entries"]:
    for m in (e.get("_webSocketMessages") or []):
        d = m.get("data", "")
        if "DOC_SID=" in d:
            m2 = re.search(r'cookie\\":\\"(.*?)\\",\\"base_rev', d, re.S)
            if m2:
                cookie = m2.group(1).encode().decode("unicode_escape")
                break
    if cookie:
        break

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36 Edg/159.0.0.0")
DOC = "DVWFsbWRSbWFNZGtt"
PAD = "UalmdRmaMdkm"
TAB = "kWxzPe"

cands = [
    f"https://docs.qq.com/v2/export/export_office?exportType=xlsx&docId={DOC}",
    f"https://docs.qq.com/cgi-bin/online_docs/pad_export?padId={PAD}&type=xlsx",
    f"https://docs.qq.com/cgi-bin/online_docs/export?padId={PAD}&exportType=xlsx&tabId={TAB}",
    f"https://docs.qq.com/dop-api/export?docId={DOC}&tabId={TAB}&type=xlsx&normal=1&outformat=1",
    f"https://docs.qq.com/dop-api/get_changes?id={DOC}&tab={TAB}&startrev=0&rev=184",
    f"https://docs.qq.com/dop-api/sheet/get_data?id={DOC}&tab={TAB}&startrow=0&endrow=60",
    f"https://docs.qq.com/cgi-go/sheet/get_data?padId={PAD}&tabId={TAB}",
    f"https://docs.qq.com/cgi-bin/online_docs/smartsheet/get_records?padId={PAD}&tabId={TAB}",
    f"https://docs.qq.com/v2/smartsheet/record/list?docId={DOC}&sheetId={TAB}",
]

for u in cands:
    req = urllib.request.Request(u, headers={
        "user-agent": UA, "cookie": cookie, "accept": "*/*",
        "referer": f"https://docs.qq.com/sheet/{DOC}?tab={TAB}",
    })
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            body = r.read()
            if r.headers.get("content-encoding") == "gzip":
                body = gzip.decompress(body)
            ct = r.headers.get("content-type", "")
            print(f"[{r.status}] {u[:100]}\n    ct={ct} bytes={len(body)} head={body[:120]!r}")
    except urllib.error.HTTPError as ex:
        print(f"[{ex.code}] {u[:100]}  HTTPError")
    except Exception as ex:
        print(f"[ERR] {u[:100]}  {ex}")
