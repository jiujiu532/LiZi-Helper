# -*- coding: utf-8 -*-
"""生成启动图标：纸底居中一颗暖棕栗子（仿原包色系）。

用法: python tool/make_icon.py
输出: android/app/src/main/res/mipmap-*/ic_launcher.png
"""
from pathlib import Path

from PIL import Image, ImageDraw

# 画布 1024，4 倍超采样抗锯齿
S = 4
N = 1024 * S

# 纸面底 + 暖栗棕主体 + 深棕帽（仿原包栗子色系）
PAPER = (244, 243, 239, 255)      # #F4F3EF
HAIR = (216, 219, 213, 255)       # #D8DBD5 描边
BODY = (185, 133, 79, 255)        # #B9854F 暖栗棕
CAP = (74, 56, 42, 255)           # #4A382A 深棕

# 栗子主体：B 方案路径平移到画面正中（原 560 偏下，居中用 512-40=472 附近；
# 主体 y 跨 -268..+348，中点 +40，故 translate(512, 472) 让几何中心落在 512）
CX, CY = 512 * S, 472 * S

BODY_PATH = [
    ("M", 0, -268),
    ("C", 210, -268, 318, -90, 318, 70),
    ("C", 318, 248, 178, 348, 0, 348),
    ("C", -178, 348, -318, 248, -318, 70),
    ("C", -318, -90, -210, -268, 0, -268),
    ("Z", 0, 0),
]

# 帽子：主体顶部的深色小盖
CAP_PATH = [
    ("M", -40, -268),
    ("C", -10, -340, 40, -360, 92, -300),
    ("C", 40, -250, -10, -230, -40, -268),
    ("Z", 0, 0),
]


def sample_path(pts, steps=60):
    """把 SVG 路径采样成多边形点列（仅支持本脚本的两条三次贝塞尔路径）。"""
    out = []
    cur = (0.0, 0.0)
    start = (0.0, 0.0)
    for seg in pts:
        cmd = seg[0]
        if cmd == "M":
            cur = (seg[1] * S, seg[2] * S)
            start = cur
            out.append(cur)
        elif cmd == "C":
            p0 = cur
            p1 = (seg[1] * S, seg[2] * S)
            p2 = (seg[3] * S, seg[4] * S)
            p3 = (seg[5] * S, seg[6] * S)
            for i in range(1, steps + 1):
                t = i / steps
                mt = 1 - t
                x = mt**3 * p0[0] + 3 * mt**2 * t * p1[0] + 3 * mt * t**2 * p2[0] + t**3 * p3[0]
                y = mt**3 * p0[1] + 3 * mt**2 * t * p1[1] + 3 * mt * t**2 * p2[1] + t**3 * p3[1]
                out.append((x, y))
            cur = p3
        elif cmd == "Z":
            out.append(start)
    return out


def main():
    img = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # 纸底圆角矩形（rx=228），外加一圈细描边
    r = 228 * S
    inset = 0
    d.rounded_rectangle(
        (inset, inset, N - inset, N - inset), radius=r, fill=PAPER
    )
    ring = 16 * S
    off = 48 * S
    d.rounded_rectangle(
        (off, off, N - off, N - off),
        radius=196 * S,
        outline=HAIR,
        width=ring,
    )

    # 栗子主体 + 帽子，整体平移到正中
    body = [((x + CX), (y + CY)) for x, y in sample_path(BODY_PATH)]
    cap = [((x + CX), (y + CY)) for x, y in sample_path(CAP_PATH)]
    d.polygon(body, fill=BODY)
    d.polygon(cap, fill=CAP)

    img = img.resize((1024, 1024), Image.LANCZOS)

    res = Path(__file__).resolve().parent.parent / "android/app/src/main/res"
    sizes = {
        "mipmap-mdpi": 48,
        "mipmap-hdpi": 72,
        "mipmap-xhdpi": 96,
        "mipmap-xxhdpi": 144,
        "mipmap-xxxhdpi": 192,
    }
    for name, px in sizes.items():
        out_dir = res / name
        out_dir.mkdir(parents=True, exist_ok=True)
        img.resize((px, px), Image.LANCZOS).save(out_dir / "ic_launcher.png")
        print(f"{out_dir / 'ic_launcher.png'} ({px}px)")


if __name__ == "__main__":
    main()
