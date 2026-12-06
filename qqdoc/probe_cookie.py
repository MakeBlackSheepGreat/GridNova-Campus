# -*- coding: utf-8 -*-
"""从 HAR 提取登录 Cookie，并用登录态请求 opendoc，比较与匿名响应的差异。"""
import json, re, sys, urllib.request, gzip

HAR = r"C:\Users\876762330\Desktop\docs.qq.com.har"

raw = json.load(open(HAR, encoding="utf-8"))
entries = raw["log"]["entries"]

# 1) 优先从 websocket 帧里取完整 cookie 串
cookie = None
for e in entries:
    for m in (e.get("_webSocketMessages") or []):
        d = m.get("data", "")
        if "DOC_SID=" in d and "cookie" in d:
            m2 = re.search(r'cookie\\":\\"(.*?)\\",\\"base_rev', d, re.S)
            if m2:
                cookie = m2.group(1).replace('\\\\"', '"').replace("\\\\", "\\")
                break
    if cookie:
        break

if not cookie:
    print("no cookie found")
    sys.exit(1)

# 还原转义
cookie = cookie.encode().decode("unicode_escape")
print("cookie len:", len(cookie))
for k in ("DOC_SID", "SID", "pac_uid", "xsrf"):
    mm = re.search(k + r"=([^;]+)", cookie)
    print(" ", k, "=", (mm.group(1)[:24] + "...") if mm else "MISSING")

UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36 Edg/159.0.0.0")
URL = ("https://docs.qq.com/dop-api/opendoc?tab=kWxzPe&u=&noEscape=1&enableSmartsheetSplit=1"
       "&startrow=1&endrow=61&frozenStartRow=0&frozenEndRow=20&needFrozen=1&needSheetState=1"
       "&sliceStates=1&&block_end_col=31&block_end_row=255&block_start_col=0&block_start_row=0"
       "&id=DVWFsbWRSbWFNZGtt&normal=1&outformat=1&wb=1&nowb=0&callback=clientVarsCallback"
       "&xsrf=f43f08437ebfa77b&t=72761b31bc484db6aef81954de94034a")

req = urllib.request.Request(URL, headers={
    "user-agent": UA, "accept": "*/*",
    "referer": "https://docs.qq.com/sheet/DVWFsbWRSbWFNZGtt?tab=kWxzPe",
    "cookie": cookie,
})
with urllib.request.urlopen(req, timeout=30) as r:
    body = r.read()
    if r.headers.get("content-encoding") == "gzip":
        body = gzip.decompress(body)
txt = body.decode("utf-8", "replace")
inner = txt[txt.find("(") + 1:txt.rfind(")")]
o = json.loads(inner)
cv = o["clientVars"]
ccv = cv["collab_client_vars"]
print("logged-in isLogin:", cv.get("isLogin"), "isOwner:", ccv.get("isOwner"),
      "account:", (o["bodyData"].get("account") or {}).get("fullName"))
wb = ccv["initialAttributedText"]["text"][0]["workbook"]
print("workbook b64 len:", len(wb))
print("dirty:", ccv.get("dirty"), "isChunked:", ccv.get("isChunked"),
      "chunkCellSize:", cv.get("chunkCellSize"), "dataIniting:", cv.get("dataIniting"))
open("wb_loggedin.b64", "w").write(wb)
print("saved wb_loggedin.b64")
