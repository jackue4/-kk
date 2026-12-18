"""PF-12b 一键还原：把 artifacts/pf12b/import_backup/ 里备份的原 .import 拷回 游戏源码/。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/perf/pf12b_restore.py                 # 还原全部备份
  python -I 游戏源码/_tasks/perf/pf12b_restore.py --batch 1       # 只还原第 1 批（按 manifest_batch1.json）
  python -I 游戏源码/_tasks/perf/pf12b_restore.py --prefix assets/sky/   # 只还原某个目录（例如只撤天空）
  加 --dry-run 只列出不拷。

还原后要让 Godot 重导入（主控跑 --import），.godot/imported 里的产物才会变回去。
备份是 PF-12b 动手前的原文件；Godot 重导入时可能改写过 .import（例如 metadata），还原会整份覆盖回原样。
"""
import argparse
import json
import os
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.normpath(os.path.join(HERE, "..", ".."))
ROOT = os.path.normpath(os.path.join(PROJ, ".."))
BACKUP = os.path.join(ROOT, "artifacts", "pf12b", "import_backup")


def all_backups():
    out = []
    for root, _, files in os.walk(BACKUP):
        for fn in files:
            if fn.endswith(".import"):
                out.append(os.path.relpath(os.path.join(root, fn), BACKUP).replace("\\", "/"))
    return sorted(out)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--batch")
    ap.add_argument("--prefix", default="")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    if a.batch:
        m = json.load(open(os.path.join(BACKUP, "manifest_batch%s.json" % a.batch), encoding="utf-8"))
        rels = [f["import"] for f in m["files"]]
    else:
        rels = all_backups()
    rels = [r for r in rels if r.startswith(a.prefix)]
    n = 0
    for r in rels:
        src = os.path.join(BACKUP, r)
        dst = os.path.join(PROJ, r)
        if not os.path.exists(src):
            print("没有备份，跳过：%s" % r)
            continue
        same = os.path.exists(dst) and open(src, "rb").read() == open(dst, "rb").read()
        print("%s %s%s" % ("[试]" if a.dry_run else "[还原]", r, "（已与备份一致）" if same else ""))
        if not a.dry_run and not same:
            shutil.copy2(src, dst)
        n += 1
    print("共 %d 个。还原后请主控重导入：Godot --headless --path 游戏源码 --import" % n)


if __name__ == "__main__":
    main()
