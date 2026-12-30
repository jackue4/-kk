"""烘涩谷联机房的现成建场结果（PF-182 进房提速）：content/map_shibuya/data/room_city.bin、room_mesh.bin。

    python -X utf8 _tasks/perf/bs4s_room_bake.py            # 重烘。改过涩谷数据或 city_baked.gd 里 *_CODE 列的脚本后要跑
    python -X utf8 _tasks/perf/bs4s_room_bake.py --check    # 出包前核对：输入和脚本与烘焙时逐字节相同（不开 Godot）
过期时运行时会退回现算，画面和碰撞不受影响，只是进房变慢。
"""
import argparse
import hashlib
import json
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

try:
    from compression import zstd      # Python 3.14 起自带，只有重烘用得着；出包核对在 3.11 上跑
except ImportError:
    zstd = None

GAME = Path(__file__).resolve().parents[2]
DATA = GAME / "content" / "map_shibuya" / "data"
STAMP = Path(__file__).with_name("bs4s_room_bake.json")
GODOT = Path("D:/ugc-ai/tools/godot/Godot_v4.7.2-stable_win64_console.exe")
INPUTS = ("bldg.bin", "grid_layers.bin", "mesh.bin.gz", "meta.json", "meta_props_compact.json", "ground_mesh.bin", "coast.bin", "machi.bin", "hero.bin", "hb_lod.bin", "hb_grade.bin")
NAMES = ("room_city", "room_mesh")


def sources() -> dict:
    """数据按原字节、脚本按 LF 计，换行差异不算改动。"""
    out = {n: hashlib.sha256((DATA / n).read_bytes()).hexdigest() for n in INPUTS}
    text = (GAME / "scripts/city/city_baked.gd").read_text(encoding="utf-8")
    for names in re.findall(r"_CODE: Array\[String\] = \[(.*?)\]", text, re.S):
        for name in re.findall(r'"([^"]+)"', names):
            # 「路径#函数」只看那一个函数的正文，和 city_baked.gd code_stamp 的切法一样
            path, _, func = name.partition("#")
            body = (GAME / "scripts" / (path + ".gd")).read_bytes().replace(b"\r\n", b"\n")
            if func:
                at = body.index(b"\nfunc " + func.encode() + b"(")
                body = body[at:body.index(b"\nfunc ", at + 1)]
            out["scripts/" + name.replace("#", ".gd#") + ("" if func else ".gd")] = hashlib.sha256(body).hexdigest()
    return out


def products() -> dict:
    return {n + ".bin": hashlib.sha256((DATA / (n + ".bin")).read_bytes()).hexdigest() for n in NAMES}


def check() -> list:
    if not STAMP.exists():
        return ["没有烘焙记录"]
    old = json.loads(STAMP.read_text(encoding="utf-8"))
    now = {"sources": sources(), "products": products() if all((DATA / (n + ".bin")).exists() for n in NAMES) else {}}
    return [k for part in now for k in sorted(old[part].keys() | now[part].keys()) if old[part].get(k) != now[part].get(k)]


def pack(folder: Path, name: str) -> bytes:
    """块压缩后偏移变了，头里的 blocks 表要跟着改。头是 var_to_bytes，只有 blocks 由这里接管，另放一段。"""
    if zstd is None:
        raise SystemExit("重烘要用 Python 3.14 以上（自带 zstd）")
    level = {zstd.CompressionParameter.compression_level: 19}
    table = json.loads((folder / (name + ".json")).read_text(encoding="utf-8"))
    body = (folder / (name + ".body")).read_bytes()
    out, spans = bytearray(), {}
    for key, (at, size) in table.items():
        packed = zstd.compress(body[at:at + size], options=level)
        spans[key] = [len(out), len(packed), size]
        out += packed
    head = (folder / (name + ".head")).read_bytes()
    index = json.dumps(spans, separators=(",", ":")).encode()
    raw = struct.pack("<I", len(index)) + index + head
    packed = zstd.compress(raw, options=level)
    return b"RBK1" + struct.pack("<II", len(raw), len(packed)) + packed + bytes(out)


def bake() -> None:
    before = sources()
    with tempfile.TemporaryDirectory() as tmp:
        run = subprocess.run([str(GODOT), "--headless", "--path", str(GAME), "-s", "res://_tasks/perf/bs4s_room_bake.gd", "--",
                              "--web-tier", "--touch", "--pf182-mid", "--bs-entry=old", "--bake=" + Path(tmp).as_posix()],
                             capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=600)
        lines = [ln for ln in (run.stdout + run.stderr).splitlines() if "BAKE" in ln or "SCRIPT ERROR" in ln]
        print("\n".join(lines))
        if run.returncode or not any("BAKE 完成" in ln for ln in lines) or any("SCRIPT ERROR" in ln for ln in lines):
            sys.exit("烘焙失败，没有写文件")
        made = {name: pack(Path(tmp), name) for name in NAMES}
    if sources() != before:
        sys.exit("烘焙期间输入变了，没有写文件，请重跑")
    for name, raw in made.items():
        (DATA / (name + ".bin")).write_bytes(raw)
        print(name + ".bin", len(raw), "字节")
    STAMP.write_bytes((json.dumps({"sources": before, "products": products()}, indent=1, ensure_ascii=False) + "\n").encode("utf-8"))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    if parser.parse_args().check:
        stale = check()
        sys.exit("涩谷进房现成结果过期，请重跑 _tasks/perf/bs4s_room_bake.py：" + ", ".join(stale) if stale else print("room bake check=OK"))
    bake()
