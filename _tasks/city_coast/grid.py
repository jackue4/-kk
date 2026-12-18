"""涩谷现有栅格（content/map_shibuya/data/grid_layers.bin）：高度、楼号、地面分类，2048 × 2048、1 米一格"""
import gzip, struct, functools, os
import numpy as np

F = os.path.dirname(os.path.abspath(__file__)) + "/../../content/map_shibuya/data/grid_layers.bin"


@functools.lru_cache(None)
def layer(i):
    b = open(F, "rb").read(); n = struct.unpack("<4I", b[4:20]); o = 20 + sum(n[:i]); return gzip.decompress(b[o:o + n[i]])


def terr(): return (np.frombuffer(layer(0), "<u2").reshape(2048, 2048).astype(float) / 100 - 50).astype("f4")
def bid(): return np.frombuffer(layer(1), "<u2").reshape(2048, 2048)
def ground(): return np.frombuffer(layer(2), "u1").reshape(2048, 2048, 4)
