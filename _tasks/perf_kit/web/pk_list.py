"""PF-182 着色器预编清单：把实跑抓到的着色器源码压成 assets/pk/shaders.bin，pk_gl.js 在读脚本和建场时照它先编。

用法（在 游戏源码/ 下）：
  1. 抓源码：弱显卡档在 K20 上跑 k20_route.py --dumpsrc，平台默认档在电脑 Edge 跑 route_probe.py --target edge --dumpsrc，
     路线都带 --mr-pf182=ui,cast,blast，得到 <结果>.json 和 <结果>.src.jsonl。
  2. python -I -X utf8 _tasks/perf_kit/web/pk_list.py --lite <K20 结果.json> --web <Edge 结果.json>
  3. 重新出包。包里 window.__pkGL.s() 的 pre / hit 是预编了几个、接上了几个；hit 明显少于 pre 就该重新抓一遍。
可以重复给同一档多份结果，取并集。清单过期不影响画面，只是白编。
  4. 着色器改过以后 `python -I -X utf8 _tasks/perf_kit/web/pk_list.py --check` 会列出清单做好之后又改了哪些，build_sim.py 出包时也会提醒。
     黑鲨 4S 上清单过期一次，进涩谷就从 23 秒变成 32 秒（2026-12-28）。

清单里存的是裁过的源码：去掉注释，把 #if 分支按 #define 算好只留用得到的（每份 130 KB → 约 30 KB）。传得快、编得快，
K20 上交给显卡线程时也不会把主线程堵住。记号仍按引擎的原文算。裁剪是否等价由 pk_slim_check.py 在浏览器里逐个比对翻译结果。
"""
import argparse
import gzip
import hashlib
import json
from pathlib import Path
import re
import zlib

GAME = Path(__file__).resolve().parents[3]
OUT = GAME / "assets/pk/shaders.bin"
STAMP = Path(__file__).with_name("pk_list_shaders.json")      # 做清单时每个着色器的指纹，只留在 _tasks，不进包
DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"


def mark(s):
    """和 pk_gl.js 的 mark() 一致：长度 + 32 位 FNV-1a，36 进制。"""
    h = 2166136261
    raw = s.encode("utf-16-le")
    for i in range(0, len(raw), 2):
        h = ((h ^ (raw[i] | raw[i + 1] << 8)) * 16777619) & 0xFFFFFFFF
    out = ""
    while True:
        h, d = divmod(h, 36)
        out = DIGITS[d] + out
        if not h:
            return f"{len(raw) // 2}.{out}"


def slim(s):
    """去注释、算掉条件编译。Godot 的着色器里条件只有 defined() 的与或非；多视图扩展用不到，一律当没有。"""
    s = re.sub(r"/\*.*?\*/", lambda m: "\n" * m[0].count("\n") or " ", s, flags=re.S)
    s = re.sub(r"//[^\n]*", "", s).replace("\\\n", " ")
    macros, out, stack = set(), [], []          # stack：[这一支留不留, 有没有哪支命中过, 外层留不留]

    def true(expr):
        e = re.sub(r"defined\s*\(?\s*(\w+)\s*\)?", lambda m: " True " if m[1] in macros else " False ", expr)
        e = e.replace("&&", " and ").replace("||", " or ").replace("!", " not ")
        assert re.fullmatch(r"(True|False|and|or|not|[\s()])+", e), expr
        return eval(e)

    for ln in s.split("\n"):
        ln = ln.strip()
        if not ln:
            continue
        m = re.match(r"#\s*(\w+)\s*(.*)", ln)
        on = not stack or stack[-1][0]
        if m and m[1] in ("if", "ifdef", "ifndef"):
            hit = on and (true(m[2]) if m[1] == "if" else (m[2].split()[0] in macros) == (m[1] == "ifdef"))
            stack.append([hit, hit, on])
        elif m and m[1] in ("elif", "else"):
            t = stack[-1]
            t[0] = t[2] and not t[1] and (m[1] == "else" or true(m[2]))
            t[1] = t[1] or t[0]
        elif m and m[1] == "endif":
            stack.pop()
        elif on:
            if m and m[1] == "define":
                macros.add(re.match(r"\w+", m[2])[0])
            elif m and m[1] == "undef":
                macros.discard(m[2].split()[0])
            out.append(re.sub(r"[ \t]+", " ", ln))
    assert not stack
    # 只当开关用、正文里没再出现的宏，定义也不要
    words = {}
    for ln in out:
        for w in set(re.findall(r"\w+", ln)):
            words[w] = words.get(w, 0) + 1
    keep = [ln for ln in out if not ((m := re.match(r"#\s*define\s+(\w+)", ln)) and words[m[1]] == 1)]
    return "\n".join(keep) + "\n"


def places(result):
    """每一段地点的结束时刻。大厅就绪前的都算大厅，之后到返回大厅前算地图。"""
    segs = json.loads(result.read_text(encoding="utf-8"))["segs"]
    hub = next(s["page_ms"] for s in segs if s.get("seg") == "hub")
    back = next((s["page_ms"] for s in segs if re.fullmatch(r"\w+\.back1", s.get("seg", ""))), float("inf"))
    name = next(s["seg"].split(".")[0] for s in segs if s.get("seg", "").endswith(".enter1"))
    return hub, back, name


