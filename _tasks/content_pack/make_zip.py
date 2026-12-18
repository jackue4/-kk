"""PF-60 平台 ZIP 尺寸实测：把一份 Web 导出 + 一个服务端入口整理成 static-zip/prebuilt-v1，打 ZIP，量四项尺寸。
只打包、只测量，不上传（联机开发规则第 10 节；package-static-zip skill「发布边界」）。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/content_pack/make_zip.py \
      --site artifacts/web-perf-20261209-pf00w/site2 \
      --server artifacts/pf60/server_ref/placeholder/server.mjs \
      --lock 服务端/spike-pf43/platform/package-lock.json \
      --skill artifacts/pf60/tools/static-zip-skill \
      --out artifacts/pf60 [--name xiuxian-pf60-site2] [--strip-pck 前缀,前缀 …]

步骤：
1. 在 <out>/stage_<name>/ 建暂存目录：manifest.json、package-lock.json、src/client/（导出产物，去掉 probe_*.html 这类
   测量页）、src/server/server.mjs（唯一一个文件）。
2. 用 skill 的 prepare-workbench-server.mjs（--skill 指向一份已 `npm ci --offline` 的副本，skill 目录本身不动）
   写 manifest.server 的字节数、SHA-256、build 信息。目标 Node 版本取 skill 示例 22.22.2（真实交付按平台契约填）。
3. 按 skill 的写法从暂存根打 ZIP（deflate，等级 6 ≈ `zip -r` 默认；带目录条目，和 `zip -r` 一致）。
4. 重新读 ZIP：条目数（含 / 不含目录条目）、ZIP 字节数、解压后合计、服务端入口字节数、ZIP 的 SHA-256；
   对照上限 ≤ 2000 条、≤ 50 MiB、≤ 200 MiB、≤ 20 MiB。
5. --strip-pck：只为量「首包去掉方案要外置的内容后压缩后多大」，用 pck_stats.py 的读法把 index.pck 里
   源路径以这些前缀开头的项去掉，重写一个 pck 放进暂存目录再打 ZIP。这个包少了资源，不能运行，只看尺寸。
结果写 <out>/zip_<name>.json，并打印一张 Markdown 表。
"""
import argparse
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import zipfile
from pathlib import Path

MiB = 1048576
LIMITS = {"entries": 2000, "zip": 50 * MiB, "unzipped": 200 * MiB, "server": 20 * MiB}
ALIGN = 32


def load_pck_stats():
    import importlib.util
    sys.dont_write_bytecode = True  # 不在 _tasks 里留 __pycache__
    spec = importlib.util.spec_from_file_location("pck_stats", str(Path(__file__).with_name("pck_stats.py")))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def strip_pck(src, dst, prefixes):
    """按源路径前缀删项，重写 pck（布局同 _tasks/web_mem/pck_patch.py：头 + 32 字节对齐正文 + 目录表）。"""
    ps = load_pck_stats()
    pk = ps.read_pck(src)
    owner = ps.map_owners(pk)
    pk["f"].seek(0)
    head = bytearray(pk["f"].read(40))
    file_base = struct.unpack_from("<Q", head, 24)[0]
    pk["f"].seek(0)
    head = bytearray(pk["f"].read(file_base))  # 头（含保留字段）原样保留，正文从 file_base 开始
    keep, dropped, dropped_bytes = [], 0, 0
    for e in pk["ents"]:
        s = ps.source_of(e["path"], owner)
        if any(s.startswith(p) for p in prefixes):
            dropped += 1
            dropped_bytes += e["size"]
            continue
        keep.append(e)
    # 目录项里的 md5 原样带过去：重读一遍原目录拿 md5 和 flags
    f = pk["f"]
    f.seek(pk["dir_off"])
    n = struct.unpack("<I", f.read(4))[0]
    meta = {}
    for _ in range(n):
        ln = struct.unpack("<I", f.read(4))[0]
        p = f.read(ln).rstrip(b"\0").decode("utf-8").removeprefix("res://")
        f.read(16)
        md5 = f.read(16)
        fl = struct.unpack("<I", f.read(4))[0]
        meta[p] = (md5, fl, ln)
    with open(dst, "wb") as out:
        out.write(bytes(head))
        pos = len(head)
        offs = []
        for e in keep:
            pad = (-pos) % ALIGN
            out.write(b"\0" * pad)
            pos += pad
            offs.append(pos - file_base)
            out.write(ps.data_of(pk, e))
            pos += e["size"]
        pad = (-pos) % ALIGN
        out.write(b"\0" * pad)
        pos += pad
        diroff = pos
        out.write(struct.pack("<I", len(keep)))
        for e, o in zip(keep, offs):
            md5, fl, _ = meta[e["path"]]
            # 原目录里的路径是否带 res:// 前缀：照原样写回
            raw = _raw_path(pk, e["path"])
            pb = raw + b"\0" * ((4 - len(raw) % 4) % 4)
            out.write(struct.pack("<I", len(pb)) + pb + struct.pack("<QQ", o, e["size"]) + md5 + struct.pack("<I", fl))
        out.seek(32)  # 头里 dir_offset 在第 32～40 字节（file_base 在 24～32）
        out.write(struct.pack("<Q", diroff))
    return {"kept": len(keep), "dropped": dropped, "dropped_bytes": dropped_bytes, "bytes": os.path.getsize(dst)}


