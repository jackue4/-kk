# 写出图用的话、拼参考图，再并行跑 codex 生图。用法：python -I gen.py <scratch/art> <key...>
import sys, os, subprocess, json, glob, shutil, time
from concurrent.futures import ThreadPoolExecutor
from PIL import Image
OUT = sys.argv[1]; KEYS = sys.argv[2:]
RAW = "_tasks/metro/raw/"
HEAD = """Generate exactly one image with your built-in image generation tool. Call the tool once, show the result, then stop. Do not write code to draw it, do not run shell commands, do not copy files. Empty text output still means success.

"""
REF1 = "The reference pictures are already attached to this conversation. Hand them to the tool with num_last_images_to_include = 1. Never use file paths for them.\n\n"
STYLE = """STYLE: hand-drawn illustration for a bright shonen-manga academy action game. Confident dark navy ink outlines (#14182B), outer contour about twice as thick as inner lines, varied line weight. Cel shading in two or three hard-edged steps, light from the upper left, crisp warm-white highlights, finished at the level of a premium collectible toy package by a senior illustrator. Strong silhouettes, confident shape design, few and large shapes, lots of calm flat surface.
ABSOLUTELY NO text, letters, numbers, logos, signatures or watermarks. No airbrushed look, no soft haze, no random glowing particles, no lens flare, no neon cyberpunk, no ink-wash or antique Chinese styling."""
PACK = HEAD + REF1 + """Landscape image, 1536x1024. {N} collectible toy blister packs hanging side by side in one row, exactly the same size, exactly the same straight front view, evenly spaced with wide empty gaps, none touching each other or the picture edges. Every pack is a tall rounded rectangle, height about 2.05 times the width, same simple layout: a euro hang hole at the top centre; the upper third is a printed cardboard header in ONE single flat colour family with a very large cropped close-up of the character printed tone-on-tone in darker and lighter shades of that same colour; below it a clear moulded plastic bubble with one crisp diagonal highlight, holding the round toy figure, which is the star and in full colour, on a pale tint of the same colour; the bottom 17 percent is a plain clean white empty label plate with rounded corners, completely blank. Clean, graphic, uncluttered, like a design-award toy package.
The reference image has two rows. TOP ROW: {n} round characters, left to right. BOTTOM ROW: three finished packs of the same product line: match their layout, proportions, line work, bubble, blank label plate and finish exactly, only with the new characters and colours.
{WHO}
Redraw the characters as clean hand-drawn cel-shaded figures like on the packs in the bottom row, not as 3D renders. Output only the {n} NEW packs side by side, one row, nothing from the bottom row.
Genuinely transparent background: set transparent_background to true. No ground, no cast shadow, no backdrop shape.
""" + STYLE
CARDS = {
 "cards_f": [("liuxia_fuxianling", "the smiling pink one wearing a flowing purple silk ribbon and a big magenta flower", "purple violet with magenta"),
             ("luoying_huifeng", "the laughing coral-pink one with a big cherry blossom and two petals", "soft coral"),
             ("baiyou_dunxing", "the laughing pale-lilac ghost one with a jade-green curl on top and a wispy cloud curl", "pale periwinkle grey-lilac")],
 "cards_g": [("feipu_ningshuang", "the calm teal one capped with dripping white frost and an icy curl on top", "deep teal"),
             ("kumu_huichunyin", "the dark stone-grey one with a fresh bright green leaf on top and a dark curl", "fresh leaf green"),
             ("hongxian_tongxin", "the rose one tied with a big ribbon bow and covered in hearts", "rose red")],
 "cards_h": [("tianluo_yinsi", "the smiling cream one with thick braided silk loops over its head", "warm silver beige"),
             ("zhusha_pilidan", "the sleepy cocoa-brown one with orange beads and a red tassel", "vermilion red brown"),
             ("feihua_dunying", "the winking pink one with a big folded petal and a small white blossom", "bright raspberry")],
 "cards_i": [("xuanfeng_pogang", "the sly deep-blue one wrapped in thick light-blue wind spirals", "strong azure blue"),
             ("tayun_bu", "the laughing lilac one covered in puffy cloud curls", "light lavender"),
             ("zhuying_feixing", "the smirking violet one with a big silver four-pointed throwing star", "electric indigo violet")],
 "cards_j": [("hualong", "the fierce emerald-green dragon head with golden horns, golden moustache curls and golden brow", "emerald green with gold"),
             ("leishen_zeus", "the grinning ice-blue one with a huge golden lightning bolt and golden crack eyes", "bright golden yellow with ice blue")],
}
POS = ["LEFT", "MIDDLE", "RIGHT"]
def ref_cards(key):
    rows = CARDS[key]
    W = Image.new("RGB", (1200, 1240), (255, 255, 255))
    for i, r in enumerate(rows):
        p = "assets/inherit/icons_hd/%s.png" % r[0]
        if not os.path.exists(p): p = "assets/inherit/icons/%s.png" % r[0]
        im = Image.open(p).convert("RGBA").resize((380, 380), Image.LANCZOS)
        W.paste(im, (10 + i * 400, 10), im)
    b = Image.open("_tasks/season/raw/cards_b.webp").convert("RGBA")
    b = b.resize((1200, 800), Image.LANCZOS)
    W.paste(b, (0, 420), b)
    f = OUT + "/ref_%s.png" % key; W.save(f); return f
