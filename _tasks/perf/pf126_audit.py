"""PF-126 只读复盘。可在末尾追加 pf126_route.py 的联机本机试玩服 JSON。"""

import argparse
import json
import re
import struct
import zipfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
ROLL = ROOT / "artifacts/PF-roll-1216"
MIB = 2**20


def check(valid, note):
    if not valid:
        raise ValueError(note)


# 用冻结的包体而非工作区推断实际格式，避免同名资源在后续批次中更改导入参数。
def records(data):
    pos = struct.unpack_from("<Q", data, 32)[0]
    start = struct.unpack_from("<Q", data, 24)[0]
    count = struct.unpack_from("<I", data, pos)[0]
    pos += 4
    for _ in range(count):
        n = struct.unpack_from("<I", data, pos)[0]
        pos += 4
        path = data[pos:pos+n].rstrip(b"\0").decode().removeprefix("res://")
        pos += n
        offset, size = struct.unpack_from("<QQ", data, pos)
        pos += 36
        yield path, data[start+offset:start+offset+min(size, 1024)], size


def inventory():
    sheets = {}
    counts = Counter()
    modes = Counter()
    models = set()
    with zipfile.ZipFile(ROLL / "st3-with-content.zip") as z:
        for f in z.namelist():
            if not f.endswith(".pck"):
                continue
            data = z.read(f)
            check(data[:8] == b"GDPC\x04\0\0\0", f)
            entries = {p: (h, size) for p, h, size in records(data)}
            for path, (head, _) in entries.items():
                if "/models/" in path and path.endswith(".glb.import") and path.startswith("content/mob_"):
                    models.add(path)
                if not path.endswith(".import") or b'importer="texture"' not in head:
                    continue
                # mode=2 在音效导入上含义不同，必须同时限定纹理导入器。
                imported = (ROLL / "stage3" / path).read_text("utf8")
                mode = int(re.search(r"^compress/mode=(\d+)", imported, re.M)[1])
                modes[mode] += 1
                if mode != 4:
                    continue
                ref = re.search(rb'\bpath="res://([^"]+\.ctex)"', head)[1].decode()
                blob, size = entries[ref]
                check(blob[:4] == b"GST2" and struct.unpack_from("<I", blob, 36)[0] == 3, path)
                counts["主包" if f == "index.pck" else "内容包"] += 1
                if path.startswith("fx/pixelfx/"):
                    check("mipmaps/generate=false" in imported, path)
                    w, h = struct.unpack_from("<HH", blob, 40)
                    sheets[f"{w}x{h}"] = (path.split("/")[-1], size, ((w+3)//4)*((h+3)//4)*16)
    check(len(sheets) == 7 and not modes[2], "序列帧或平台压缩配置变化")
    print("纹理导入模式及数量", dict(modes), "Basis 实包分布", dict(counts), "外置怪物", len(models))
    print("序列帧、包内及单级 16 B/4×4 块的理论上传字节", sheets)
    print("七张包内、压缩后名义显存 MiB", *(round(sum(s[i] for s in sheets.values())/MIB, 3) for i in (1, 2)))
    return sheets


def read_log(path):
    doc = json.loads(path.read_bytes())
    check(doc["status"] == "ok" and not doc.get("events"), path)
    check(all(s["page"]["lost"] == 0 and s["page"]["vis"] == "visible" for s in doc["segs"]), path)
    return doc


def formats():
    pair = [read_log(ROLL / f"format-{tag}.json") for tag in ("before", "new")]
    a, b = pair
    check((a["site"], a["pck_bytes"], a["phone"]["model"]) == (b["site"], b["pck_bytes"], b["phone"]["model"]),
          "对照来源不一")
    check(set(a["args"][0]) ^ set(b["args"][0]) == {"--pf109a-baseline", "--pf109b-baseline"}, "对照参数变化")
    for doc in pair:
        boot, hub = doc["segs"]
        check(hub["seg"] == "hub" and boot["seg"] == "boot", "格式样本范围变化")
        print(doc["site"], doc["phone"]["model"], hub["tex_mb"], hub["video_mb"], hub["page"]["formats"])


def returns(path, sheets, extra=False):
    doc = read_log(path)
    print(path.name, doc["site"], "显存/纹理/缓冲/堆/活程序/节点/对象/进程PSS")
    if extra:
        check(len(doc["args"]) == 1, "补测仅允许单页，避免分组串数")
    # 只按同页归组。东京和旧金山结束后重开的页面不当作返厅。
    for group in range(len(doc["args"])):
        rows = [s for s in doc["segs"] if s["group"] == group]
        check(rows[-1]["seg"] == "done" and rows[-1]["ok"], (path, group))
        backs = [s for s in rows if ".back" in s["seg"]]
        if not backs:
            print("无回程", group)
            continue
        for s in rows:
            tag = s["seg"]
            if tag == "hub" or ".back" in tag:
                pss = doc.get("pss", {}).get(tag, {}).get("total_mb") if tag != "hub" or len(doc["args"]) == 1 else None
                print(group, tag, s["video_mb"], s["tex_mb"], s["buf_mb"], s["page"]["wasm_mb"], s["page"]["prog"],
                      s["nodes"], s["objects"], pss)
            if extra and (tag == "hub" or ".back" in tag or ".enter" in tag):
                record = s["page"]["pf126"]
                check(record["miss"] == 0, "无绑定上传，需复核")
                pairs = {k: [v, record["live"][k]] for k, v in record["made"].items() if k.split("/")[1] in sheets}
                print("七图尺寸命中 [累计上传, 未显式删除]", tag, pairs)
    for _, msg in doc["logs"]:
        if msg.startswith(("[pf10e]", "[pf83]")):
            print(msg)


def shutdown(sheets):
    # 退出资源汇总没有路径。这里只比对字节规格，不将尺寸相同或不同当作引用归属证明。
    text = (ROLL / "entry62-exit.log").read_text("utf8")
    lines = [line for line in text.splitlines() if line.startswith(("[pf83]", "[pf10e]", "PF62B PASS map_shibuya 离场",
             "PF62B RESULT")) or "resources still in use at exit" in line or "RID allocations" in line]
    print(*lines, sep="\n")
    sizes = [int(v) for v in re.findall(r"Texture with GL ID of \d+: leaked (\d+) bytes", text)]
    print("退出纹理条数、字节、与序列帧规格相同的尺寸", len(sizes), sum(sizes),
          [key for key, (_, _, n) in sheets.items() if n in sizes])


if __name__ == "__main__":
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("extra", nargs="*", type=Path)
    sheets = inventory()
    formats()
    for name in ("shark-new4", "shark-tour2", "pc-new4", "st3-edge"):
        returns(ROLL / f"{name}.json", sheets)
    shutdown(sheets)
    for path in ap.parse_args().extra:
        returns(path, sheets, True)
