# -*- coding: utf-8 -*-
"""拉取腾讯文档表格 opendoc 数据并解出 protobuf workbook。"""
import json, re, sys, urllib.request, zlib, base64, gzip

DOC_ID = "DVWFsbWRSbWFNZGtt"
TAB_ID = "kWxzPe"
UA = ("Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/159.0.0.0 Safari/537.36 Edg/159.0.0.0")

URL = ("https://docs.qq.com/dop-api/opendoc?tab=%s&u=&noEscape=1&enableSmartsheetSplit=1"
       "&startrow=1&endrow=61&frozenStartRow=0&frozenEndRow=20&needFrozen=1&needSheetState=1"
       "&sliceStates=1&&block_end_col=31&block_end_row=255&block_start_col=0&block_start_row=0"
       "&id=%s&normal=1&outformat=1&wb=1&nowb=0&callback=clientVarsCallback"
       "&xsrf=f43f08437ebfa77b&t=72761b31bc484db6aef81954de94034a") % (TAB_ID, DOC_ID)


def fetch(url=URL):
    req = urllib.request.Request(url, headers={
        "user-agent": UA,
        "referer": "https://docs.qq.com/sheet/%s?tab=%s" % (DOC_ID, TAB_ID),
        "accept": "*/*",
    })
    with urllib.request.urlopen(req, timeout=30) as r:
        raw = r.read()
        if r.headers.get("content-encoding") == "gzip":
            raw = gzip.decompress(raw)
    return raw.decode("utf-8", "replace")


def parse_jsonp(txt):
    i = txt.find("(")
    j = txt.rfind(")")
    return json.loads(txt[i + 1:j])


def decode_workbook(b64):
    pad = "=" * ((4 - len(b64) % 4) % 4)
    data = base64.b64decode(b64 + pad)
    if data[:2] in (b"\x78\x01", b"\x78\x9c", b"\x78\xda"):
        data = zlib.decompress(data)
    else:
        data = zlib.decompress(data, -15)
    return data


if __name__ == "__main__":
    txt = fetch()
    obj = parse_jsonp(txt)
    cv = obj["clientVars"]
    ccv = cv["collab_client_vars"]
    wb = ccv["initialAttributedText"]["text"][0]["workbook"]
    payload = decode_workbook(wb)
    out = sys.argv[1] if len(sys.argv) > 1 else "workbook.pb"
    with open(out, "wb") as f:
        f.write(payload)
    print("title:", cv.get("title"))
    print("padId:", ccv.get("padId"), "rev:", ccv.get("rev"),
          "maxRow:", ccv.get("maxRow"), "maxCol:", ccv.get("maxCol"))
    print("header:", json.dumps(ccv.get("header"), ensure_ascii=False))
    print("workbook b64 len:", len(wb), "-> pb bytes:", len(payload))
    print("saved:", out)
