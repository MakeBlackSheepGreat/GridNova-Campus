"""从深浅两版源图生成全平台图标。

## 各平台对「深浅色图标」的真实支持

| 平台 | 能否跟随系统深浅色 | 本脚本的做法 |
| --- | --- | --- |
| iOS 18+ | **能** | `Contents.json` 的 `appearances` 写 light / dark 两套 |
| iOS 17- | 不能 | 只用浅色版（系统会自己在深色模式下加暗色遮罩） |
| Android | **不能**（图标不随深色模式变） | 自适应图标：前景透明 + 背景色，系统按壁纸取色 |
| Windows / macOS / Linux | 不能自动 | 两版都输出，由应用运行时切换 |

Android 这条要特别说明：网上常有人说 Android 支持深色图标，那是**主题图标**
（Monochrome，Android 13+），系统用单一图层按壁纸色调渲染，不是"用另一张图"。
本脚本会同时输出 `ic_launcher_monochrome.png`，支持该特性的启动器会用它。

用法：
    python tools/make_icon.py
"""

import json
import os
import sys
from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ANDROID_RES = os.path.join(ROOT, "android", "app", "src", "main", "res")
IOS_ICONSET = os.path.join(ROOT, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
SRC = os.path.join(ROOT, "assets", "icon-src")

DARK_SRC = os.path.join(SRC, "icon-dark.png")
LIGHT_SRC = os.path.join(SRC, "icon-light.png")

# 从源图取样的主色，用于自适应图标的背景层
DARK_BG = (11, 16, 32, 255)     # #0B1020
LIGHT_BG = (247, 248, 250, 255)  # #F7F8FA


def square(img, size):
    w, h = img.size
    side = min(w, h)
    img = img.crop(((w - side) // 2, (h - side) // 2,
                    (w - side) // 2 + side, (h - side) // 2 + side))
    return img.resize((size, size), Image.LANCZOS)


def rounded(img, ratio=0.22):
    size = img.size[0]
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [0, 0, size - 1, size - 1], radius=int(size * ratio), fill=255)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.paste(img.convert("RGB"), (0, 0), mask)
    return out


def android_foreground(size):
    """自适应图标前景。

    不能用源图直接抠背景：深色格子在没有深色底衬托时，贴到任意壁纸
    上都会糊成一团。所以前景自己画——15 个普通格子用半透明白（在深浅
    壁纸上都可见），只有高亮格用荧光青柠。

    图形缩到 62% 居中，因为自适应图标会被启动器裁成圆形/方形/水滴等，
    安全区外的东西会被切掉。
    """
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    inner = int(size * 0.62)
    pad = (size - inner) // 2
    gap = int(inner * 0.11)
    cell = (inner - 3 * gap) / 4
    r = int(cell * 0.28)

    for row in range(4):
        for col in range(4):
            x0 = pad + col * (cell + gap)
            y0 = pad + row * (cell + gap)
            box = [x0, y0, x0 + cell, y0 + cell]
            if row == 1 and col == 2:
                d.rounded_rectangle(box, radius=r, fill=(198, 255, 61, 255))
            else:
                d.rounded_rectangle(box, radius=r, fill=(128, 138, 158, 170))
    return canvas


def monochrome(size):
    """单色图层（Android 13+ 主题图标）：只用白色剪影，系统自行着色。"""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(canvas)
    inner = int(size * 0.62)
    pad = (size - inner) // 2
    gap = int(inner * 0.11)
    cell = (inner - 3 * gap) / 4
    r = int(cell * 0.28)
    for row in range(4):
        for col in range(4):
            x0 = pad + col * (cell + gap)
            y0 = pad + row * (cell + gap)
            d.rounded_rectangle([x0, y0, x0 + cell, y0 + cell], radius=r, fill=(255, 255, 255, 255))
    return canvas


def write_android(dark, light):
    densities = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    out = []
    for folder, px in densities.items():
        d = os.path.join(ANDROID_RES, folder)
        if not os.path.isdir(d):
            continue
        # 传统图标：用深色版（深色图标在浅色壁纸上也清楚）
        dark.resize((px, px), Image.LANCZOS).convert("RGBA").save(
            os.path.join(d, "ic_launcher.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher.png")

        # 自适应图标：前景（透明底图形）+ 背景（纯色）
        fg = android_foreground(int(px * 108 / 48))
        fg.save(os.path.join(d, "ic_launcher_foreground.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher_foreground.png")

        Image.new("RGBA", (int(px * 108 / 48),) * 2, DARK_BG).save(
            os.path.join(d, "ic_launcher_background.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher_background.png")

        mono = monochrome(int(px * 108 / 48))
        mono.save(os.path.join(d, "ic_launcher_monochrome.png"), "PNG")
        out.append(f"android/{folder}/ic_launcher_monochrome.png")
    return out


def write_adaptive_xml():
    """自适应图标描述文件。放在 mipmap-anydpi-v26。"""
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
    """iOS 18+ 支持真正的深浅色图标（appearances 字段）。"""
    if not os.path.isdir(IOS_ICONSET):
        return []

    # 每档尺寸对应的文件名
    specs = {
        "20x20": [1, 2, 3],
        "29x29": [1, 2, 3],
        "40x40": [1, 2, 3],
        "60x60": [2, 3],
        "76x76": [1, 2],
        "83.5x83.5": [2],
        "1024x1024": [1],
    }
    base_px = {"20x20": 20, "29x29": 29, "40x40": 40, "60x60": 60,
               "76x76": 76, "83.5x83.5": 83.5, "1024x1024": 1024}

    images = []
    out = []
    for key, scales in specs.items():
        for s in scales:
            px = int(base_px[key] * s)
            suffix = f"@{s}x" if s > 1 else "@1x"
            fname = f"Icon-App-{key}{suffix}.png"

            # 浅色版（默认）
            light.resize((px, px), Image.LANCZOS).convert("RGB").save(
                os.path.join(IOS_ICONSET, fname), "PNG")
            images.append({
                "filename": fname, "idiom": "universal",
                "scale": f"{s}x", "size": key,
            })
            out.append(f"ios/{fname}")

            # 深色版：iOS 18+ 才认，旧系统会忽略这些条目
            dark_name = fname.replace(".png", "-dark.png")
            dark.resize((px, px), Image.LANCZOS).convert("RGB").save(
                os.path.join(IOS_ICONSET, dark_name), "PNG")
            images.append({
                "filename": dark_name, "idiom": "universal",
                "scale": f"{s}x", "size": key,
                "appearances": [{"appearance": "luminosity", "value": "dark"}],
            })
            out.append(f"ios/{dark_name}")

    contents = {"images": images, "info": {"author": "xcode", "version": 1}}
    with open(os.path.join(IOS_ICONSET, "Contents.json"), "w", encoding="utf-8") as f:
        json.dump(contents, f, indent=2, ensure_ascii=False)
    out.append("ios/Contents.json")
    return out


def write_desktop(dark, light):
    out = []
    targets = [
        ("assets/app_icon_1024.png", 1024, dark),
        ("assets/app_icon_1024_light.png", 1024, light),
        ("assets/app_icon_256.png", 256, dark),
        ("assets/app_icon_256_light.png", 256, light),
        ("macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png", 256, dark),
        ("linux/app_icon_256.png", 256, dark),
    ]
    for rel, px, src in targets:
        p = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        rounded(src, 0.22).resize((px, px), Image.LANCZOS).save(p, "PNG")
        out.append(rel)

    ico = os.path.join(ROOT, "windows/runner/resources/app_icon.ico")
    os.makedirs(os.path.dirname(ico), exist_ok=True)
    rounded(dark, 0.22).resize((256, 256), Image.LANCZOS).save(
        ico, format="ICO",
        sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    out.append("windows/runner/resources/app_icon.ico")
    return out


def main():
    for p in (DARK_SRC, LIGHT_SRC):
        if not os.path.exists(p):
            raise SystemExit(f"缺少源图：{p}")

    dark = square(Image.open(DARK_SRC).convert("RGB"), 1024)
    light = square(Image.open(LIGHT_SRC).convert("RGB"), 1024)
    print(f"深色源: {DARK_SRC}")
    print(f"浅色源: {LIGHT_SRC}")

    written = []
    written += write_android(dark, light)
    written += write_adaptive_xml()
    written += write_ios(dark, light)
    written += write_desktop(dark, light)

    for w in written:
        print(f"  {w}")
    print(f"完成，共 {len(written)} 项")


if __name__ == "__main__":
    sys.exit(main())
