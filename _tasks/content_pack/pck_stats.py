"""PF-60 首包构成统计：直接解析 Godot 4 PCK 目录表，不运行 Godot。

用法：
  python -I _tasks/content_pack/pck_stats.py <index.pck> [--json 输出.json] [--top 30] [--deflate]
  python -I _tasks/content_pack/pck_stats.py <新.pck> --diff <旧.pck> [--json 输出.json]

做什么：
1. 读 PCK 头和目录表（格式 3/4，与 _tasks/web_mem/pck_patch.py 同一布局），列出每一项的路径、字节数。
2. 把导入产物（.godot/imported/*.ctex、*.scn …）和导出转换产物（.godot/exported/…、*.gdc）
   通过包里的 *.import / *.remap 文本映射回它们的源文件，这样统计能按「工程源目录」归类，
   而不是全堆在 .godot/ 下面。
3. 按顶层目录、两级目录、资源分包方案 1.1 节的分类汇总文件数和字节数，列出最大的前 N 项。
4. --deflate：对每一项做一次 zlib 等级 6 的 raw deflate（和 ZIP 默认的 deflate 同一算法），
   得到「这一项放进 ZIP 后大约多大」。PCK 在 ZIP 里是一整个条目，deflate 窗口只有 32 KB，
   所以逐项压缩之和与整包压缩只差几 KB 量级，可以按分类相减估算「去掉某些内容后首包压缩后多大」。
5. --diff：两个 PCK 按源目录对比，解释包体涨在哪里。

只读，不改任何文件；--json 把明细写到指定路径（建议放 artifacts/pf60/）。
"""
import argparse
import json
import re
import struct
import sys
import zlib
from collections import defaultdict

# 资源分包方案 1.1 节的分类（按源路径前缀匹配，先匹配先得）
PLAN_CATS = [
    ("assets/creatures/", "怪物模型 assets/creatures（方案：分包候选）"),
    ("assets/city/shibuya/", "涩谷 assets/city/shibuya（方案：分包候选）"),
    ("assets/city/", "assets/city 其他"),
    ("assets/tutor/", "新手教学 assets/tutor（CD-02 待定）"),
    ("assets/inherit/", "传承 assets/inherit（暂不拆）"),
    # 保留通用地图分类，因为工具也用于检查历史 PCK。
    ("maps/", "maps"),
    ("assets/", "assets 其他（主包公共资源）"),
    ("scripts/", "脚本 scripts"),
    ("scenes/", "场景 scenes"),
    ("shaders/", "着色器 shaders"),
    ("fx/", "特效 fx"),
]

IMPORT_PATH_RE = re.compile(r'^\s*path(?:\.[A-Za-z0-9_]+)?\s*=\s*"res://([^"]+)"', re.M)


def read_pck(path):
    f = open(path, "rb")
    head = f.read(112)
    if head[:4] != b"GDPC":
        raise SystemExit("不是 GDPC：" + path)
    fmt, major, minor, patch, flags = struct.unpack("<IIIII", head[4:24])
    base, diroff = struct.unpack("<QQ", head[24:40])
    if fmt not in (3, 4):
        raise SystemExit("PCK 格式 %d 未验证" % fmt)
    if flags & 1:
        raise SystemExit("PCK 目录已加密，不能统计")
    f.seek(0, 2)
    total = f.tell()
    f.seek(diroff)
    n = struct.unpack("<I", f.read(4))[0]
    ents = []
    for _ in range(n):
        ln = struct.unpack("<I", f.read(4))[0]
        p = f.read(ln).rstrip(b"\0").decode("utf-8")
        off, size = struct.unpack("<QQ", f.read(16))
        f.read(16)  # md5
        fl = struct.unpack("<I", f.read(4))[0]
        abs_off = off + (base if flags & 2 else 0)
        if abs_off + size > total:
            raise SystemExit("目录项越界：%s" % p)
        ents.append({"path": p.removeprefix("res://"), "off": abs_off, "size": size, "flags": fl})
    return {"f": f, "fmt": fmt, "ver": "%d.%d.%d" % (major, minor, patch), "flags": flags, "total": total,
            "dir_off": diroff, "dir_bytes": total - diroff, "ents": ents}


def data_of(pk, e):
    pk["f"].seek(e["off"])
    return pk["f"].read(e["size"])


