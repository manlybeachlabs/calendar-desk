#!/usr/bin/python3
# test tooling: side-by-side pictures (Mac app | Linux app) for the evidence pack. usage: compose.py evdir outdir macimages
import sys
from PIL import Image, ImageDraw, ImageFont
ev, out, mac = sys.argv[1], sys.argv[2], sys.argv[3]
def font(n):
    for p in ("/usr/share/fonts/truetype/ubuntu/Ubuntu-B.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"):
        try: return ImageFont.truetype(p, n)
        except Exception: pass
    return ImageFont.load_default()
def side(left, right, name, crop=None, height=520):
    a = Image.open(left).convert("RGB"); b = Image.open(right).convert("RGB")
    if crop: b = b.crop(crop)
    def fit(im): r = height / im.height; return im.resize((max(1, int(im.width * r)), height), Image.LANCZOS) if im.height > height or im.height < 120 else im
    a, b = fit(a), fit(b)
    pad, band = 16, 34
    W = a.width + b.width + pad * 3; H = max(a.height, b.height) + band + pad * 2
    im = Image.new("RGB", (W, H), (245, 245, 247)); d = ImageDraw.Draw(im)
    d.text((pad, 8), "Mac (0.2.0)", fill=(60, 60, 70), font=font(18)); d.text((a.width + pad * 2, 8), "Linux (GNOME 46, Wayland)", fill=(60, 60, 70), font=font(18))
    im.paste(a, (pad, band + pad)); im.paste(b, (a.width + pad * 2, band + pad)); im.save(f"{out}/{name}.png")
for scheme in ("light", "dark"):
    def L(n): return f"{ev}/{scheme}_{n}.png"
    side(f"{mac}/hero-top.png", L("menu"), f"{scheme}_menu_mac_vs_linux", crop=(870, 0, 1280, 800))
    side(f"{mac}/notice-{scheme}.png", L("notice"), f"{scheme}_notice_mac_vs_linux", crop=(380, 30, 900, 180))
    side(f"{mac}/fullscreen-{scheme}.png", L("fullscreen"), f"{scheme}_fullscreen_mac_vs_linux", height=440)
    side(f"{mac}/settings.png", L("settings"), f"{scheme}_settings_mac_vs_linux", crop=(355, 50, 925, 780), height=700)
    side(f"{mac}/first-run.png", L("welcome"), f"{scheme}_welcome_mac_vs_linux", crop=(150, 105, 650, 645), height=440)