def ref_of(names):
    ims = [Image.open(n).convert("RGBA") for n in names]
    W = Image.new("RGB", (900 * len(ims), 900), (255, 255, 255))
    for i, im in enumerate(ims):
        im.thumbnail((880, 880)); W.paste(im, (900 * i + (900 - im.width) // 2, (900 - im.height) // 2), im)
    f = OUT + "/ref_" + os.path.basename(names[0]).split(".")[0] + str(len(names)) + ".png"; W.save(f); return f
OTHER = {
 "weapons": (["_tasks/season/raw/crates.webp"], HEAD + REF1 + """Landscape image, 1536x1024, transparent background. Three separate hero props for a game loadout screen, side by side in one row, evenly spaced with wide empty gaps, none touching each other or the picture edges, each about the same visual size and each posed on the same strong diagonal from lower left to upper right. The reference only shows the house line work, cel shading and finish: match that finish, do not copy its objects.
LEFT: a pair-less oversized knuckle gauntlet, a chunky armoured power fist clenched and punching towards the upper right, matte near-black navy plates with bold flame-orange knuckle guards and one amber energy core on the back of the hand.
MIDDLE: a broad modern energy sword, tip to the upper right, thick white blade with one bright royal-blue energy edge, compact near-black guard, short wrapped grip with a small yellow charm hanging from the pommel.
RIGHT: a palm-sized floating casting device, a thick round disc seen three-quarter from the front, near-black casing, a violet glass lens in the middle with a simple four-pointed star cut into it, two bright yellow orbit rings around it, a short grip handle below.
STYLE: hand-drawn sticker illustration for a bright shonen-manga academy action game. Confident dark navy ink outlines (#14182B), outer contour about twice as thick as inner lines. Cel shading in two or three hard-edged steps, light from the upper left, crisp warm-white highlights. Chunky, toy-like, premium. Strong readable silhouettes, few and large shapes.
Genuinely transparent background: set transparent_background to true. No ground shadow, no white sticker border, no sparkles. ABSOLUTELY NO text, letters, numbers, logos, signatures or watermarks. No airbrushed look, no haze, no neon cyberpunk."""),
 "clerk": (["_tasks/season/raw/pigeons.webp"], HEAD + REF1.replace("pictures are", "picture is").replace("them", "it") + """Square image, 1024x1024, transparent background, one single character.
The attached picture shows two pigeons; use the LEFT-hand plain courier pigeon and keep exactly this design: chubby body, deadpan half-closed eyes, same colours and proportions.
NEW ROLE: the owner of a campus snack kiosk. The pigeon stands behind nothing, three-quarter view facing left, wearing a short flame-orange shop apron (#FF6B14) with one big pocket and a small royal-blue paper cap. One wing is stretched out towards the left as if presenting goods on a shelf, palm up; the other wing holds a chunky yellow price-label gun resting on its shoulder. Deadpan salesman face, one eyebrow raised, very sure of the price. The whole body leans back a little in one clear line of action. Full body, centred, nothing cut off.
STYLE: hand-drawn sticker illustration for a bright shonen-manga academy action game. Confident dark navy ink outlines (#14182B), outer contour about twice as thick as inner lines, varied line weight. Cel shading in two hard-edged steps, light from the upper left, crisp warm-white highlights, finished like a premium collectible toy illustration by a senior illustrator. Strong readable silhouette, large calm shapes.
Genuinely transparent background: set transparent_background to true. No ground shadow, no white sticker border, no sparkles, no scenery. ABSOLUTELY NO text, letters, numbers, logos, signatures or watermarks. No airbrushed look, no haze, no pink."""),
 "motifs": (["_tasks/season/raw/motifs.webp"], HEAD + REF1.replace("pictures are", "picture is").replace("them", "it") + """Landscape image, 1536x1024, solid pure black background. An icon sheet: exactly twelve flat symbols in pure white, four columns and three rows, all the same optical size, each centred in its own equal cell, wide empty black space around every symbol, nothing touching. The attached sheet shows the house style: a few big geometric pieces separated by even black gaps, razor-sharp vector edges, no outline, no grey, no gradient. Same style, twelve NEW symbols.
Row 1: an armoured knuckle gauntlet from the side; a round casting disc with a four-pointed star cut out and one orbit ring; a shield-shaped academy badge with a lightning cut; a wrist radio watch with a short antenna.
Row 2: an energy core cube seen from a corner; a headset with goggles; a square school backpack from the front with two straps; a shopping bag with a smile-shaped handle.
Row 3: a price tag with a hole on a short string; a vending machine from the front with a grid of slots and a tray; a curled dragon head in profile made of four or five big pieces; an open hang-tag toy package with a round ball in it.
ABSOLUTELY NO text, letters, numbers, signatures, watermarks, borders, frames or grid lines."""),
}
def job(key):
    if key in CARDS:
        rows = CARDS[key]; n = {2: "two", 3: "three"}[len(rows)]
        pos = ["LEFT", "RIGHT"] if len(rows) == 2 else POS
        who = "\n".join("%s pack: %s. Colour family: %s." % (pos[i], r[1], r[2]) for i, r in enumerate(rows))
        text = PACK.format(N=n.capitalize(), n=n, WHO=who); ref = ref_cards(key)
    else:
        names, text = OTHER[key]; ref = ref_of(names)
    open(RAW + key + ".txt", "w", encoding="utf-8", newline="\n").write(text)
    d = OUT + "/run_" + key; os.makedirs(d, exist_ok=True)
    t = time.time()
    exe = shutil.which("codex.cmd") or shutil.which("codex")
    p = subprocess.run([exe, "exec", "-m", "gpt-5.6-luna", "--skip-git-repo-check", "-s", "read-only", "--json", "-i", ref, "-"], input=text, cwd=d, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=900)
    open(d + "/log.txt", "w", encoding="utf-8").write(p.stdout + "\n---\n" + p.stderr)
    sid = ""
    for l in p.stdout.splitlines():
        if "thread" in l and "{" in l:
            try:
                j = json.loads(l); sid = j.get("thread_id") or sid
            except Exception: pass
    got = sorted(glob.glob(os.path.expanduser("~/.codex/generated_images/%s/*" % sid))) if sid else []
    for i, g in enumerate(got):
        im = Image.open(g); im.save(OUT + "/%s_%d.png" % (key, i))
    print(key, "exit", p.returncode, "sid", sid, "images", len(got), "%.0fs" % (time.time() - t), flush=True)
with ThreadPoolExecutor(4) as ex: list(ex.map(job, KEYS))
