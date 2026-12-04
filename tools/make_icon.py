"""生成应用图标（程序化绘制，深浅两版）。

## 为什么不用 AI 出图

图标是严格的几何图形。AI 生成的格子会有 1-3% 的尺寸偏差、间距不均、
边缘抗锯齿不一致——放大到 1024 或缩小到 48px 时都能看出来。
所以这里用 PIL 精确绘制，AI 只用来定配色方向。

## 设计

一个圆角矩形描边框，框住中间 2x2 的四个格子，其中一格用高亮色。
对应「西科小格子」：一个盒子装着几个小格子。

## 边距

内容占画布 56%，四周留 22%。这个比例是有依据的：

* Android 自适应图标的安全区是直径 66% 的圆，内容必须在里面；
* iOS 会自己加圆角遮罩，四角会被裁掉，内容不能贴边；
* 桌面端图标常被缩到 16px，留白太少会糊成一团。

## 用法

    python tools/make_icon.py            # 生成全平台图标
    python tools/make_icon.py --preview  # 只出 1024 预览，便于先看效果
"""

import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
IOS_ICONSET = os.path.join(ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
SRC = os.path.join(ROOT, "assets", "icon-src")

# ── 配色 ──────────────────────────────────────────────────────
# 深色：深墨蓝底 + 深靛蓝框 + 荧光青柠高亮
DARK = {
    "bg": (11, 16, 32),
    # 框比格子亮一档：小尺寸下如果同色，框会和格子糊成一片
    "frame": (92, 108, 150),
    "cell": (42, 51, 80),
    "hi": (198, 255, 61),
}
# 浅色：浅灰白底 + 浅蓝灰框 + 深青柠高亮
LIGHT = {
    "bg": (247, 248, 250),
    "frame": (138, 155, 184),
    "cell": (201, 211, 228),
    "hi": (124, 184, 0),
}

# ── 几何比例（相对画布边长） ──────────────────────────────────
CONTENT = 0.56      # 内容总尺寸
FRAME_W = 0.070     # 外框描边宽度（相对内容）
FRAME_R = 0.26      # 外框圆角（相对内容）
PAD = 0.105         # 外框内边到格子的距离（相对内容）
GAP = 0.075         # 格子间距（相对内容）
CELL_R = 0.20       # 格子圆角（相对格子边长）
GLOW = 0.0          # 光晕半径，0 = 关闭（小尺寸下光晕会让格子发糊）


def draw_icon(palette, size=1024, glow=True):
    """画一枚图标，返回 RGBA 图。"""
    img = Image.new("RGBA", (size, size), palette["bg"] + (255,))
    d = ImageDraw.Draw(img)

    content = size * CONTENT
    cx = (size - content) / 2
    cy = (size - content) / 2

    fw = content * FRAME_W
    fr = content * FRAME_R

    # 外框：圆角矩形描边
    d.rounded_rectangle(
        [cx, cy, cx + content, cy + content],
        radius=fr, outline=palette["frame"] + (255,), width=int(round(fw)),
    )

    # 内区：外框内边再留 PAD
    inner_pad = fw + content * PAD
    ix = cx + inner_pad
    iy = cy + inner_pad
    inner = content - inner_pad * 2

    gap = content * GAP
    cell = (inner - gap) / 2
    cr = cell * CELL_R

    boxes = []
    for row in range(2):
        for col in range(2):
            x = ix + col * (cell + gap)
            y = iy + row * (cell + gap)
            boxes.append((x, y, x + cell, y + cell))

    # 高亮格：右上角那个
    hi_index = 1

    # 光晕画在格子之前，避免盖住实心色
    if glow:
        layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
        ld = ImageDraw.Draw(layer)
        hb = boxes[hi_index]
        ld.rounded_rectangle(hb, radius=cr, fill=palette["hi"] + (150,))
        layer = layer.filter(ImageFilter.GaussianBlur(size * GLOW))
        img = Image.alpha_composite(img, layer)
        d = ImageDraw.Draw(img)

    for i, b in enumerate(boxes):
        fill = palette["hi"] if i == hi_index else palette["cell"]
        d.rounded_rectangle(b, radius=cr, fill=fill + (255,))

    return img


def rounded(img, ratio=0.225):
    """桌面端用的圆角版本（移动端由系统加遮罩）。"""
    size = img.size[0]
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=int(size * ratio), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img.convert("RGB"), (0, 0), mask)
    return out


