"""PF-12b 贴图清单：扫全部 texture 导入，按用途分类，对照 Web 包里的实际大小，并试算有损 WebP 能省多少。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/perf/pf12b_tex_inventory.py \
      --pck artifacts/web-perf-20261209-pf00w/site2/index.pck \
      --out artifacts/pf12b [--quality 0.88] [--no-trial]

做什么（只读，不改工程文件）：
1. 扫 游戏源码/ 下所有 importer="texture" 的 .import（跳过 .godot/），读 [params] 里的压缩相关键。
2. 用 _tasks/content_pack/pck_stats.py 解析导出包，按 .import 的 path 把 .ctex 映射回源文件，
   得到「包内字节」和「包内 WebP 是有损 VP8 还是无损 VP8L」。不在包里的（_shots、_tasks、addons 等
   被 exclude_filter 排除的）单独计数，不影响首包。
3. 按目录规则分类（3D 材质 / 3D 特效序列帧 / 全景天空 / 2D 界面 / 传承 / 法诀 / 图标 / 数据贴图），
   并 grep scripts、scenes、shaders、fx 里对该路径或所在目录常量的引用，粗判 3D / 2D 用法写进 hint。
4. 试算（--no-trial 关掉）：用 Pillow 的 libwebp 按 Godot 导入的参数（method=2）
   - 无损：quality=25（Godot 默认 lossless_compression_factor），用来对照包内实际大小、校准试算；
   - 有损：quality=--quality×100、alpha 无损（与 Godot webp_lossy_packer 一致）。
   这是估算，主控重导入、导出后以 pck_stats.py 的实测为准。
5. 输出 <out>/tex_inventory.json（逐张明细）和 tex_inventory.md（分类汇总 + 前 60 张）。
"""
import argparse
import io
import json
import os
import re
import sys
from collections import defaultdict

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, "..", ".."))           # 游戏源码/
sys.path.insert(0, os.path.join(PROJ, "_tasks", "content_pack"))
import pck_stats as ps  # noqa: E402

try:
    from PIL import Image
except ImportError:  # 没装 Pillow 时只出清单，不试算
    Image = None

COMPRESS_KEYS = ("compress/mode", "compress/high_quality", "compress/lossy_quality", "compress/uastc_level",
                 "compress/rdo_quality_loss", "mipmaps/generate", "detect_3d/compress_to", "process/size_limit")
MODE_NAME = {"0": "无损", "1": "有损", "2": "VRAM 压缩", "3": "VRAM 不压缩", "4": "Basis Universal"}

