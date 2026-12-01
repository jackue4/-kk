"""strip_glb.py 精简完的 GLB 再压一道：每个表面只留索引真正用到的顶点（源文件各件网格的表面共用整份顶点数组，
--merge 并完以后每个表面都背着整份顶点：红火金刚 8 万顶点只画了 5 千多个三角形）。
同时丢掉没人引用的 bufferView，重排二进制块。别的（动画 / 贴图 / 蒙皮）原样不动。
用法：python -I -X utf8 _tasks/inherit/fozhang/compact_glb.py <输入 GLB> <输出 GLB>
"""
import json
import struct
import sys

import numpy as np

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load(path):
    data = open(path, "rb").read()
    off = 12
    js, blob = None, b""
    while off < len(data):
        clen, ctype = struct.unpack_from("<II", data, off)
        off += 8
        if ctype == 0x4E4F534A:
            js = json.loads(data[off:off + clen].decode("utf-8"))
        else:
            blob = data[off:off + clen]
        off += clen
    return js, blob


def read_acc(js, blob, i):
    a = js["accessors"][i]
    bv = js["bufferViews"][a["bufferView"]]
    dt = np.dtype(CT[a["componentType"]])
    n = NC[a["type"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride", 0)
    if stride and stride != dt.itemsize * n:
        raise SystemExit("不支持交错的顶点数据")
    return np.frombuffer(blob, dtype=dt, count=a["count"] * n, offset=start).reshape(a["count"], n).copy()


def main():
    src, dst = sys.argv[1], sys.argv[2]
    js, blob = load(src)
    acc = js["accessors"]
    out = bytearray()
    new_bvs = []

    def put(raw, target=None):
        while len(out) % 4:
            out.append(0)
        bv = {"buffer": 0, "byteOffset": len(out), "byteLength": len(raw)}
        if target:
            bv["target"] = target
        out.extend(raw)
        new_bvs.append(bv)
        return len(new_bvs) - 1

    new_acc = []

    def add_acc(arr, tmpl, target=None, minmax=False):
        a = {k: v for k, v in tmpl.items() if k not in ("bufferView", "byteOffset", "min", "max", "count")}
        a["bufferView"] = put(np.ascontiguousarray(arr).tobytes(), target)
        a["count"] = int(arr.shape[0])
        if minmax:
            a["min"] = [float(x) for x in arr.min(0)]
            a["max"] = [float(x) for x in arr.max(0)]
        new_acc.append(a)
        return len(new_acc) - 1

    def copy_acc(i, target=None):
        a = acc[i]
        bv = js["bufferViews"][a["bufferView"]]
        dt = np.dtype(CT[a["componentType"]])
        n = NC[a["type"]]
        start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        raw = blob[start:start + a["count"] * n * dt.itemsize]
        b = dict(a)
        b["bufferView"] = put(raw, target)
        b.pop("byteOffset", None)
        new_acc.append(b)
        return len(new_acc) - 1

    v0 = v1 = 0
    for m in js["meshes"]:
        for p in m["primitives"]:
            idx = read_acc(js, blob, p["indices"]).reshape(-1).astype(np.int64)
            used, inv = np.unique(idx, return_inverse=True)
            v0 += acc[p["attributes"]["POSITION"]]["count"]
            v1 += len(used)
            attrs = {}
            for k, ai in p["attributes"].items():
                arr = read_acc(js, blob, ai)[used]
                attrs[k] = add_acc(arr, acc[ai], 34962, minmax=(k == "POSITION"))
            p["attributes"] = attrs
            it = np.uint16 if len(used) < 65536 else np.uint32
            ia = acc[p["indices"]].copy()
            ia["componentType"] = 5123 if it == np.uint16 else 5125
            p["indices"] = add_acc(inv.astype(it).reshape(-1, 1), ia, 34963)
            if p.get("targets"):
                raise SystemExit("不支持变形目标")
    for s in js.get("skins", []):
        if "inverseBindMatrices" in s:
            s["inverseBindMatrices"] = copy_acc(s["inverseBindMatrices"])
    for a in js.get("animations", []):
        for s in a["samplers"]:
            s["input"] = copy_acc(s["input"])
            s["output"] = copy_acc(s["output"])
    for im in js.get("images", []):
        if "bufferView" in im:
            bv = js["bufferViews"][im["bufferView"]]
            o = bv.get("byteOffset", 0)
            im["bufferView"] = put(blob[o:o + bv["byteLength"]])
    js["accessors"] = new_acc
    js["bufferViews"] = new_bvs
    while len(out) % 4:
        out.append(0)
    js["buffers"] = [{"byteLength": len(out)}]
    jb = json.dumps(js, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    while len(jb) % 4:
        jb += b" "
    total = 12 + 8 + len(jb) + 8 + len(out)
    with open(dst, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        f.write(struct.pack("<II", len(out), 0x004E4942))
        f.write(out)
    print("顶点 %d → %d；%d 字节 → %d 字节" % (v0, v1, len(blob), len(out)))


main()