def map_owners(pk):
    """导入 / 导出产物 → 源文件路径。读包里每个 .import / .remap 的 [remap] path。"""
    owner = {}
    for e in pk["ents"]:
        p = e["path"]
        if p.endswith(".import") or p.endswith(".remap"):
            src = p.rsplit(".", 1)[0]
            try:
                txt = data_of(pk, e).decode("utf-8", "replace")
            except Exception:
                continue
            for m in IMPORT_PATH_RE.finditer(txt):
                owner[m.group(1)] = src
    return owner


def source_of(p, owner):
    if p in owner:
        return owner[p]
    if p.endswith(".import") or p.endswith(".remap"):
        return p.rsplit(".", 1)[0]
    return p


def plan_cat(src):
    for pre, name in PLAN_CATS:
        if src.startswith(pre):
            return name
    if src.startswith(".godot/"):
        return "引擎元数据 .godot（未映射的缓存、uid 表等）"
    return "其他（根目录文件：project.binary、图标、总线布局等）"


def dir_key(src, depth):
    parts = src.split("/")
    if len(parts) <= depth:
        return "/".join(parts[:-1]) + "/" if len(parts) > 1 else "(根)"
    return "/".join(parts[:depth]) + "/"


def kind_of(p):
    ext = p.rsplit(".", 1)[-1].lower() if "." in p else ""
    return ext


def analyse(pk, want_deflate):
    owner = map_owners(pk)
    rows = []
    for e in pk["ents"]:
        src = source_of(e["path"], owner)
        r = {"path": e["path"], "src": src, "size": e["size"], "kind": kind_of(e["path"]), "cat": plan_cat(src)}
        if want_deflate:
            c = zlib.compressobj(6, zlib.DEFLATED, -15)
            d = data_of(pk, e)
            r["deflate"] = len(c.compress(d) + c.flush())
        rows.append(r)
    return rows


def agg(rows, keyf):
    out = defaultdict(lambda: {"n": 0, "bytes": 0, "deflate": 0})
    for r in rows:
        a = out[keyf(r)]
        a["n"] += 1
        a["bytes"] += r["size"]
        a["deflate"] += r.get("deflate", 0)
    return dict(sorted(out.items(), key=lambda kv: -kv[1]["bytes"]))


def mb(v):
    return "%.2f" % (v / 1e6)


def print_table(title, data, total, has_def):
    print("\n## " + title)
    print("| 项 | 文件数 | 字节 | MB | 占比 |" + (" deflate 后 MB | 压缩比 |" if has_def else ""))
    print("| --- | ---: | ---: | ---: | ---: |" + (" ---: | ---: |" if has_def else ""))
    for k, a in data.items():
        line = "| %s | %d | %d | %s | %.1f%% |" % (k, a["n"], a["bytes"], mb(a["bytes"]), 100.0 * a["bytes"] / max(total, 1))
        if has_def:
            line += " %s | %.2f |" % (mb(a["deflate"]), a["deflate"] / max(a["bytes"], 1))
        print(line)


