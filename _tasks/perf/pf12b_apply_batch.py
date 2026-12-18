"""PF-12b 分批改贴图 .import 的压缩键（只改压缩相关的键，别的键、行尾、顺序一律不动）。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/perf/pf12b_apply_batch.py --batch 1 [--dry-run]
  python -I 游戏源码/_tasks/perf/pf12b_apply_batch.py --list           # 只列出各批文件和要改的键

做什么：
1. 改之前把原 .import 原样复制到 artifacts/pf12b/import_backup/<相对 游戏源码/ 的路径>（目录结构不变）。
   备份已存在时不覆盖，保证备份永远是「PF-12b 动手前」的版本。
2. 只替换 [params] 段里本批列出的键（compress/mode、compress/lossy_quality、compress/uastc_level、
   compress/rdo_quality_loss）的值；键不存在就报错停下，不新增键。
3. 写 artifacts/pf12b/import_backup/manifest_batch<N>.json：每个文件改了哪些键、旧值、新值。
还原：python -I 游戏源码/_tasks/perf/pf12b_restore.py（见该脚本说明）。
本脚本不运行 Godot；改完由主控 --import 重导入。
"""
import argparse
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, "..", ".."))                 # 游戏源码/
ROOT = os.path.normpath(os.path.join(PROJ, ".."))                       # xiuxian-RPG/
BACKUP = os.path.join(ROOT, "artifacts", "pf12b", "import_backup")

ALLOWED = ("compress/mode", "compress/lossy_quality", "compress/uastc_level", "compress/rdo_quality_loss")

# compress/mode：0 无损，1 有损 WebP，2 VRAM 压缩，3 VRAM 不压缩，4 Basis Universal（Godot 4.7 resource_importer_texture.cpp）
LOSSY_090 = {"compress/mode": "1", "compress/lossy_quality": "0.9"}
# Basis：UASTC + zstd（项目设置 rendering/textures/basis_universal/zstd_supercompression 默认 true，等级 6）。
# uastc_level 2 = Medium（编码质量，只影响编辑器导入耗时）；像素风不开 RDO，天空用 basisu 默认的 0.5。
BASIS_PIXEL = {"compress/mode": "4", "compress/uastc_level": "2", "compress/rdo_quality_loss": "0.0"}
BASIS_SKY = {"compress/mode": "4", "compress/uastc_level": "2", "compress/rdo_quality_loss": "0.5"}

HD = ["hualong", "chiya_longshi", "chaohuang_fenhai", "shenxiang_hanyue", "zhoutian_xingpan", "yecha_zhenshayin",
      "zhumian_xiangmo", "danfeng_huanyang", "jinhu_lieshanzhao", "jiuxiao_yinlei", "jingang_fozhang",
      "yinyang_youyu", "leishen_zeus"]

BATCHES = {
    # 第一批 A：传承最大的几张 2D 立绘 → 有损 WebP 0.90（降包体，显存不变）
    # 第一批 B：常驻的 3D 像素特效序列帧 + 两张全景天空 → Basis Universal（降显存，包体待实测）
    "1": [("assets/inherit/draw_scene.jpg", LOSSY_090),
          ("assets/inherit/card_back.png", LOSSY_090)]
         + [("assets/inherit/icons_hd/%s.png" % n, LOSSY_090) for n in HD]
         + [("fx/pixelfx/%s.png" % n, BASIS_PIXEL) for n in
            ("fire_burst", "plasma_explosion", "implosion", "crit_hit", "fireball", "parry", "hit_spark")]
         + [("assets/sky/hub_pano.jpg", BASIS_SKY), ("assets/sky/space_pano.jpg", BASIS_SKY)],
}


def patch_text(raw, changes):
    """raw: bytes。逐行替换 [params] 段里的键值，保留原行尾。返回 (新 bytes, [(键, 旧, 新)])。"""
    lines = raw.split(b"\n")
    sec = b""
    done = {}
    for i, ln in enumerate(lines):
        s = ln.rstrip(b"\r")
        if s.startswith(b"["):
            sec = s
            continue
        if sec != b"[params]" or b"=" not in s:
            continue
        k, v = s.split(b"=", 1)
        key = k.decode("utf-8")
        if key in changes:
            nv = changes[key].encode("utf-8")
            done[key] = (v.decode("utf-8"), changes[key])
            lines[i] = k + b"=" + nv + (b"\r" if ln.endswith(b"\r") else b"")
    missing = [k for k in changes if k not in done]
    if missing:
        raise SystemExit("缺少键 %s，不新增键，停下" % missing)
    return b"\n".join(lines), [(k, o, n) for k, (o, n) in done.items()]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--batch")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--list", action="store_true")
    a = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if a.list:
        for b, items in BATCHES.items():
            print("第 %s 批：%d 个" % (b, len(items)))
            for src, ch in items:
                print("  %s  %s" % (src, ch))
        return
    if a.batch not in BATCHES:
        raise SystemExit("--batch 只能是 %s" % list(BATCHES))
    items = BATCHES[a.batch]
    for src, ch in items:
        bad = [k for k in ch if k not in ALLOWED]
        if bad:
            raise SystemExit("不允许改的键：%s" % bad)
        if not os.path.exists(os.path.join(PROJ, src + ".import")):
            raise SystemExit("找不到 %s.import" % src)

    manifest = []
    for src, ch in items:
        ip = os.path.join(PROJ, src + ".import")
        raw = open(ip, "rb").read()
        new, diff = patch_text(raw, ch)
        bp = os.path.join(BACKUP, src + ".import")
        real = [(k, o, n) for k, o, n in diff if o != n]
        print("%s %s：%s" % ("[试]" if a.dry_run else "[改]", src,
                            "，".join("%s %s→%s" % d for d in real) or "已是目标值"))
        manifest.append({"src": src, "import": src + ".import", "changes": [list(d) for d in diff]})
        if a.dry_run:
            continue
        if not os.path.exists(bp):
            os.makedirs(os.path.dirname(bp), exist_ok=True)
            shutil.copy2(ip, bp)
        if new != raw:
            open(ip, "wb").write(new)
    if not a.dry_run:
        os.makedirs(BACKUP, exist_ok=True)
        json.dump({"batch": a.batch, "files": manifest}, open(os.path.join(BACKUP, "manifest_batch%s.json" % a.batch),
                  "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        print("备份：%s；清单：manifest_batch%s.json" % (BACKUP, a.batch))


if __name__ == "__main__":
    main()
