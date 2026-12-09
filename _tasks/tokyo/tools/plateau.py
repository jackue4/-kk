"""PLATEAU 实测楼高：从各区的 CityGML 大压缩包里，只按范围取出建筑 .gml（HTTP Range）。
用法: python -I -X utf8 plateau.py list      只读压缩包目录，列出要下的文件和大小
      python -I -X utf8 plateau.py fetch     下载到 ../raw/plateau/
"""
import gzip
import io
import json
import os
import re
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # -I 模式下不带脚本目录
from fetch import RAW, UA, bbox, _A

API = "https://api.plateauview.mlit.go.jp/datacatalog/graphql"
# 台东 墨田 荒川 中央 千代田 江东
WARDS = _A["wards"]
OUT = os.path.join(RAW, "plateau")


def curl(*args, data=None):
    r = subprocess.run(["curl", "-sS", "--fail", "--retry", "8", "--retry-all-errors", "--retry-delay", "5", "-m", "900", "-A", UA["User-Agent"], *args],
                       input=data, capture_output=True)
    if r.returncode:
        raise SystemExit("curl 失败: " + r.stderr.decode(errors="replace"))
    return r.stdout


def datasets():
    q = ("{ citygmlDatasets(input:{cityCodes:%s}) { cityCode year url fileSize } }" % json.dumps(WARDS))
    body = curl("-H", "Content-Type: application/json", "--data-binary", "@-", API,
                data=json.dumps({"query": q}).encode())
    latest = {}
    for d in json.loads(body)["data"]["citygmlDatasets"]:
        if d["cityCode"] not in latest or d["year"] > latest[d["cityCode"]]["year"]:
            latest[d["cityCode"]] = d
    return latest


def meshes():
    """覆盖范围的三次メッシュ编号（约 1 公里一格）。"""
    s, w, n, e = bbox()
    codes = set()
    for i in range(int(s * 120), int(n * 120) + 1):
        for j in range(int((w - 100) * 80), int((e - 100) * 80) + 1):
            codes.add(f"{i // 80:02d}{j // 80:02d}{i // 10 % 8}{j // 10 % 8}{i % 10}{j % 10}")
    return codes


class Remote:
    """给 zipfile 用的只读远程文件：只缓存读到的尾部（中央目录在那里）。"""

    def __init__(self, url, size):
        self.url, self.size, self.pos = url, size, 0
        self.start, self.buf = size, b""

    def seek(self, off, whence=0):
        self.pos = off + (0 if whence == 0 else self.pos if whence == 1 else self.size)
        return self.pos

    def tell(self):
        return self.pos

    def seekable(self):
        return True

    def read(self, n=-1):
        n = self.size - self.pos if n < 0 else min(n, self.size - self.pos)
        if self.pos < self.start:
            lo = max(0, min(self.pos, self.start - 262144))
            self.buf = curl("-r", f"{lo}-{self.start - 1}", self.url) + self.buf
            self.start = lo
        out = self.buf[self.pos - self.start:self.pos - self.start + n]
        self.pos += n
        return out


def plan():
    want = meshes()
    picked = []
    for code, d in sorted(datasets().items()):
        # 目录接口里的大小不一定准，以服务器回的为准
        head = curl("-I", "-L", d["url"]).decode(errors="replace")
        size = int(re.findall(r"(?im)^content-length:\s*(\d+)", head)[-1])
        if size != int(d["fileSize"]):
            print(f"{code}: 目录写 {d['fileSize']} 字节, 实际 {size}")
        remote = Remote(d["url"], size)
        files = []
        for info in zipfile.ZipFile(remote).infolist():
            m = re.search(r"udx/bldg/(\d{8})_bldg_[^/]*\.gml$", info.filename)
            if m and m.group(1) in want:
                files.append(info)
        comp = sum(i.compress_size for i in files)
        raw = sum(i.file_size for i in files)
        print(f"{code} ({d['year']}): 整包 {int(d['fileSize']) / 1e6:.0f} MB, 要取 {len(files)} 个文件, "
              f"下载 {comp / 1e6:.1f} MB, 解开 {raw / 1e6:.0f} MB", flush=True)
        picked += [(code, d["url"], i) for i in files]
    total = sum(i.compress_size for _, _, i in picked)
    print(f"合计: {len(picked)} 个文件, 下载 {total / 1e6:.1f} MB, "
          f"解开 {sum(i.file_size for _, _, i in picked) / 1e6:.0f} MB")
    return picked