def by_source(rows):
    """同一源文件的所有产物合起来（例如 png 的 .import + .ctex）。"""
    out = defaultdict(lambda: {"n": 0, "bytes": 0, "deflate": 0, "cat": ""})
    for r in rows:
        a = out[r["src"]]
        a["n"] += 1
        a["bytes"] += r["size"]
        a["deflate"] += r.get("deflate", 0)
        a["cat"] = r["cat"]
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pck")
    ap.add_argument("--json")
    ap.add_argument("--top", type=int, default=30)
    ap.add_argument("--deflate", action="store_true")
    ap.add_argument("--diff")
    a = ap.parse_args()

    pk = read_pck(a.pck)
    rows = analyse(pk, a.deflate)
    total = pk["total"]
    payload = sum(r["size"] for r in rows)
    print("# PCK 构成：%s" % a.pck)
    print("- 格式 %d，引擎 %s，flags=%d，文件 %d 字节（%s MB），目录项 %d 个，正文合计 %d 字节，目录表 %d 字节，"
          "其余为头与 32 字节对齐填充 %d 字节"
          % (pk["fmt"], pk["ver"], pk["flags"], total, mb(total), len(rows), payload, pk["dir_bytes"],
             total - payload - pk["dir_bytes"]))
    if a.deflate:
        d = sum(r["deflate"] for r in rows)
        print("- 逐项 deflate（等级 6）合计 %d 字节（%s MB，%.1f MiB），压缩比 %.3f" % (d, mb(d), d / 1048576, d / payload))

    cats = agg(rows, lambda r: r["cat"])
    print_table("按资源分包方案 1.1 节分类", cats, total, a.deflate)
    top1 = agg(rows, lambda r: dir_key(r["src"], 1))
    print_table("按源顶层目录", top1, total, a.deflate)
    top2 = agg(rows, lambda r: dir_key(r["src"], 2))
    print_table("按源两级目录（前 40）", dict(list(top2.items())[:40]), total, a.deflate)
    kinds = agg(rows, lambda r: r["kind"])
    print_table("按包内文件扩展名", kinds, total, a.deflate)

    srcs = by_source(rows)
    top = sorted(srcs.items(), key=lambda kv: -kv[1]["bytes"])[: a.top]
    print("\n## 最大的前 %d 项（按源文件合并导入产物）" % a.top)
    print("| # | 源文件 | 分类 | 字节 | MB |" + (" deflate 后 MB |" if a.deflate else ""))
    print("| ---: | --- | --- | ---: | ---: |" + (" ---: |" if a.deflate else ""))
    for i, (k, v) in enumerate(top, 1):
        line = "| %d | `%s` | %s | %d | %s |" % (i, k, v["cat"], v["bytes"], mb(v["bytes"]))
        if a.deflate:
            line += " %s |" % mb(v["deflate"])
        print(line)

    result = {"pck": a.pck, "total": total, "entries": len(rows), "payload": payload, "cats": cats,
              "top1": top1, "top2": top2, "kinds": kinds,
              "top_sources": [{"src": k, **v} for k, v in top]}

    if a.diff:
        old = read_pck(a.diff)
        orows = analyse(old, False)
        print("\n# 与旧包对比：%s（%d 字节）→ %s（%d 字节），差 %+d 字节"
              % (a.diff, old["total"], a.pck, total, total - old["total"]))
        for title, keyf in (("按方案分类", lambda r: r["cat"]), ("按源两级目录", lambda r: dir_key(r["src"], 2))):
            na, oa = agg(rows, keyf), agg(orows, keyf)
            keys = set(na) | set(oa)
            diff = sorted(((k, na.get(k, {"bytes": 0, "n": 0}), oa.get(k, {"bytes": 0, "n": 0})) for k in keys),
                          key=lambda t: -(t[1]["bytes"] - t[2]["bytes"]))
            print("\n## 增量%s（只列变化 ≥ 0.1 MB）" % title)
            print("| 项 | 旧 MB | 新 MB | 差 MB | 旧文件数 | 新文件数 |")
            print("| --- | ---: | ---: | ---: | ---: | ---: |")
            for k, n_, o_ in diff:
                dv = n_["bytes"] - o_["bytes"]
                if abs(dv) < 1e5:
                    continue
                print("| %s | %s | %s | %+.2f | %d | %d |" % (k, mb(o_["bytes"]), mb(n_["bytes"]), dv / 1e6, o_["n"], n_["n"]))
        ns, os_ = by_source(rows), by_source(orows)
        added = sorted(((k, v) for k, v in ns.items() if k not in os_), key=lambda kv: -kv[1]["bytes"])
        grown = sorted(((k, ns[k]["bytes"] - os_[k]["bytes"]) for k in ns if k in os_), key=lambda kv: -kv[1])
        print("\n## 新增的源文件（前 %d）" % a.top)
        print("| 源文件 | MB |")
        print("| --- | ---: |")
        for k, v in added[: a.top]:
            print("| `%s` | %s |" % (k, mb(v["bytes"])))
        print("\n新增源文件合计 %d 个，%s MB；同名源文件变大合计 %s MB；删除的源文件 %d 个，%s MB"
              % (len(added), mb(sum(v["bytes"] for _, v in added)), mb(sum(d for _, d in grown if d > 0)),
                 len([k for k in os_ if k not in ns]), mb(sum(v["bytes"] for k, v in os_.items() if k not in ns))))
        print("\n## 同名源文件变大最多的（前 15）")
        print("| 源文件 | 差 MB |")
        print("| --- | ---: |")
        for k, d in grown[:15]:
            if d > 0:
                print("| `%s` | %+.2f |" % (k, d / 1e6))
        result["diff_vs"] = a.diff

    if a.json:
        with open(a.json, "w", encoding="utf-8") as fp:
            json.dump(result, fp, ensure_ascii=False, indent=1)
        print("\n明细已写入 " + a.json)


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