# 分类规则：(正则, 大类, 小类, 建议)；先匹配先得。建议：keep=保持无损；lossy=可改有损 WebP；basis=可评估 Basis；done=已是有损
RULES = [
    # 数据贴图：遮罩 / 噪声 / 高度（浮雕）/ 分色图 / 校正表 —— 一律保持无损
    (r"^assets/inherit/relief/", "数据贴图", "浮雕高度图（card3d 着色器 relief_tex）", "keep"),
    (r"(mask|noise|_lut|lut_|hosei|_normal|_nrm|_n\.png$)", "数据贴图", "遮罩 / 噪声 / 查找表", "keep"),
    # 全景天空
    (r"^assets/sky/", "3D", "全景天空", "basis"),
    # 3D 特效序列帧
    (r"^fx/pixelfx/", "3D", "像素风特效序列帧（pixel_sheet，最近邻）", "keep"),
    (r"^fx/", "3D", "特效贴图（刀光 / 弧刃）", "keep"),
    (r"^assets/inherit/(leishen_zeus|card3d)/", "3D", "传承 3D 特效贴图", "keep"),
    (r"^assets/inherit/draw3d/", "3D", "传承 3D 场景贴图（星空 / 卡背）", "basis"),
    # 3D 材质
    (r"^assets/(creatures|hero|fruit|models)/", "3D", "模型材质（glb 拆出的贴图）", "basis"),
    (r"^assets/inherit/fozhang/", "3D", "模型材质（glb 拆出的贴图）", "basis"),
    (r"^assets/plants/icons/", "2D", "图标（种子 / 作物）", "keep"),
    (r"^assets/plants/", "3D", "模型材质（glb 拆出的贴图）", "basis"),
    (r"^assets/city/shibuya/ads/", "3D", "涩谷广告牌（外置分包内容）", "basis"),
    (r"^assets/city/", "3D", "城市贴图（外置分包内容）", "basis"),
    # 2D
    (r"^assets/inherit/icons_hd/", "2D", "传承大卡立绘（384²）", "lossy"),
    (r"^assets/inherit/icons/", "2D", "传承图标立绘", "lossy"),
    (r"^assets/inherit/draw_scene\.jpg$", "2D", "传承启灵阁背景立绘", "lossy"),
    (r"^assets/inherit/card_back", "2D", "传承卡背", "lossy"),
    (r"^assets/inherit/reel_icons", "2D", "传承卷轴图集", "lossy"),
    (r"^assets/inherit/mats/", "2D", "传承材料图标", "lossy"),
    (r"^assets/inherit/", "2D", "传承其他", "lossy"),
    (r"^assets/fajue/", "2D", "法诀掉落图（代码画的玉牌 / 印章，硬边）", "keep"),
    (r"^assets/ui/touch/", "2D", "触屏按钮图标（硬边）", "keep"),
    (r"^assets/ui/(currency|slot)/", "2D", "小图标（硬边）", "keep"),
    (r"^assets/ui/app/", "2D", "App 图标 / Logo", "lossy"),
    (r"^assets/ui/(realm|hub_icons|shop)/", "2D", "界面插画（境界徽章 / 主城入口 / 商店）", "lossy"),
    (r"^assets/ui/", "2D", "界面其他", "lossy"),
    (r"^assets/tutor/", "2D", "教学", "lossy"),
    (r"^assets/", "其他", "assets 其他", "?"),
]

EXPORT_EXCLUDE = ("_shots/", "_ref/", "_refs/", "_tasks/", "addons/", "修仙秘技图标/", "reports/",
                  "research_notes/", "diagrams/", "修仙段位徽章/")

HINT_3D = re.compile(r"StandardMaterial3D|ShaderMaterial|Sprite3D|QuadMesh|MeshInstance3D|albedo_texture|"
                     r"set_shader_parameter|shader_parameter/|PanoramaSky|Sky|Decal|GPUParticles3D")
HINT_2D = re.compile(r"TextureRect|Sprite2D|TextureButton|StyleBoxTexture|NinePatchRect|draw_texture|"
                     r"add_theme|\bicon\b|Control|CanvasItem|AtlasTexture|Label")


def parse_import(path):
    txt = open(path, "r", encoding="utf-8", errors="replace").read()
    m = re.search(r'^importer="([^"]+)"', txt, re.M)
    if not m or m.group(1) != "texture":
        return None
    params = {}
    sec = ""
    for ln in txt.splitlines():
        if ln.startswith("["):
            sec = ln.strip()
            continue
        if sec == "[params]" and "=" in ln:
            k, v = ln.split("=", 1)
            if k in COMPRESS_KEYS:
                params[k] = v
    paths = re.findall(r'^path(?:\.[a-z0-9_]+)?="res://([^"]+)"', txt, re.M)
    uid = re.search(r'^uid="([^"]+)"', txt, re.M)
    return {"params": params, "dest": paths, "uid": uid.group(1) if uid else ""}


def classify(src):
    for rx, big, small, adv in RULES:
        if re.search(rx, src):
            return big, small, adv
    return "其他", "未归类", "?"


def webp_kind(blob):
    if b"VP8L" in blob[:4096]:
        return "无损"
    if b"VP8 " in blob[:4096]:
        return "有损"
    if b"GST2" == blob[:4]:
        return "其他格式"
    return "?"


