# -*- coding: utf-8 -*-
"""通用 protobuf wire-format 解析器：打印字段树，用于摸清腾讯文档 workbook 结构。"""
import sys


def read_varint(b, i):
    shift = 0
    val = 0
    while True:
        x = b[i]
        i += 1
        val |= (x & 0x7F) << shift
        if not x & 0x80:
            return val, i
        shift += 7


def try_parse(buf):
    """返回 list[(field, wiretype, value)] ；不是合法 protobuf 返回 None。"""
    out = []
    i = 0
    n = len(buf)
    while i < n:
        try:
            key, i = read_varint(buf, i)
        except IndexError:
            return None
        field, wt = key >> 3, key & 7
        if field == 0:
            return None
        if wt == 0:
            try:
                v, i = read_varint(buf, i)
            except IndexError:
                return None
            out.append((field, wt, v))
        elif wt == 1:
            if i + 8 > n:
                return None
            out.append((field, wt, buf[i:i + 8]))
            i += 8
        elif wt == 2:
            try:
                ln, i = read_varint(buf, i)
            except IndexError:
                return None
            if i + ln > n:
                return None
            out.append((field, wt, buf[i:i + ln]))
            i += ln
        elif wt == 5:
            if i + 4 > n:
                return None
            out.append((field, wt, buf[i:i + 4]))
            i += 4
        else:
            return None
    return out


def printable(b):
    try:
        s = b.decode("utf-8")
    except UnicodeDecodeError:
        return None
    if all(31 < ord(c) or c in "\n\t" for c in s) and s.strip():
        return s
    return None


def dump(buf, depth=0, maxdepth=8, prefix=""):
    parsed = try_parse(buf)
    if parsed is None:
        return False
    for field, wt, val in parsed:
        tag = "%s%d" % (prefix, field)
        if wt == 2:
            s = printable(val)
            sub = try_parse(val)
            if s is not None and (sub is None or len(s) < 80):
                print("%s[%s] str(%d) = %r" % ("  " * depth, tag, len(val), s))
            elif sub is not None and val and depth < maxdepth:
                print("%s[%s] msg(%d) {" % ("  " * depth, tag, len(val)))
                dump(val, depth + 1, maxdepth, prefix)
                print("%s}" % ("  " * depth))
            else:
                print("%s[%s] bytes(%d) = %s" % ("  " * depth, tag, len(val), val[:40].hex()))
        else:
            print("%s[%s] wt%d = %s" % ("  " * depth, tag, wt, val))
    return True


if __name__ == "__main__":
    data = open(sys.argv[1], "rb").read()
    dump(data)
