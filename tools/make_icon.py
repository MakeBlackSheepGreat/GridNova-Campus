"""生成 SWUST Black 的应用图标。

设计：深色圆角底 + 3x4 课表网格，其中一格用强调色高亮，抽象表达"课表"这一核心。
输出 Android 各密度 mipmap 与一个 1024 的源图。
"""

import os
import sys
from PIL import Image, ImageDraw

BASE = os.path.join(
    os.path.dirname(os.path.abspath(__file__)),
    "..",
    "android", "app", "src", "main", "res",
)

BG_TOP = (26, 32, 56)
BG_BOTTOM = (14, 16, 24)
ACCENT = (76, 141, 255)
DIM = (58, 68, 96)
HI = (63, 207, 142)


def rounded_mask(size, radius):
    mask = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    return mask


def make_icon(size=1024):
    # 竖向渐变背景
    img = Image.new("RGB", (size, size), BG_BOTTOM)
    d = ImageDraw.Draw(img)
    for y in range(size):
        t = y / max(size - 1, 1)
        c = tuple(
            int(BG_TOP[i] + (BG_BOTTOM[i] - BG_TOP[i]) * t) for i in range(3)
        )
        d.line([(0, y), (size, y)], fill=c)

    d = ImageDraw.Draw(img)
    # 网格：4 行 3 列，中间留边距
    pad = int(size * 0.20)
    gap = int(size * 0.045)
    gw = (size - 2 * pad - 2 * gap) / 3
    gh = (size - 2 * pad - 3 * gap) / 4
    r = int(min(gw, gh) * 0.28)

    # 高亮格（第 2 行第 2 列）
    hi_row, hi_col = 1, 1
    for row in range(4):
        for col in range(3):
            x0 = pad + col * (gw + gap)
            y0 = pad + row * (gh + gap)
            x1 = x0 + gw
            y1 = y0 + gh
            if row == hi_row and col == hi_col:
                fill = ACCENT
            elif row == 0 and col == 0:
                fill = HI
            else:
                fill = DIM
            d.rounded_rectangle([x0, y0, x1, y1], radius=r, fill=fill)

    # 左下角再点一个强调色小方块，避免网格过于单调
    s = int(gw * 0.62)
    x0 = pad + (gw - s) / 2
    y0 = pad + 3 * (gh + gap)
    d.rounded_rectangle([x0, y0, x0 + s, y0 + s], radius=int(s * 0.3), fill=ACCENT)

    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img, (0, 0), rounded_mask(size, int(size * 0.22)))
    return out


def main():
    master = make_icon(1024)
    density = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    written = []
    for folder, px in density.items():
        target_dir = os.path.normpath(os.path.join(BASE, folder))
        if not os.path.isdir(target_dir):
            print(f"跳过（目录不存在）: {folder}")
            continue
        target = os.path.join(target_dir, "ic_launcher.png")
        master.resize((px, px), Image.LANCZOS).save(target, "PNG")
        written.append((folder, px, os.path.getsize(target)))

    # 顺带把 1024 源图留档
    src_dir = os.path.normpath(os.path.join(BASE, "..", "..", "..", ".."))
    master.save(os.path.join(src_dir, "app_icon_1024.png"), "PNG")

    for folder, px, size in written:
        print(f"{folder:18} {px:>4}px  {size:>6} B")
    print("完成")


if __name__ == "__main__":
    sys.exit(main())
