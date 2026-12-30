"""Container readers for the Shibuya data pack. Read only. Used by owlib.py."""
import os as _os; _os.environ.setdefault("OW_SRC", _os.path.abspath(_os.path.dirname(_os.path.abspath(__file__)) + "/../../.."))      # 默认查自己所在的工程
import gzip, json, os, struct
import numpy as np

ROOT = os.path.dirname(os.environ["OW_SRC"].replace("\\", "/").rstrip("/")) + "/"
SRC = os.environ.get("OW_SRC", ROOT + "游戏源码").replace("\\", "/").rstrip("/") + "/"
DATA = SRC + "content/map_shibuya/data/"


class Pack:
    """MCH1 / CST1 container: magic, u32 head length, JSON head, gzip blocks [name, offset, packed, raw]."""
    _open = {}

    def __init__(self, name):
        self.name = name
        self.path = DATA + name
        self.f = open(self.path, "rb")
        self.magic = self.f.read(4)
        ln = struct.unpack("<I", self.f.read(4))[0]
        self.head = json.loads(self.f.read(ln).decode("utf-8"))
        self.base = 8 + ln
        self.table = {b[0]: b for b in self.head["blocks"]}

    def names(self):
        return list(self.table)

    def has(self, nm):
        return nm in self.table

    def raw(self, nm):
        b = self.table[nm]
        self.f.seek(self.base + int(b[1]))
        out = gzip.decompress(self.f.read(int(b[2])))
        if len(b) > 3 and len(out) != int(b[3]):
            raise ValueError("%s %s: %d bytes, table says %d" % (self.name, nm, len(out), b[3]))
        return out

    def arr(self, nm, dtype, w=0):
        a = np.frombuffer(self.raw(nm), dtype)
        return a.reshape(-1, w) if w else a

    def f32(self, nm, w=0):
        return self.arr(nm, "<f4", w)

    def i32(self, nm, w=0):
        return self.arr(nm, "<i4", w)


def pack(name):
    if name not in Pack._open:
        Pack._open[name] = Pack(name)
    return Pack._open[name]


# ---------- Godot var_to_bytes ----------

def _var(b, at):
    h = struct.unpack_from("<I", b, at)[0]
    at += 4
    t = h & 0xFF
    big = bool(h & (1 << 16))
    if t == 0:
        return None, at
    if t == 1:
        return bool(struct.unpack_from("<I", b, at)[0]), at + 4
    if t == 2:
        return (struct.unpack_from("<q", b, at)[0], at + 8) if big else (struct.unpack_from("<i", b, at)[0], at + 4)
    if t == 3:
        return (struct.unpack_from("<d", b, at)[0], at + 8) if big else (struct.unpack_from("<f", b, at)[0], at + 4)
    if t in (4, 21):
        return _str(b, at)
    vec = {5: ("f", 2), 6: ("i", 2), 7: ("f", 4), 8: ("i", 4), 9: ("f", 3), 10: ("i", 3), 11: ("f", 6), 12: ("f", 4), 13: ("i", 4),
           14: ("f", 4), 15: ("f", 4), 16: ("f", 6), 17: ("f", 9), 18: ("f", 12), 19: ("f", 16), 20: ("f", 4)}
    if t in vec:
        k, n = vec[t]
        if k == "f" and big and t != 20:
            return struct.unpack_from("<%dd" % n, b, at), at + 8 * n
        return struct.unpack_from("<%d%s" % (n, k), b, at), at + 4 * n
    if t == 27:
        for sh in (16, 18):
            at = _typed(b, at, (h >> sh) & 3)
        n = struct.unpack_from("<I", b, at)[0] & 0x7FFFFFFF
        at += 4
        out = {}
        for _ in range(n):
            k, at = _var(b, at)
            v, at = _var(b, at)
            out[k] = v
        return out, at
    if t == 28:
        at = _typed(b, at, (h >> 16) & 3)
        n = struct.unpack_from("<I", b, at)[0] & 0x7FFFFFFF
        at += 4
        out = []
        for _ in range(n):
            v, at = _var(b, at)
            out.append(v)
        return out, at
    n = struct.unpack_from("<I", b, at)[0]
    at += 4
    if t == 29:
        return np.frombuffer(b, np.uint8, n, at), at + (n + 3) // 4 * 4
    if t == 34:
        out = []
        for _ in range(n):
            s, at = _str(b, at)
            out.append(s)
        return out, at
    flat = {30: ("<i4", 1), 31: ("<i8", 1), 32: ("<f4", 1), 33: ("<f8", 1), 35: ("<f4", 2), 36: ("<f4", 3), 37: ("<f4", 4), 38: ("<f4", 4)}
    if t not in flat:
        raise ValueError("variant type %d at %d" % (t, at))
    dt, w = flat[t]
    a = np.frombuffer(b, dt, n * w, at)
    return (a.reshape(-1, w) if w > 1 else a), at + a.nbytes


def _str(b, at):
    n = struct.unpack_from("<I", b, at)[0]
    at += 4
    return b[at:at + n].decode("utf-8"), at + (n + 3) // 4 * 4


def _typed(b, at, kind):
    if kind == 1:
        return at + 4
    if kind in (2, 3):
        return _str(b, at)[1]
    return at


class Room:
    """RBK1 container (room_city.bin, room_mesh.bin): zstd head = index JSON + var_to_bytes dictionary, zstd blocks."""
    _open = {}

    def __init__(self, name):
        from compression import zstd
        self._z = zstd
        self.f = open(DATA + name, "rb")
        assert self.f.read(4) == b"RBK1"
        raw, packed = struct.unpack("<II", self.f.read(8))
        self.base = 12 + packed
        body = zstd.decompress(self.f.read(packed))
        assert len(body) == raw
        n = struct.unpack_from("<I", body, 0)[0]
        self.table = json.loads(body[4:4 + n].decode("utf-8"))
        self.head = _var(body, 4 + n)[0]

    def raw(self, nm):
        b = self.table[nm]
        self.f.seek(self.base + int(b[0]))
        out = self._z.decompress(self.f.read(int(b[1])))
        assert len(out) == int(b[2])
        return out


def room(name):
    if name not in Room._open:
        Room._open[name] = Room(name)
    return Room._open[name]