_RAW = {}


def _raw_path(pk, p):
    if not _RAW:
        f = pk["f"]
        f.seek(pk["dir_off"])
        n = struct.unpack("<I", f.read(4))[0]
        for _ in range(n):
            ln = struct.unpack("<I", f.read(4))[0]
            raw = f.read(ln).rstrip(b"\0")
            f.read(36)
            _RAW[raw.decode("utf-8").removeprefix("res://")] = raw
    return _RAW[p]


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fp:
        for b in iter(lambda: fp.read(1 << 20), b""):
            h.update(b)
    return h.hexdigest()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--site", required=True)
    ap.add_argument("--server", required=True)
    ap.add_argument("--lock", required=True)
    ap.add_argument("--skill", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--name", default="xiuxian-pf60")
    ap.add_argument("--strip-pck", default="")
    ap.add_argument("--node-version", default="22.22.2")
    ap.add_argument("--keep-stage", action="store_true")
    a = ap.parse_args()

    out = Path(a.out)
    stage = out / ("stage_" + a.name)
    if stage.exists():
        shutil.rmtree(stage)
    client = stage / "src" / "client"
    server = stage / "src" / "server"
    client.mkdir(parents=True)
    server.mkdir(parents=True)

    skipped = []
    for fn in sorted(os.listdir(a.site)):
        p = Path(a.site) / fn
        if not p.is_file():
            continue
        if fn.startswith("probe_") or fn.endswith((".gz", ".br")) or fn in (".DS_Store",):
            skipped.append(fn)
            continue
        shutil.copy2(p, client / fn)

    strip_info = None
    if a.strip_pck:
        prefixes = [s.strip() for s in a.strip_pck.split(",") if s.strip()]
        (client / "index.pck").unlink()
        strip_info = strip_pck(str(Path(a.site) / "index.pck"), str(client / "index.pck"), prefixes)
        strip_info["prefixes"] = prefixes

    shutil.copy2(a.server, server / "server.mjs")
    shutil.copy2(a.lock, stage / "package-lock.json")
    manifest = {
        "gameId": "g_unassigned_pf60",
        "version": "0.0.1-pf60",
        "profile": "static-zip/prebuilt-v1",
        "clientEntry": "src/client/index.html",
        "serverEntry": "src/server/server.mjs",
        "protocolVersion": "colyseus-0.18",
        "multiplayer": {"minPlayers": 1, "maxPlayers": 8, "modes": ["casual"], "spectate": False,
                        "reconnectSeconds": 10, "roomsPerServer": 4},
    }
    (stage / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    prep = subprocess.run(["node", str(Path(a.skill) / "scripts" / "prepare-workbench-server.mjs"), str(stage),
                           "--node-version", a.node_version, "--platform", "linux/amd64"],
                          capture_output=True, text=True, encoding="utf-8")
    prep_msg = (prep.stdout + prep.stderr).strip()

    zpath = out / (a.name + ".zip")
    if zpath.exists():
        zpath.unlink()
    with zipfile.ZipFile(zpath, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
        for root, dirs, files in os.walk(stage):
            dirs.sort()
            rel_root = Path(root).relative_to(stage).as_posix()
            if rel_root != ".":
                z.write(root, rel_root + "/")
            for fn in sorted(files):
                full = Path(root) / fn
                arc = Path(full).relative_to(stage).as_posix()
                z.write(full, arc)

    with zipfile.ZipFile(zpath) as z:
        infos = z.infolist()
        files = [i for i in infos if not i.is_dir()]
        unz = sum(i.file_size for i in infos)
        per = {i.filename: {"raw": i.file_size, "zip": i.compress_size} for i in files}
        mf = json.loads(z.read("manifest.json"))
    srv_bytes = (server / "server.mjs").stat().st_size
    zbytes = zpath.stat().st_size
    res = {
        "zip": str(zpath), "zip_bytes": zbytes, "zip_sha256": sha256(zpath),
        "entries_total": len(infos), "entries_files": len(files), "unzipped_bytes": unz,
        "server_bytes": srv_bytes, "skipped_from_site": skipped, "prepare": prep_msg, "prepare_rc": prep.returncode,
        "manifest_server": mf.get("server"), "per_file": per, "strip": strip_info,
        "limits": LIMITS,
        "ok": {"entries": len(infos) <= LIMITS["entries"], "zip": zbytes <= LIMITS["zip"],
               "unzipped": unz <= LIMITS["unzipped"], "server": srv_bytes <= LIMITS["server"]},
    }
    (out / ("zip_" + a.name + ".json")).write_text(json.dumps(res, ensure_ascii=False, indent=1), encoding="utf-8")

    def row(name, v, lim, unit):
        if unit == "MiB":
            return "| %s | %d 字节（%.2f MiB） | ≤ %d MiB | %s |" % (name, v, v / MiB, lim // MiB, "通过" if v <= lim else "**超限**")
        return "| %s | %d | ≤ %d | %s |" % (name, v, lim, "通过" if v <= lim else "**超限**")

    print("# %s" % zpath)
    if strip_info:
        print("- 去掉前缀 %s：删 %d 项 %.2f MB，剩 %d 项，新 index.pck %d 字节（只量尺寸，不能运行）"
              % ("、".join(strip_info["prefixes"]), strip_info["dropped"], strip_info["dropped_bytes"] / 1e6,
                 strip_info["kept"], strip_info["bytes"]))
    print("- prepare-workbench-server：rc=%d %s" % (prep.returncode, prep_msg))
    print("- ZIP SHA-256：%s" % res["zip_sha256"])
    print("| 项 | 读数 | 上限 | 结论 |")
    print("| --- | ---: | ---: | --- |")
    print(row("条目数（含目录条目；文件 %d 个）" % len(files), len(infos), LIMITS["entries"], ""))
    print(row("压缩后（ZIP 字节）", zbytes, LIMITS["zip"], "MiB"))
    print(row("解压后合计", unz, LIMITS["unzipped"], "MiB"))
    print(row("服务端入口", srv_bytes, LIMITS["server"], "MiB"))
    print("\n| 文件 | 原始字节 | ZIP 内压缩后字节 | 压缩比 |")
    print("| --- | ---: | ---: | ---: |")
    for k, v in sorted(per.items(), key=lambda kv: -kv[1]["raw"]):
        print("| `%s` | %d | %d | %.3f |" % (k, v["raw"], v["zip"], v["zip"] / max(v["raw"], 1)))
    if not a.keep_stage:
        shutil.rmtree(stage)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