# ── 平台导出 ─────────────────────────────────────────────────

def write_android(light, dark):
    densities = {
        "mipmap-mdpi": 48, "mipmap-hdpi": 72, "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144, "mipmap-xxxhdpi": 192,
    }
    out = []
    for folder, px in densities.items():
        d = os.path.join(ANDROID_RES, folder)
        if not os.path.isdir(d):
            continue

        # 传统图标（Android 7 及以下）：默认用浅色版
        light.resize((px, px), Image.LANCZOS).save(
            os.path.join(d, "ic_launcher.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher.png")

        # 自适应图标：前景必须是 108dp 画布，实际内容在中间 72dp 安全区
        fg_px = int(round(px * 108 / 48))
        fg = Image.new("RGBA", (fg_px, fg_px), (0, 0, 0, 0))
        inner = draw_icon(LIGHT, fg_px)
        # 抠掉背景色，只留框和格子
        px_data = inner.load()
        bgc = LIGHT["bg"]
        for y in range(fg_px):
            for x in range(fg_px):
                r, g, b, a = px_data[x, y]
                if abs(r - bgc[0]) < 10 and abs(g - bgc[1]) < 10 and abs(b - bgc[2]) < 10:
                    px_data[x, y] = (r, g, b, 0)
        # 缩到 72/108，保证在安全区内
        scale = 72 / 108
        small = inner.resize((int(fg_px * scale), int(fg_px * scale)), Image.LANCZOS)
        off = (fg_px - small.size[0]) // 2
        fg.paste(small, (off, off), small)
        fg.save(os.path.join(d, "ic_launcher_foreground.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher_foreground.png")

        Image.new("RGBA", (fg_px, fg_px), LIGHT["bg"] + (255,)).save(
            os.path.join(d, "ic_launcher_background.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher_background.png")

        # 单色层（Android 13+ 主题图标）：白色剪影
        mono = Image.new("RGBA", (fg_px, fg_px), (0, 0, 0, 0))
        md = ImageDraw.Draw(mono)
        m_content = fg_px * CONTENT * scale
        m_cx = (fg_px - m_content) / 2
        m_fw = m_content * FRAME_W
        m_fr = m_content * FRAME_R
        md.rounded_rectangle(
            [m_cx, m_cx, m_cx + m_content, m_cx + m_content],
            radius=m_fr, outline=(255, 255, 255, 255), width=int(round(m_fw)))
        m_pad = m_fw + m_content * PAD
        m_inner = m_content - m_pad * 2
        m_gap = m_content * GAP
        m_cell = (m_inner - m_gap) / 2
        m_cr = m_cell * CELL_R
        for row in range(2):
            for col in range(2):
                x = m_cx + m_pad + col * (m_cell + m_gap)
                y = m_cx + m_pad + row * (m_cell + m_gap)
                md.rounded_rectangle([x, y, x + m_cell, y + m_cell],
                                     radius=m_cr, fill=(255, 255, 255, 255))
        mono.save(os.path.join(d, "ic_launcher_monochrome.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher_monochrome.png")
    return out


def write_adaptive_xml():
    d = os.path.join(ANDROID_RES, "mipmap-anydpi-v26")
    os.makedirs(d, exist_ok=True)
    xml = '''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
'''
    for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
        with open(os.path.join(d, name), "w", encoding="utf-8") as f:
            f.write(xml)
    return [f"android/mipmap-anydpi-v26/{n}" for n in ("ic_launcher.xml", "ic_launcher_round.xml")]


def write_ios(dark, light):
    """iOS 18+ 支持 appearances 深浅切换；更早版本只用浅色版。"""
    if not os.path.isdir(IOS_ICONSET):
        return []

    specs = {
        "20x20": [1, 2, 3], "29x29": [1, 2, 3], "40x40": [1, 2, 3],
        "60x60": [2, 3], "76x76": [1, 2], "83.5x83.5": [2], "1024x1024": [1],
    }
    base_px = {"20x20": 20, "29x29": 29, "40x40": 40, "60x60": 60,
               "76x76": 76, "83.5x83.5": 83.5, "1024x1024": 1024}

    images, out = [], []
    for key, scales in specs.items():
        for s in scales:
            px = int(base_px[key] * s)
            suffix = f"@{s}x" if s > 1 else "@1x"
            fname = f"Icon-App-{key}{suffix}.png"
            light.resize((px, px), Image.LANCZOS).convert("RGB").save(
                os.path.join(IOS_ICONSET, fname), "PNG")
            images.append({"filename": fname, "idiom": "universal",
                           "scale": f"{s}x", "size": key})
            out.append(f"ios/{fname}")

            dname = fname.replace(".png", "-dark.png")
            dark.resize((px, px), Image.LANCZOS).convert("RGB").save(
                os.path.join(IOS_ICONSET, dname), "PNG")
            images.append({"filename": dname, "idiom": "universal",
                           "scale": f"{s}x", "size": key,
                           "appearances": [{"appearance": "luminosity", "value": "dark"}]})
            out.append(f"ios/{dname}")

    with open(os.path.join(IOS_ICONSET, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump({"images": images, "info": {"author": "xcode", "version": 1}},
                  f, indent=2, ensure_ascii=False)
    out.append("ios/Contents.json")
    return out


def write_desktop(dark, light):
    out = []
    # 默认图标一律用浅色版；深色版另存一份，供需要时手动替换
    targets = [
        ("assets/app_icon_1024.png", 1024, light),
        ("assets/app_icon_1024_dark.png", 1024, dark),
        ("assets/app_icon_256.png", 256, light),
        ("assets/app_icon_256_dark.png", 256, dark),
        ("macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png", 256, light),
        ("linux/app_icon_256.png", 256, light),
    ]
    for rel, px, src in targets:
        p = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        rounded(src).resize((px, px), Image.LANCZOS).save(p, "PNG")
        out.append(rel)

    ico = os.path.join(ROOT, "windows/runner/resources/app_icon.ico")
    os.makedirs(os.path.dirname(ico), exist_ok=True)
    rounded(light).resize((256, 256), Image.LANCZOS).save(
        ico, format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    out.append("windows/runner/resources/app_icon.ico")
    return out


def main():
    preview_only = "--preview" in sys.argv

    os.makedirs(SRC, exist_ok=True)
    dark = draw_icon(DARK)
    light = draw_icon(LIGHT)

    # 源图留档（透明底，供后续调整）
    dark.save(os.path.join(SRC, "icon-dark.png"), "PNG")
    light.save(os.path.join(SRC, "icon-light.png"), "PNG")
    print("源图已更新: assets/icon-src/icon-dark.png, icon-light.png")

    if preview_only:
        # 顺便出一个 48px 与 192px 的对照，检查小尺寸可读性
        light.resize((48, 48), Image.LANCZOS).save(os.path.join(SRC, "preview-48.png"))
        light.resize((192, 192), Image.LANCZOS).save(os.path.join(SRC, "preview-192.png"))
        print("预览已出: preview-48.png, preview-192.png")
        return 0

    written = []
    written += write_android(light, dark)
    written += write_adaptive_xml()
    written += write_ios(dark, light)
    written += write_desktop(dark, light)
    print(f"完成，共 {len(written)} 项")
    return 0


if __name__ == "__main__":
    sys.exit(main())