def prints(game=GAME):
    """每个着色器文件的指纹。换行不算，免得签出方式不同就当成改过。"""
    out = {}
    for top in ("shaders", "content", "scripts", "fx"):
        for f in sorted((game / top).rglob("*.gdshader*")) if (game / top).is_dir() else []:
            if f.suffix in (".gdshader", ".gdshaderinc"):
                out[f.relative_to(game).as_posix()] = hashlib.sha1(f.read_bytes().replace(b"\r\n", b"\n")).hexdigest()[:12]
    return out


def stale(game=GAME):
    """清单做好之后改过、加过、删过的着色器。没有记录 = None。"""
    if not STAMP.is_file():
        return None
    old, new = json.loads(STAMP.read_text(encoding="utf-8")), prints(game)
    return sorted(k for k in old.keys() | new.keys() if old.get(k) != new.get(k))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="只看清单是不是过期，不重做")
    ap.add_argument("--lite", type=Path, action="append", default=[])
    ap.add_argument("--web", type=Path, action="append", default=[])
    ap.add_argument("--phone", type=Path, action="append", default=[])      # 不算弱的手机（黑鲨 4S），特效走合批
    ap.add_argument("--out", type=Path, default=OUT)
    a = ap.parse_args()
    if a.check:
        rows = stale()
        if rows is None:
            raise SystemExit("还没有做清单时的指纹，重做一次清单就有了")
        print(f"清单做好之后着色器变了 {len(rows)} 个" + ("：" + "、".join(rows[:20]) if rows else "，不用重抓"))
        raise SystemExit(1 if rows else 0)
    for f in a.lite + a.web + a.phone:
        pk = next((s["page"].get("pk") for s in reversed(json.loads(f.read_text(encoding="utf-8"))["segs"]) if isinstance(s.get("page"), dict)), None)
        if pk and re.search(r'"pre":[1-9]', pk):
            raise SystemExit(f"{f.name} 是开着预编抓的，录到的是裁剪过的源码，做出来的清单接不上。用 --dumpsrc 重抓")
    progs, chunks, seen, text, small = {}, {}, {}, 0, 0
    for tier, files in (("lite", a.lite), ("web", a.web), ("phone", a.phone)):
        for f in files:
            hub, back, place = places(f)
            n = 0
            for line in f.with_suffix(".src.jsonl").read_text(encoding="utf-8").splitlines():
                r = json.loads(line)
                sh = {k: s for k, s in r["s"]}
                # 引擎启动时就编掉的几个、返回大厅后才编的不收
                if not r["fed"] or len(sh) != 2 or r["ms"] > back:
                    continue
                tag = ("hub" if r["ms"] <= hub else place) + ":" + tier
                for s in sh.values():
                    if s not in seen:
                        seen[s] = mark(s)
                vs, fs = sh[0x8B31], sh[0x8B30]
                key = (seen[vs], seen[fs], r["tf"])
                p = progs.setdefault(key, {"tags": [], "vs": vs, "fs": fs})
                if tag not in p["tags"]:
                    p["tags"].append(tag)
                n += 1
            print(f"{f.name}（{tier}）：{n} 个程序，地图 {place}")

    def cut(s):
        """按行的内容切块，同样的段落在不同程序里切出来一样，只存一份。"""
        ids, buf = [], []
        def put():
            if buf:
                ids.append(chunks.setdefault("".join(buf), len(chunks)))
                buf.clear()
        for ln in s.splitlines(keepends=True):
            buf.append(ln)
            if zlib.crc32(ln.encode()) % 12 == 0:
                put()
        put()
        return ids

    rows = []
    for (vm, fm, tf), p in progs.items():
        text += len(p["vs"]) + len(p["fs"])
        p["vs"], p["fs"], scene = slim(p["vs"]), slim(p["fs"]), "uniform SceneDataBlock" in p["fs"]
        small += len(p["vs"]) + len(p["fs"])
        vi, fi = cut(p["vs"]), cut(p["fs"])
        rows.append([" ".join(p["tags"]), tf, vm, fm, vi, fi, int(scene)])
    c = list(chunks)
    for r, p in zip(rows, progs.values()):
        assert "".join(c[i] for i in r[4]) == p["vs"] and "".join(c[i] for i in r[5]) == p["fs"]
    raw = json.dumps({"c": c, "p": rows}, ensure_ascii=False, separators=(",", ":")).encode()
    a.out.parent.mkdir(parents=True, exist_ok=True)
    a.out.write_bytes(gzip.compress(raw, 9, mtime=0))
    if a.out.resolve() == OUT:
        STAMP.write_text(json.dumps(prints(), indent=0, sort_keys=True) + "\n", encoding="utf-8", newline="\n")
    print(f"{len(rows)} 个程序，源码 {text / 1e6:.1f} MB → 裁剪后 {small / 1e6:.1f} MB → 清单 {len(raw) / 1e3:.0f} KB → {a.out.stat().st_size / 1e3:.0f} KB  {a.out}")


if __name__ == "__main__":
    main()
