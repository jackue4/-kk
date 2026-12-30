"""PF-60：给 CV-02 探针生成测试用的内容 pck，并把纯 JS 探针页复制到同一个站点目录。

用法（在 xiuxian-RPG 目录下）：
  python -I 游戏源码/_tasks/content_pack/make_test_pck.py --out artifacts/pf60/godot_probe_site [--mb 16] [--count 3]

生成 pf60_test_<mb>_<k>.pck（k = 0..count-1）：
  res://pf60_test_<k>/hello.txt          一行文字，探针挂载后读它确认挂载成功
  res://pf60_test_<k>/blob_NNN.bin       每个 4 MiB 伪随机字节（不可压缩），合计 <mb> MiB
布局与 Godot 4.7.2 导出的 pck 相同（格式 4、flags=2 偏移相对 file_base、头 112 字节、正文 32 字节对齐、
路径不带 res://、补齐到 4 字节，每项 md5），和 _tasks/web_mem/pck_patch.py 写包的方式一致。
写完会用 pck_stats.py 的读法回读一遍核对。
另把 web_probe/storage_probe.html、sha256.js 复制到 --out，这样一个服务同时提供两种探针。
"""
import argparse
import hashlib
import random
import shutil
import struct
import sys
from pathlib import Path

MiB = 1048576
ALIGN = 32
HEADER = 112


def write_pck(path, files):
    """files: [(包内路径, 字节)]。"""
    body = bytearray()
    offs = []
    for _, data in files:
        while (HEADER + len(body)) % ALIGN:
            body.append(0)
        offs.append(len(body))  # flags=2：偏移相对 file_base
        body += data
    while (HEADER + len(body)) % ALIGN:
        body.append(0)
    diroff = HEADER + len(body)
    d = bytearray(struct.pack("<I", len(files)))
    for (p, data), o in zip(files, offs):
        pb = p.encode("utf-8")
        pb += b"\0" * ((4 - len(pb) % 4) % 4)
        d += struct.pack("<I", len(pb)) + pb + struct.pack("<QQ", o, len(data)) + hashlib.md5(data).digest() + struct.pack("<I", 0)
    head = bytearray(HEADER)
    head[0:4] = b"GDPC"
    struct.pack_into("<IIIII", head, 4, 4, 4, 7, 2, 2)  # 格式 4，引擎 4.7.2，flags=2
    struct.pack_into("<QQ", head, 24, HEADER, diroff)
    with open(path, "wb") as f:
        f.write(head)
        f.write(body)
        f.write(d)


def write_pck_paths(path, files):
    """备用导出逐文件读写，沿用探针包布局，避免同时保留资源和整份正文。"""
    import tempfile

    # 旧写法在所有源文件可读后才打开目标。先写同盘临时文件，避免中途读错留下半包或覆盖原包。
    with tempfile.TemporaryDirectory(dir=Path(path).parent) as tmp:
        staged = Path(tmp) / "pack.pck"
        directory = bytearray(struct.pack("<I", len(files)))
        buf = memoryview(bytearray(256 * 1024))
        with staged.open("wb") as out:
            out.write(bytes(HEADER))
            for name, source in files:
                out.write(bytes(-out.tell() % ALIGN))
                start = out.tell()
                digest = hashlib.md5()
                with open(source, "rb") as src:
                    while n := src.readinto(buf):
                        block = buf[:n]
                        out.write(block)
                        digest.update(block)
                pb = name.encode("utf-8")
                pb += bytes(-len(pb) % 4)
                directory += struct.pack("<I", len(pb)) + pb
                directory += struct.pack("<QQ16sI", start - HEADER, out.tell() - start, digest.digest(), 0)
            # 空包、零字节项和末尾也沿用正文绝对位置对齐，目录偏移确定后再回填头。
            out.write(bytes(-out.tell() % ALIGN))
            diroff = out.tell()
            out.write(directory)
            out.seek(0)
            out.write(struct.pack("<4sIIIIIQQ", b"GDPC", 4, 4, 7, 2, 2, HEADER, diroff))
        staged.replace(path)


def verify(path, files):
    import importlib.util
    sys.dont_write_bytecode = True
    spec = importlib.util.spec_from_file_location("pck_stats", str(Path(__file__).with_name("pck_stats.py")))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    pk = m.read_pck(str(path))
    got = {e["path"]: m.data_of(pk, e) for e in pk["ents"]}
    want = dict(files)
    assert set(got) == set(want), "回读路径不一致"
    for k in want:
        assert got[k] == want[k], "回读内容不一致：" + k


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--mb", type=int, default=16)
    ap.add_argument("--count", type=int, default=3)
    a = ap.parse_args()
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    rnd = random.Random(60)
    for k in range(a.count):
        files = [("pf60_test_%d/hello.txt" % k, ("pf60 test pack %d, %d MiB\n" % (k, a.mb)).encode("utf-8"))]
        left = a.mb * MiB
        i = 0
        while left > 0:
            n = min(4 * MiB, left)
            files.append(("pf60_test_%d/blob_%03d.bin" % (k, i), rnd.randbytes(n)))
            left -= n
            i += 1
        p = out / ("pf60_test_%d_%d.pck" % (a.mb, k))
        write_pck(p, files)
        verify(p, files)
        print("写好 %s：%d 项，%d 字节（回读核对通过）" % (p, len(files), p.stat().st_size))
    web = Path(__file__).with_name("web_probe")
    for fn in ("storage_probe.html", "sha256.js"):
        shutil.copy2(web / fn, out / fn)
        print("复制 %s → %s" % (fn, out / fn))


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    main()
