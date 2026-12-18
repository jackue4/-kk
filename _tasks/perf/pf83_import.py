"""PF-83 大厅大贴图的 .import 备选方案（交付时**一组都没应用**：天空要用户看图确认，其余要主控权衡包体 L-08）。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/perf/pf83_import.py --list                       # 列出各组和要改的键
  python -I 游戏源码/_tasks/perf/pf83_import.py --apply sky1k [--dry-run]     # 应用一组（先备份）
  python -I 游戏源码/_tasks/perf/pf83_import.py --restore [--group sky1k] [--dry-run]   # 一键还原（全部 / 一组）
应用 / 还原后由主控 --import 重导入。

组（同一张图只能挑一组；改前自动备份，备份已存在不覆盖，保证是「PF-83 动手前」的版本）：
  sky1k        S1 两张全景天空缩到 1024×512（process/size_limit=1024）。显存 6→1.5 MB / 张（RGB8）。改画面：要用户确认
  sky_basis    S2 两张天空改 Basis（UASTC，RDO 0.5）。显存 6→2 MB / 张；包体 +2.19 MB（PF-12b 实测，已撤回过）。改画面
  sky_basis1k  S3 = S1 + S2。显存 6→0.5 MB / 张；包体约 +0.3～0.7 MB（估算）。改画面
  cards        传承卡背 card_back / card_back_mono 改 Basis（UASTC，不开 RDO）。显存约 2.0→0.5 MB / 张（含 mip，估算）；包体估 +0.2～0.6 MB
  narmaya      娜露梅刀光贴图 kiseki_00 / kiseki_01 / 000_uti_hosei13 改 Basis。显存约 1.4 / 1.4 / 1.3 → 0.35 MB（估算）
备份：artifacts/pf83/import_backup/<相对 游戏源码/ 的路径>.import；每次应用写 manifest_<组>.json。
只改下面列出的键；键不存在就停下，不新增键；保留原行尾。本脚本不运行 Godot。
"""
import argparse
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, "..", ".."))                 # 游戏源码/
ROOT = os.path.normpath(os.path.join(PROJ, ".."))                       # xiuxian-RPG/
BACKUP = os.path.join(ROOT, "artifacts", "pf83", "import_backup")

ALLOWED = ("compress/mode", "compress/uastc_level", "compress/rdo_quality_loss", "process/size_limit")
SKY = ("assets/sky/hub_pano.jpg", "assets/sky/space_pano.jpg")
LIMIT_1K = {"process/size_limit": "1024"}
BASIS_SKY = {"compress/mode": "4", "compress/uastc_level": "2", "compress/rdo_quality_loss": "0.5"}
BASIS = {"compress/mode": "4", "compress/uastc_level": "2", "compress/rdo_quality_loss": "0.0"}

GROUPS = {
    "sky1k": [(p, LIMIT_1K) for p in SKY],
    "sky_basis": [(p, BASIS_SKY) for p in SKY],
    "sky_basis1k": [(p, dict(BASIS_SKY, **LIMIT_1K)) for p in SKY],
    "cards": [("assets/inherit/card_back.png", BASIS), ("assets/inherit/card_back_mono.png", BASIS)],
    "narmaya": [("fx/narmaya/kiseki_00_tu_0000.png", BASIS), ("fx/narmaya/kiseki_01_tu_0000.png", BASIS),
                ("fx/narmaya/000_uti_hosei13.png", BASIS)],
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
            done[key] = (v.decode("utf-8"), changes[key])
            lines[i] = k + b"=" + changes[key].encode("utf-8") + (b"\r" if ln.endswith(b"\r") else b"")
    missing = [k for k in changes if k not in done]
    if missing:
        raise SystemExit("缺少键 %s，不新增键，停下" % missing)
    return b"\n".join(lines), [(k, o, n) for k, (o, n) in done.items()]


def files_of(group):
    if group:
        if group not in GROUPS:
            raise SystemExit("--group 只能是 %s" % list(GROUPS))
        return [src for src, _ in GROUPS[group]]
    out = []
    for items in GROUPS.values():
        for src, _ in items:
            if src not in out:
                out.append(src)
    return out


def apply(group, dry):
    items = GROUPS[group]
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
        real = [(k, o, n) for k, o, n in diff if o != n]
        print("%s %s：%s" % ("[试]" if dry else "[改]", src, "，".join("%s %s→%s" % d for d in real) or "已是目标值"))
        manifest.append({"src": src, "changes": [list(d) for d in diff]})
        if dry:
            continue
        bp = os.path.join(BACKUP, src + ".import")
        if not os.path.exists(bp):
            os.makedirs(os.path.dirname(bp), exist_ok=True)
            shutil.copy2(ip, bp)
        if new != raw:
            open(ip, "wb").write(new)
    if not dry:
        os.makedirs(BACKUP, exist_ok=True)
        with open(os.path.join(BACKUP, "manifest_%s.json" % group), "w", encoding="utf-8") as f:
            json.dump({"group": group, "files": manifest}, f, ensure_ascii=False, indent=1)
        print("备份：%s；改完请主控重导入（--import）" % BACKUP)


def restore(group, dry):
    n = 0
    for src in files_of(group):
        bp = os.path.join(BACKUP, src + ".import")
        ip = os.path.join(PROJ, src + ".import")
        if not os.path.exists(bp):
            continue
        same = open(bp, "rb").read() == open(ip, "rb").read()
        print("%s %s%s" % ("[试]" if dry else "[还原]", src, "（本来就一样）" if same else ""))
        if not dry and not same:
            shutil.copy2(bp, ip)
        n += 1
    print("共 %d 个有备份%s" % (n, "；还原后请主控重导入（--import）" if n and not dry else ""))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--list", action="store_true")
    ap.add_argument("--apply")
    ap.add_argument("--restore", action="store_true")
    ap.add_argument("--group")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if a.list:
        for g, items in GROUPS.items():
            print("%s：" % g)
            for src, ch in items:
                print("  %s  %s" % (src, ch))
        return
    if a.apply:
        if a.apply not in GROUPS:
            raise SystemExit("--apply 只能是 %s" % list(GROUPS))
        apply(a.apply, a.dry_run)
        return
    if a.restore:
        restore(a.group, a.dry_run)
        return
    print(__doc__)


if __name__ == "__main__":
    main()
