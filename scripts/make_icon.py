#!/usr/bin/env python3
"""生成观澜 App 图标：暗色背景 + 波形图标。"""
from PIL import Image, ImageDraw, ImageFilter
import math, os, subprocess

size = 1024
img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
draw = ImageDraw.Draw(img)

# 暗色底
radius = int(size * 0.225)
for y in range(size):
    t = y / (size - 1)
    r = int(5 + 7 * t)
    g = int(9 + 12 * t)
    b = int(10 + 10 * t)
    draw.line([(0, y), (size, y)], fill=(r, g, b, 255))

mask = Image.new("L", (size, size), 0)
ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
base = Image.new("RGBA", (size, size), (0, 0, 0, 0))
base.paste(img, (0, 0), mask)

# 网格
grid = Image.new("RGBA", (size, size), (0, 0, 0, 0))
gdraw = ImageDraw.Draw(grid)
step = 86
for x in range(0, size, step):
    gdraw.line([(x, 0), (x, size)], fill=(184, 255, 60, 12), width=1)
for y in range(0, size, step):
    gdraw.line([(0, y), (size, y)], fill=(184, 255, 60, 12), width=1)
base.alpha_composite(Image.composite(grid, Image.new("RGBA", (size, size), (0, 0, 0, 0)), mask))

# 边缘光
edge = Image.new("RGBA", (size, size), (0, 0, 0, 0))
edraw = ImageDraw.Draw(edge)
edraw.rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, outline=(184, 255, 60, 70), width=3)
base.alpha_composite(edge)

# 波形
middle = size * 0.52
points = [
    (size * 0.14, middle),
    (size * 0.28, middle),
    (size * 0.35, middle - size * 0.13),
    (size * 0.43, middle + size * 0.16),
    (size * 0.51, middle - size * 0.22),
    (size * 0.59, middle + size * 0.12),
    (size * 0.66, middle - size * 0.06),
    (size * 0.73, middle),
    (size * 0.86, middle),
]
wave = Image.new("RGBA", (size, size), (0, 0, 0, 0))
wdraw = ImageDraw.Draw(wave)
wdraw.line(points, fill=(184, 255, 60, 255), width=34, joint="curve")
# 辉光
glow = wave.filter(ImageFilter.GaussianBlur(26))
glow = Image.eval(glow, lambda v: v)
accent_glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
accent_glow.paste(glow, (0, 0))
# 用绿色重新着色辉光
green_glow = Image.new("RGBA", (size, size), (184, 255, 60, 0))
green_glow.putalpha(glow.getchannel("A").point(lambda a: int(a * 0.9)))
base.alpha_composite(Image.composite(green_glow, Image.new("RGBA", (size, size), (0, 0, 0, 0)), mask))
base.alpha_composite(wave)

# 末端点
dot = Image.new("RGBA", (size, size), (0, 0, 0, 0))
ddraw = ImageDraw.Draw(dot)
cx, cy, r = size * 0.86, middle, size * 0.038
ddraw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(184, 255, 60, 255))
dot_glow = dot.filter(ImageFilter.GaussianBlur(18))
base.alpha_composite(Image.composite(dot_glow, Image.new("RGBA", (size, size), (0, 0, 0, 0)), mask))
base.alpha_composite(dot)

if base.getchannel("A").getbbox():
    pass

base.save("Support/AppIcon-1024.png")

iconset = "Support/AppIcon.iconset"
os.makedirs(iconset, exist_ok=True)
for s in [16, 32, 64, 128, 256, 512]:
    base.resize((s, s), Image.LANCZOS).save(f"{iconset}/icon_{s}x{s}.png")
    base.resize((s * 2, s * 2), Image.LANCZOS).save(f"{iconset}/icon_{s}x{s}@2x.png")
base.resize((1024, 1024), Image.LANCZOS).save(f"{iconset}/icon_512x512@2x.png")
subprocess.run(["iconutil", "-c", "icns", iconset, "-o", "Support/AppIcon.icns"], check=True)
print("icon generated")
