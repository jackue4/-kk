"""PF-128 只读复核。需要本轮本地构建与日志，避免跨版本混算或把估算当作真机收益。"""

import gzip
import hashlib
import json
import re
import struct
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
ART = ROOT / "artifacts"
ROLL = ART / "PF-roll-1216"
WEB = ROOT / "网页出包"


def check(ok, label):
    if not ok:
        raise ValueError(label)


def digest(data):
    return hashlib.sha256(data).hexdigest()


def script_sizes(data):
    # 只读当前格式的明文目录。按导出后的字节码计重，避免把编辑器脚本文本当成网页传输量。
    check(data[:4] == b"GDPC" and struct.unpack_from("<I", data, 4)[0] in (3, 4), "主包格式变化")
    pos = struct.unpack_from("<Q", data, 32)[0]
    count = struct.unpack_from("<I", data, pos)[0]
    pos += 4
    sizes = {}
    for _ in range(count):
        length = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        key = data[pos:pos + length].rstrip(b"\0").decode()
        pos += length
        size = struct.unpack_from("<Q", data, pos + 8)[0]
        pos += 36
        if key.endswith(".gdc"):
            sizes[key.removeprefix("res://")[:-1]] = size
    src = ROLL / "stage3"
    project = (src / "project.godot").read_text("utf8")
    todo = ["scripts/main.gd"] + re.findall(r'^\w+="\*res://([^"]+\.gd)"', project, re.M)
    # 只追字面路径，动态装载、类名和非脚本资源均不外推成必读，静态边也不等于解析耗时。
    seen = set()
    while todo:
        key = todo.pop()
        if key in seen:
            continue
        seen.add(key)
        for line in (src / key).read_text("utf8").splitlines():
            todo.extend(re.findall(r'(?:\bpreload\s*\(\s*|^\s*extends\s+)"res://([^"]+\.gd)"',
                                   line.split("#", 1)[0]))
    check(seen <= sizes.keys(), sorted(seen - sizes.keys()))
    print("主包脚本数/字节、入口静态可达数/字节", len(sizes), sum(sizes.values()),
          len(seen), sum(sizes[k] for k in seen))


def packages(matrix):
    ver = (WEB / "ENGINE_VERSION").read_text("utf8").strip()
    path = WEB / "模板" / f"godot-{ver}_web_nothreads_release.zip"
    check(digest(path.read_bytes()) == "c14e984d63c1c646af33c7b6a7228522226ef971a3dfe217e0fa9b415dcdd8fa", "模板变化")
    with zipfile.ZipFile(path) as z:
        wasm = z.read("godot.wasm")
    hashes = matrix["meta"]["hashes"]
    check(b"--e01-on" in wasm and b"--e05-on" not in wasm, "开关变化")
    print("锁定模板、引擎散列", ver, digest(wasm))
    for name in ("build-1216-st1.log", "build-1217-st3.log"):
        log = (ROLL / name).read_text("utf8")
        check(digest(wasm)[:12] in log and log.count("[E-06] 已打补丁") >= 2, name)
    path = ROLL / "st3-with-content.zip"
    with zipfile.ZipFile(path) as z:
        js = z.read("index.js")
        check(z.read("index.wasm") == wasm and digest(wasm) == hashes["index.wasm"]
              and digest(js) == hashes["index.js"], "跨包引擎不同")
        check(js.count(b"var prevScissorTest=gl.isEnabled(3089);") == 1
              and b"var prevScissorTest=gl.getParameter(3089);" not in js
              and b"gl.renderbufferStorage(36161,33189,gl.canvas.width,gl.canvas.height)" in js
              and b"gl.texImage2D(3553,0,6408,gl.canvas.width,gl.canvas.height,0,6408,5121,null)" in js
              and b"gl.blitFramebuffer" in js, "离屏路径变化")
        # 模板支持开关不代表落地页已打开。探针另行注入参数，不能据此推断发布入口。
        for filename in ("index.html", "hub_e01on.html", "play_e01on.html"):
            args = re.search(r'const GODOT_CONFIG = \{"args":(\[[^]]*\])', z.read(filename).decode())
            print(filename, json.loads(args[1]))
        pck = z.read("index.pck")
        print("分发包、剩余、主包、主包压缩、引擎压缩 B", path.stat().st_size,
              200_000_000 - path.stat().st_size, len(pck), z.getinfo("index.pck").compress_size,
              z.getinfo("index.wasm").compress_size)
        script_sizes(pck)
    # 老裁剪版只有历史可行性意义。相同压缩参数用于比较体积，不外推当前网络耗时。
    with zipfile.ZipFile(ART / "engine-proto/templates/e01_slim_web_nothreads_release.zip") as z:
        old = z.read("godot.wasm")
    print("现版与历史裁剪版原始、同参压缩 B", *(len(b) for b in (wasm, old)),
          *(len(gzip.compress(b, compresslevel=9, mtime=0)) for b in (wasm, old)))
    return len(wasm), len(pck)