def load_refs():
    """scripts/ scenes/ shaders/ fx/ assets/ 下的 .gd/.tscn/.tres/.gdshader 全文，供 grep。"""
    texts = {}
    for top in ("scripts", "scenes", "shaders", "fx", "assets"):
        for root, _, files in os.walk(os.path.join(PROJ, top)):
            for fn in files:
                if fn.endswith((".gd", ".tscn", ".tres", ".gdshader")):
                    p = os.path.join(root, fn)
                    try:
                        texts[os.path.relpath(p, PROJ).replace("\\", "/")] = open(p, encoding="utf-8", errors="replace").read()
                    except OSError:
                        pass
    return texts


def ref_hint(src, uid, texts):
    """返回 (引用文件列表, 3D 线索数, 2D 线索数)。先找完整路径 / uid，找不到再找所在目录常量。"""
    keys = ["res://" + src]
    if uid:
        keys.append(uid)
    hits = []
    for f, t in texts.items():
        if any(k in t for k in keys):
            hits.append(f)
    if not hits:
        d = "res://" + src.rsplit("/", 1)[0] + "/"
        hits = [f for f, t in texts.items() if d in t]
    n3 = n2 = 0
    for f in hits:
        t = texts[f]
        n3 += 1 if (f.endswith(".gdshader") or HINT_3D.search(t)) else 0
        n2 += 1 if HINT_2D.search(t) else 0
    return hits[:6], n3, n2


