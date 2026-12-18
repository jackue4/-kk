"""CL-01 · 行人头顶的小气泡 → content/map_shibuya/textures/cl_say.webp（4 列 × 9 行，每格 256 × 72）。顺序要和 cl_folk.gd 的 SAY 对上"""
import os
from PIL import Image, ImageDraw, ImageFont
H = os.path.dirname(os.path.abspath(__file__)); F = next(f for f in ("C:/Windows/Fonts/HarmonyOS_Sans_SC_Bold.ttf", "C:/Windows/Fonts/Dengb.ttf", "C:/Windows/Fonts/msyhbd.ttc") if os.path.exists(f)); S = 3
T = ["今天天气真好", "哈哈哈哈", "真的吗？", "一起去海边吧", "拉面好香啊", "电车来啦", "你听说了吗", "这里好热闹", "去拍张照吧", "我也想飞！", "待会儿见～", "说得对！", "太厉害了", "周末去爬山？", "然后呢？", "嗯嗯", "你好呀！", "嗨～", "快跑！", "哇啊啊！", "怎么回事？", "又打起来了", "海风好舒服", "好美啊……", "这个好可爱", "好贵……", "喝点什么好", "抽到了！", "♪ ♫", "一起跳！", "Zzz…", "晒太阳～", "小猫咪～", "好球！", "♥", "！"]
W, R = 256, 72; im = Image.new("RGBA", (W * 4 * S, R * 9 * S), (255, 255, 255, 0))
for i, t in enumerate(T):
    c = Image.new("RGBA", (W * S, R * S), (255, 255, 255, 0)); d = ImageDraw.Draw(c); f = ImageFont.truetype("C:/Windows/Fonts/seguisym.ttf" if t[0] in "♪♥" else F, 31 * S); b = d.textbbox((0, 0), t, font=f); w = max(b[2] - b[0] + 34 * S, 60 * S); x0 = (W * S - w) / 2; h = 56 * S; ink = (46, 62, 110, 255)
    d.polygon([(W * S / 2 - 10 * S, h - 2), (W * S / 2 + 10 * S, h - 2), (W * S / 2, 70 * S)], fill=ink); d.rounded_rectangle((x0, 2 * S, x0 + w, h), 22 * S, fill=ink); d.polygon([(W * S / 2 - 5 * S, h - 5 * S), (W * S / 2 + 5 * S, h - 5 * S), (W * S / 2, 64 * S)], fill=(255, 255, 255, 255)); d.rounded_rectangle((x0 + 3 * S, 5 * S, x0 + w - 3 * S, h - 3 * S), 19 * S, fill=(255, 255, 255, 255))
    col = (240, 92, 130, 255) if t == "♥" else ((60, 150, 230, 255) if t[0] == "♪" else ((230, 80, 60, 255) if i in (18, 19, 20, 21, 35) else ink)); d.text((W * S / 2 - (b[0] + b[2]) / 2, (2 * S + h) / 2 - (b[1] + b[3]) / 2), t, font=f, fill=col); im.paste(c, (i % 4 * W * S, i // 4 * R * S))
im = im.resize((W * 4, R * 9), Image.LANCZOS); im.save(H + "/../../content/map_shibuya/textures/cl_say.webp", quality=92, method=6); bg = Image.new("RGB", im.size, (120, 170, 210)); bg.paste(im, (0, 0), im); bg.save(H + "/../../_shots/preview/_cl_say.jpg"); print(len(T), F)