def local(tag):
    return tag.rsplit("}", 1)[-1]


def rings_of(node, kind):
    out = []
    for part in node.iter():
        if local(part.tag) == kind:
            for pos in part.iter():
                if local(pos.tag) == "posList" and pos.text:
                    v = [float(x) for x in pos.text.split()]
                    out.append([[v[i], v[i + 1]] for i in range(0, len(v) - 2, 3)])
    return out


def parse(data):
    """CityGML → [{id, h: 实测高, lod1: 方块模型高, outer, inner}]，只留和范围相交的。"""
    south, west, north, east = bbox()
    found = []
    for _, el in ET.iterparse(io.BytesIO(data), events=("end",)):
        if local(el.tag) != "Building":
            if local(el.tag) == "cityObjectMember":
                el.clear()
            continue
        measured, foot, solid = None, None, None
        for child in el:
            name = local(child.tag)
            if name == "measuredHeight":
                measured = float(child.text)
            elif name in ("lod0FootPrint", "lod0RoofEdge"):
                foot = child
            elif name == "lod1Solid":
                solid = child
        lod1 = None
        outer, inner = [], []
        if solid is not None:
            zs, faces = [], []
            for pos in solid.iter():
                if local(pos.tag) == "posList" and pos.text:
                    v = [float(x) for x in pos.text.split()]
                    zs += v[2::3]
                    faces.append(v)
            if zs:
                lod1 = round(max(zs) - min(zs), 2)
                if foot is None:  # 没有 lod0 就拿方块的底面当轮廓
                    low = min(zs)
                    outer = [[[f[i], f[i + 1]] for i in range(0, len(f) - 2, 3)]
                             for f in faces if max(f[2::3]) - low < 0.01]
        if foot is not None:
            outer, inner = rings_of(foot, "exterior"), rings_of(foot, "interior")
        pts = [p for r in outer for p in r]
        if pts and not (max(p[0] for p in pts) < south or min(p[0] for p in pts) > north
                        or max(p[1] for p in pts) < west or min(p[1] for p in pts) > east):
            gid = next((v for k, v in el.attrib.items() if local(k) == "id"), None)
            h = measured if measured and measured > 0 else None
            found.append({"id": gid, "h": h, "lod1": lod1 if lod1 and lod1 > 0 else None,
                          "outer": outer, "inner": inner})
        el.clear()
    return found


def fetch():
    os.makedirs(OUT, exist_ok=True)
    for code, url, info in plan():
        mesh = os.path.basename(info.filename)[:8]
        path = os.path.join(OUT, f"{code}_{mesh}.json.gz")
        if os.path.exists(path):
            continue
        # 本地头长度不定，多取 1 KB 余量
        end = info.header_offset + 30 + len(info.filename.encode()) + 1024 + info.compress_size
        part = os.path.join(OUT, "download.part")
        curl("-r", f"{info.header_offset}-{end}", "-o", part, url)
        with open(part, "rb") as f:
            blob = f.read()
        os.remove(part)
        name_len, extra_len = struct.unpack("<HH", blob[26:30])
        data = blob[30 + name_len + extra_len:][:info.compress_size]
        if info.compress_type == zipfile.ZIP_DEFLATED:
            data = zlib.decompress(data, -15)
        if len(data) != info.file_size or zlib.crc32(data) != info.CRC:
            raise SystemExit("校验失败: " + info.filename)
        found = parse(data)
        with gzip.open(path + ".tmp", "wt", encoding="utf-8") as f:
            json.dump(found, f, separators=(",", ":"))
        os.replace(path + ".tmp", path)
        print(f"  ok {code} {mesh}: 范围内 {len(found)} 栋, "
              f"有实测高 {sum(1 for b in found if b['h'])}", flush=True)


if __name__ == "__main__":
    (fetch if sys.argv[1:] == ["fetch"] else plan)()