def targets(w, h):
    # 只按窗口像素给名义容量，不把逻辑视口、条件分配、互斥路径或引擎外内存相加。
    unit = w * h / 2**20
    levels = max(1, max(w, h).bit_length() - 5)
    canvas = sum(max(1, w >> i) * max(1, h >> i) for i in range(levels))
    values = [4 * unit, 6 * unit, 8 * unit, canvas * 4 / 2**20]
    values += [int(w * s) * int(h * s) * 8 / 2**20 for s in (1, .6)]
    print(w, h, "单深度/离屏/单帧拷贝/画布读屏/两张三维读屏原档及六成档 MiB",
          *(round(v, 2) for v in values))


def run():
    matrix = json.loads((ART / "PF-116/shark1/summary.json").read_bytes())
    wasm, pck = packages(matrix)
    check(matrix["matrix_complete"], "矩阵缺样本")
    for key in ("11", "10", "00", "01"):
        cell = matrix["cells"][key]
        print(key, {k: cell[k] for k in ("boot_ms", "links", "black_ms", "mode", "hid")})
    sizes = set()
    print("组、引擎响应末、主包响应末、到大厅、预热、着色器段、环视、链接次数/累计毫秒、大厅显存/纹理/堆、帧时九五分位")
    for name in ("shark-new4", "shark-tour2", "pc-new4", "st3-edge", "format-before", "format-new"):
        d = json.loads((ROLL / (name + ".json")).read_bytes())
        print(name, d["site"], d["pck_bytes"], d["args"][0])
        check(d["status"] == "ok" and (name != "st3-edge" or pck == d["pck_bytes"]), name)
        # 预热日志本身没有组号，仅在串行捕获且每页恰有一次时按先后配对。
        warm = [m.groups() for _, line in d["logs"]
                if (m := re.search(r"^\[warm\] hall：预热 (\d+) ms.*?着色器 (\d+).*?环视 (\d+)", line))]
        check(len(warm) == len(d["args"]) == (1 if name.startswith("format") else 2), name)
        for i, args in enumerate(d["args"]):
            rows = [s for s in d["segs"] if s["group"] == i]
            boot, = [s for s in rows if s["seg"] == "boot"]
            hub, = [s for s in rows if s["seg"] == "hub"]
            if not name.startswith("format"):
                done, = [s for s in rows if s["seg"] == "done"]
                check(done["ok"], name)
            check("--e01-on" in args[:args.index("--")] and not any(s["page"]["lost"] for s in rows), name)
            sizes.add(tuple(boot["win"]))
            resources = {e["n"]: e for e in boot["device"]["res"]}
            a, b = resources["index.wasm"], resources["index.pck"]
            check(a["bytes"] == wasm and b["bytes"] == d["pck_bytes"], name)
            print(i, a["end_ms"], b["end_ms"], boot["page_ms"], *warm[i],
                  boot["page"]["links"], boot["page"]["link_ms"], hub["video_mb"],
                  hub["tex_mb"], hub["page"]["wasm_mb"], hub["frames"]["p95"])
    for size in sorted(sizes):
        targets(*size)


if __name__ == "__main__":
    run()