def _blocks(w, h):
    return ((w + 3) // 4) * ((h + 3) // 4)


def trial(src_abs, quality, mips):
    """Pillow 试算。mips=True 时和 Godot 一样逐级（每级减半到 1×1）各存一份 WebP，大小相加。
    exact=True：透明像素下的 RGB 原样保留（glb 拆出的贴图常见 alpha 全 0 但 RGB 有内容，Godot 包内也是保留的）。"""
    im = Image.open(src_abs)
    im.load()
    w, h = im.size
    has_alpha = im.mode in ("RGBA", "LA", "PA") or (im.mode == "P" and "transparency" in im.info)
    im = im.convert("RGBA" if has_alpha else "RGB")
    if has_alpha and im.getchannel("A").getextrema()[0] == 255:
        has_alpha = False
        im = im.convert("RGB")
    small = im if w * h <= 512 * 512 else im.resize((max(1, w // 4), max(1, h // 4)))
    colors = small.getcolors(maxcolors=4096)
    out = {"w": w, "h": h, "alpha": has_alpha, "colors_le4096": colors is not None,
           "n_colors": len(colors) if colors else None, "mips": mips}
    levels = [im]
    if mips:
        cw, ch = w, h
        while cw > 1 or ch > 1:
            cw, ch = max(1, cw // 2), max(1, ch // 2)
            levels.append(levels[-1].resize((cw, ch), Image.BOX))
    tl = ty = 0
    for lv in levels:
        b = io.BytesIO()
        lv.save(b, "WEBP", lossless=True, quality=25, method=2, exact=True)
        tl += b.tell()
        b = io.BytesIO()
        lv.save(b, "WEBP", lossless=False, quality=int(round(quality * 100)), method=2, alpha_quality=100, exact=True)
        ty += b.tell()
    out["trial_lossless"] = tl
    out["trial_lossy"] = ty
    # 显存估算（按 GPU 实际格式）：现在 WebP 解码后 RGBA8 4 B/px（无 alpha 按 RGB8 3 B/px）；
    # Basis 转码后 BC7 / ASTC 4×4 / ETC2-RGBA / DXT5 都是 1 B/px（16 B / 4×4 块），无 alpha 走 ETC1 / DXT1 时 0.5 B/px。
    # UASTC 原始数据也是 16 B / 块，所以「Basis 包内上限」= 块数 × 16（zstd 只会更小，压多少要实测）。
    px = blk = 0
    cw, ch = w, h
    for _ in levels:
        px += cw * ch
        blk += _blocks(cw, ch)
        cw, ch = max(1, cw // 2), max(1, ch // 2)
    out["vram_now"] = px * (4 if has_alpha else 3)
    out["vram_basis_hi"] = blk * 16
    out["vram_basis_lo"] = blk * (16 if has_alpha else 8)
    out["basis_raw"] = blk * 16
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--pck", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--quality", type=float, default=0.88)
    ap.add_argument("--no-trial", action="store_true")
    a = ap.parse_args()
    os.makedirs(a.out, exist_ok=True)
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")

    pk = ps.read_pck(a.pck)
    pck_by_path = {e["path"]: e for e in pk["ents"]}
    texts = load_refs()

    items = []
    for root, dirs, files in os.walk(PROJ):
        rel_root = os.path.relpath(root, PROJ).replace("\\", "/")
        if rel_root.startswith(".godot"):
            dirs[:] = []
            continue
        for fn in files:
            if not fn.endswith(".import"):
                continue
            ip = os.path.join(root, fn)
            info = parse_import(ip)
            if info is None:
                continue
            src = os.path.relpath(ip, PROJ).replace("\\", "/")[: -len(".import")]
            src_abs = os.path.join(PROJ, src)
            pck_bytes = 0
            kind = ""
            for d in info["dest"]:
                e = pck_by_path.get(d)
                if e:
                    pck_bytes += e["size"]
                    kind = webp_kind(ps.data_of(pk, e)[:4096])
            in_pck = pck_bytes > 0
            big, small, adv = classify(src)
            it = {"src": src, "in_pck": in_pck, "pck_bytes": pck_bytes, "pck_webp": kind,
                  "src_bytes": os.path.getsize(src_abs) if os.path.exists(src_abs) else 0,
                  "params": info["params"], "uid": info["uid"],
                  "cat": big, "sub": small, "advice": adv,
                  "excluded_by_filter": src.startswith(EXPORT_EXCLUDE)}
            if in_pck:
                it["refs"], it["hint3d"], it["hint2d"] = ref_hint(src, info["uid"], texts)
                if Image is not None and not a.no_trial and os.path.exists(src_abs) and not src.endswith(".svg"):
                    try:
                        it.update(trial(src_abs, a.quality, info["params"].get("mipmaps/generate") == "true"))
                    except Exception as ex:  # noqa: BLE001
                        it["trial_err"] = str(ex)
            items.append(it)

    items.sort(key=lambda r: -r["pck_bytes"])
    json.dump({"pck": a.pck, "quality": a.quality, "items": items}, open(os.path.join(a.out, "tex_inventory.json"), "w",
              encoding="utf-8"), ensure_ascii=False, indent=1)

    exp = [r for r in items if r["in_pck"]]
    L = []
    L.append("# PF-12b 贴图清单（%s）" % a.pck)
    L.append("")
    L.append("- 工程里 texture 导入共 %d 张；进包 %d 张，包内 %.2f MB；未进包 %d 张（被 exclude_filter 排除或没被导出）。"
             % (len(items), len(exp), sum(r["pck_bytes"] for r in exp) / 1e6, len(items) - len(exp)))
    kinds = defaultdict(lambda: [0, 0])
    for r in exp:
        kinds[r["pck_webp"]][0] += 1
        kinds[r["pck_webp"]][1] += r["pck_bytes"]
    L.append("- 包内格式：" + "；".join("%s %d 张 %.2f MB" % (k, v[0], v[1] / 1e6) for k, v in kinds.items()))
    modes = defaultdict(int)
    for r in exp:
        modes[MODE_NAME.get(r["params"].get("compress/mode", "?"), "?")] += 1
    L.append("- 进包贴图的 compress/mode：" + "；".join("%s %d" % kv for kv in modes.items()))
    L.append("- 试算列是 Pillow libwebp（method=2）的估算，有损质量 %.2f；「试算无损 / 包内」用来校准估算口径。" % a.quality)
    L.append("")
    L.append("## 按用途分类（只算进包的）")
    L.append("")
    L.append("| 大类 | 小类 | 建议 | 张数 | 源 MB | 包内 MB | 其中已有损 | 试算无损 MB | 试算有损 MB | 有损可省 MB "
             "| 显存现 MB | 显存 Basis MB | Basis 包内上限 MB | 当前导入设置 |")
    L.append("| --- | --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |")
    grp = defaultdict(list)
    for r in exp:
        grp[(r["cat"], r["sub"], r["advice"])].append(r)
    for (big, small, adv), rs in sorted(grp.items(), key=lambda kv: -sum(x["pck_bytes"] for x in kv[1])):
        pb = sum(x["pck_bytes"] for x in rs)
        sb = sum(x["src_bytes"] for x in rs)
        lossy_n = sum(1 for x in rs if x["pck_webp"] == "有损")
        tl = sum(x.get("trial_lossless", 0) for x in rs)
        ty = sum(x.get("trial_lossy", x["pck_bytes"]) if x["pck_webp"] != "有损" else x["pck_bytes"] for x in rs)
        sav = sum(max(0, x["pck_bytes"] - x.get("trial_lossy", x["pck_bytes"])) for x in rs if x["pck_webp"] == "无损")
        sets = defaultdict(int)
        for x in rs:
            p = x["params"]
            sets["mode=%s%s mip=%s" % (p.get("compress/mode", "?"),
                                      ("/q" + p.get("compress/lossy_quality", "")) if p.get("compress/mode") == "1" else "",
                                      p.get("mipmaps/generate", "?"))] += 1
        vn = sum(x.get("vram_now", 0) for x in rs)
        vbl = sum(x.get("vram_basis_lo", 0) for x in rs)
        vbh = sum(x.get("vram_basis_hi", 0) for x in rs)
        braw = sum(x.get("basis_raw", 0) for x in rs)
        L.append("| %s | %s | %s | %d | %.2f | %.2f | %d | %.2f | %.2f | %.2f | %.1f | %s | %.2f | %s |"
                 % (big, small, adv, len(rs), sb / 1e6, pb / 1e6, lossy_n, tl / 1e6, ty / 1e6, sav / 1e6,
                    vn / 1e6, ("%.1f" % (vbh / 1e6)) if vbl == vbh else "%.1f～%.1f" % (vbl / 1e6, vbh / 1e6),
                    braw / 1e6, "，".join("%s ×%d" % kv for kv in sets.items())))
    tot_sav = sum(max(0, x["pck_bytes"] - x.get("trial_lossy", x["pck_bytes"])) for x in exp
                  if x["pck_webp"] == "无损" and x["advice"] == "lossy")
    L.append("")
    L.append("「建议 = lossy」的各类若全改有损 %.2f，试算可省 %.2f MB（估算）。" % (a.quality, tot_sav / 1e6))
    L.append("")
    L.append("## 进包最大的前 60 张")
    L.append("")
    L.append("| # | 源文件 | 尺寸 | alpha | 色数≤4096 | 分类 | 建议 | 包内格式 | 包内 KB | 试算无损 KB | 试算有损 KB | 引用（3D/2D 线索） |")
    L.append("| ---: | --- | --- | --- | --- | --- | --- | --- | ---: | ---: | ---: | --- |")
    for i, r in enumerate(exp[:60], 1):
        L.append("| %d | `%s` | %s | %s | %s | %s / %s | %s | %s | %.0f | %.0f | %.0f | %s（%s/%s） |"
                 % (i, r["src"], "%d×%d" % (r.get("w", 0), r.get("h", 0)), "有" if r.get("alpha") else "无",
                    "是" if r.get("colors_le4096") else "否", r["cat"], r["sub"], r["advice"], r["pck_webp"],
                    r["pck_bytes"] / 1e3, r.get("trial_lossless", 0) / 1e3, r.get("trial_lossy", 0) / 1e3,
                    "、".join(x.rsplit("/", 1)[-1] for x in r.get("refs", [])[:3]), r.get("hint3d", 0), r.get("hint2d", 0)))
    unk = [r for r in exp if r["advice"] == "?"]
    if unk:
        L.append("")
        L.append("## 未归类（要人工看）")
        for r in unk:
            L.append("- `%s` %.0f KB" % (r["src"], r["pck_bytes"] / 1e3))
    open(os.path.join(a.out, "tex_inventory.md"), "w", encoding="utf-8").write("\n".join(L) + "\n")
    print("\n".join(L[:60]))


if __name__ == "__main__":
    main()
