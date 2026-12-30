"""Geometry types and helpers for owlib: Mesh (merged triangles), Inst (prototypes + transforms), hashing, queries."""
import numpy as np


def cat(xs, w=None, dtype=None):
    xs = [x for x in xs if x is not None and len(x)]
    if not xs:
        return np.zeros((0, w) if w else (0,), dtype or np.float32)
    return np.concatenate(xs)


class Mesh:
    """Merged triangle set.
    pos (V,3) f32 world metres; nrm (V,3) f32 (zeros when the source has none)
    idx (T,3) i32; lay (T,) f32 material layer / colour id of the first corner; aux (T,) f32 second material value
    blk (T,) i32 index into blocks[]; blocks[i] = "file:block[:row]" names
    """
    KEYS = ("pos", "nrm", "idx", "lay", "aux", "blk")

    def __init__(self, pos, idx, nrm=None, lay=None, aux=None, blk=None, blocks=None, name=""):
        self.name = name
        self.pos = np.asarray(pos, np.float32).reshape(-1, 3)
        self.idx = np.asarray(idx, np.int32).reshape(-1, 3)
        t = len(self.idx)
        self.nrm = np.zeros_like(self.pos) if nrm is None else np.asarray(nrm, np.float32).reshape(-1, 3)
        self.lay = np.zeros(t, np.float32) if lay is None else np.asarray(lay, np.float32)
        self.aux = np.zeros(t, np.float32) if aux is None else np.asarray(aux, np.float32)
        self.blk = np.zeros(t, np.int32) if blk is None else np.asarray(blk, np.int32)
        self.blocks = blocks or [name]

    def __len__(self):
        return len(self.idx)

    def __repr__(self):
        b = self.bounds()
        return "<Mesh %s %d tris %d verts %d blocks %s>" % (self.name, len(self.idx), len(self.pos), len(self.blocks), np.round(b, 1).tolist() if b is not None else "empty")

    def bounds(self):
        if not len(self.idx):
            return None
        p = self.pos[np.unique(self.idx)]
        return np.stack([p.min(0), p.max(0)])

    def tri(self):
        """(T,3,3) f32 corners"""
        return self.pos[self.idx]

    def box(self):
        """(T,6): x0 y0 z0 x1 y1 z1 per triangle"""
        t = self.pos[self.idx]
        return np.concatenate([t.min(1), t.max(1)], 1)

    def face(self):
        """(unit outward normal (T,3), area (T,)). Godot front faces are wound clockwise, so the cross product is flipped"""
        t = self.pos[self.idx].astype(np.float64)
        n = np.cross(t[:, 2] - t[:, 0], t[:, 1] - t[:, 0])
        l = np.linalg.norm(n, axis=1)
        return n / np.maximum(l, 1e-12)[:, None], l * .5

    def pick(self, sel):
        """sub mesh from a triangle mask or index array; vertices are compacted"""
        i = self.idx[sel]
        u, inv = np.unique(i, return_inverse=True)
        return Mesh(self.pos[u], inv.reshape(-1, 3), self.nrm[u], self.lay[sel], self.aux[sel], self.blk[sel], self.blocks, self.name)

    def clip(self, box):
        """triangles whose xz bounds touch box=(x0,z0,x1,z1)"""
        if box is None:
            return self
        b = self.box()
        return self.pick((b[:, 3] >= box[0]) & (b[:, 0] <= box[2]) & (b[:, 5] >= box[1]) & (b[:, 2] <= box[3]))

    def block_name(self, t):
        return self.blocks[int(self.blk[t])]


def join(meshes, name=""):
    """concatenate; block names are kept"""
    meshes = [m for m in meshes if m is not None and len(m)]
    if not meshes:
        return Mesh(np.zeros((0, 3)), np.zeros((0, 3), int), name=name, blocks=[name])
    vo = np.cumsum([0] + [len(m.pos) for m in meshes])
    bo = np.cumsum([0] + [len(m.blocks) for m in meshes])
    return Mesh(np.concatenate([m.pos for m in meshes]), np.concatenate([m.idx + vo[i] for i, m in enumerate(meshes)]),
                np.concatenate([m.nrm for m in meshes]), np.concatenate([m.lay for m in meshes]), np.concatenate([m.aux for m in meshes]),
                np.concatenate([m.blk + bo[i] for i, m in enumerate(meshes)]), sum([list(m.blocks) for m in meshes], []), name)


def xform(xf, p):
    """rows of 12 (Godot MultiMesh order) applied to p: xf (12,) or (N,12) with p (N,3)"""
    xf = np.asarray(xf, np.float64)
    p = np.asarray(p, np.float64)
    if xf.ndim == 1:
        return p @ xf.reshape(3, 4)[:, :3].T + xf.reshape(3, 4)[:, 3]
    m = xf.reshape(-1, 3, 4)
    return np.einsum("nij,nj->ni", m[:, :, :3], p) + m[:, :, 3]


def rows(basis_x, basis_y, basis_z, origin):
    """(N,3) columns -> (N,12) rows"""
    b = np.stack([basis_x, basis_y, basis_z, origin], 2)
    return b.reshape(-1, 12)


def yaw_rows(x, y, z, yaw, sx=1., sy=1., sz=1.):
    """Basis(UP, yaw) scaled local, Godot sign: local +z -> (sin yaw, cos yaw)"""
    x, y, z, yaw = [np.asarray(v, np.float64) for v in np.broadcast_arrays(x, y, z, yaw)]
    c, s, o = np.cos(yaw), np.sin(yaw), np.zeros_like(yaw)
    return rows(np.stack([c * sx, o, -s * sx], 1), np.stack([o, o + sy, o], 1), np.stack([s * sz, o, c * sz], 1), np.stack([x, y, z], 1))


class Inst:
    """Instanced layer. protos = list of Mesh in local space; pid (M,) prototype index; xf (M,12) world rows; tag (M,) source row"""

    def __init__(self, protos, pid, xf, tag=None, name=""):
        self.name = name
        self.protos = protos
        self.pid = np.asarray(pid, np.int32)
        self.xf = np.asarray(xf, np.float32).reshape(-1, 12)
        self.tag = np.arange(len(self.pid), dtype=np.int32) if tag is None else np.asarray(tag, np.int32)

    def __len__(self):
        """triangle count when fully expanded"""
        n = np.array([len(p) for p in self.protos] or [0])
        return int(n[self.pid].sum()) if len(self.pid) else 0

    def __repr__(self):
        return "<Inst %s %d instances of %d prototypes, %d tris expanded>" % (self.name, len(self.pid), len(self.protos), len(self))

    def names(self):
        return [p.name for p in self.protos]

    def origin(self):
        return self.xf[:, [3, 7, 11]]

    def aabb(self):
        """(M,6) world bounds of every instance (transformed prototype box)"""
        out = np.zeros((len(self.pid), 6), np.float32)
        for k, p in enumerate(self.protos):
            s = np.nonzero(self.pid == k)[0]
            if not len(s) or not len(p):
                continue
            b = p.bounds()
            c = (b[0] + b[1]) * .5
            h = (b[1] - b[0]) * .5
            m = self.xf[s].reshape(-1, 3, 4)
            cc = m[:, :, :3] @ c + m[:, :, 3]
            hh = np.abs(m[:, :, :3]) @ h
            out[s] = np.concatenate([cc - hh, cc + hh], 1)
        return out

    def expand(self, box=None, only=None):
        """Mesh of the instances whose bounds touch box=(x0,z0,x1,z1). blk = prototype index, aux = instance index (row in pid/xf/tag)."""
        sel = np.ones(len(self.pid), bool)
        if box is not None:
            b = self.aabb()
            sel &= (b[:, 3] >= box[0]) & (b[:, 0] <= box[2]) & (b[:, 5] >= box[1]) & (b[:, 2] <= box[3])
        if only is not None:
            want = [i for i, p in enumerate(self.protos) if (only(p.name) if callable(only) else p.name in only)]
            sel &= np.isin(self.pid, want)
        P, N, I, L, A, B = [], [], [], [], [], []
        base = 0
        for k, p in enumerate(self.protos):
            s = np.nonzero(sel & (self.pid == k))[0]
            if not len(s) or not len(p):
                continue
            m = self.xf[s].astype(np.float64).reshape(-1, 3, 4)
            q = np.einsum("nij,vj->nvi", m[:, :, :3], p.pos.astype(np.float64)) + m[:, None, :, 3]
            nn = np.einsum("nij,vj->nvi", m[:, :, :3], p.nrm.astype(np.float64))
            nn /= np.maximum(np.linalg.norm(nn, axis=2, keepdims=True), 1e-9)
            nv = len(p.pos)
            P.append(q.reshape(-1, 3).astype(np.float32))
            N.append(nn.reshape(-1, 3).astype(np.float32))
            I.append((p.idx[None] + (np.arange(len(s)) * nv + base)[:, None, None]).reshape(-1, 3).astype(np.int32))
            L.append(np.tile(p.lay, len(s)))
            A.append(np.repeat(s, len(p)).astype(np.float32))
            B.append(np.full(len(s) * len(p), k, np.int32))
            base += nv * len(s)
        if not P:
            return Mesh(np.zeros((0, 3)), np.zeros((0, 3), int), name=self.name, blocks=self.names() or [self.name])
        return Mesh(np.concatenate(P), np.concatenate(I), np.concatenate(N), np.concatenate(L), np.concatenate(A), np.concatenate(B), self.names(), self.name)


# ---------- spatial hash ----------

def cells_of(lo, hi, cell):
    """rasterise xz boxes: returns (item index, cell key) pairs; key = (ix+4096)*8192+(iz+4096) in units of cell"""
    a = np.floor(np.asarray(lo, np.float64) / cell).astype(np.int64)
    b = np.floor(np.asarray(hi, np.float64) / cell).astype(np.int64)
    n = b - a + 1
    cnt = n[:, 0] * n[:, 1]
    item = np.repeat(np.arange(len(a)), cnt)
    off = np.arange(len(item)) - np.repeat(np.cumsum(cnt) - cnt, cnt)
    w = n[item, 0]
    return item, key_of(a[item, 0] + off % w, a[item, 1] + off // w)


def key_of(i, j):
    return (np.asarray(i, np.int64) + 131072) * 262144 + (np.asarray(j, np.int64) + 131072)


class Hash:
    """item boxes in xz cells; pairs(x,z) gives candidate (point, item) pairs"""

    def __init__(self, lo, hi, cell):
        self.cell = float(cell)
        it, k = cells_of(lo, hi, cell)
        o = np.argsort(k, kind="stable")
        self.item = it[o]
        self.keys, self.start = np.unique(k[o], return_index=True)
        self.end = np.append(self.start[1:], len(o))

    def pairs(self, x, z):
        k = key_of(np.floor(np.asarray(x, np.float64) / self.cell).astype(np.int64), np.floor(np.asarray(z, np.float64) / self.cell).astype(np.int64))
        if not len(self.keys):
            return np.zeros(0, np.int64), np.zeros(0, np.int64)
        j = np.minimum(np.searchsorted(self.keys, k), len(self.keys) - 1)
        ok = self.keys[j] == k
        cnt = np.where(ok, self.end[j] - self.start[j], 0)
        pt = np.repeat(np.arange(len(k)), cnt)
        off = np.arange(len(pt)) - np.repeat(np.cumsum(cnt) - cnt, cnt)
        return pt, self.item[self.start[j][pt] + off]


class Drop:
    """vertical line queries against a Mesh"""

    def __init__(self, mesh, cell=4.):
        self.mesh = mesh
        b = mesh.box()
        self.hash = Hash(b[:, [0, 2]], b[:, [3, 5]], cell)
        self.t = mesh.tri().astype(np.float64)

    def hits(self, x, z, eps=1e-6):
        """every crossing: (point index, y, triangle index); vertical triangles are skipped"""
        x = np.atleast_1d(np.asarray(x, np.float64))
        z = np.atleast_1d(np.asarray(z, np.float64))
        P, Y, T = [], [], []
        for s in range(0, len(x), 200000):
            p, t = self.hash.pairs(x[s:s + 200000], z[s:s + 200000])
            p = p + s
            a, b, c = self.t[t, 0], self.t[t, 1], self.t[t, 2]
            d = (b[:, 2] - c[:, 2]) * (a[:, 0] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (a[:, 2] - c[:, 2])
            ok = np.abs(d) > 1e-10
            dd = np.where(ok, d, 1.)
            u = ((b[:, 2] - c[:, 2]) * (x[p] - c[:, 0]) + (c[:, 0] - b[:, 0]) * (z[p] - c[:, 2])) / dd
            v = ((c[:, 2] - a[:, 2]) * (x[p] - c[:, 0]) + (a[:, 0] - c[:, 0]) * (z[p] - c[:, 2])) / dd
            w = 1 - u - v
            ok &= (u >= -eps) & (v >= -eps) & (w >= -eps)
            P.append(p[ok])
            T.append(t[ok])
            Y.append((u * a[:, 1] + v * b[:, 1] + w * c[:, 1])[ok])
        return np.concatenate(P), np.concatenate(Y), np.concatenate(T)

    def top(self, x, z, below=np.inf):
        """highest crossing under `below` (nan when none), and its triangle (-1)"""
        x = np.atleast_1d(np.asarray(x, np.float64))
        p, y, t = self.hits(x, z)
        below = np.broadcast_to(below, x.shape)
        k = y < below[p]
        p, y, t = p[k], y[k], t[k]
        o = np.lexsort((y, p))
        out = np.full(len(x), np.nan)
        tri = np.full(len(x), -1)
        out[p[o]] = y[o]
        tri[p[o]] = t[o]
        return out, tri


# ---------- 9-float solids ----------

def solid_lo_hi(s):
    ex = np.abs(s[:, 2]) * s[:, 4] + np.abs(s[:, 3]) * s[:, 5]
    ez = np.abs(s[:, 3]) * s[:, 4] + np.abs(s[:, 2]) * s[:, 5]
    return np.stack([s[:, 0] - ex, s[:, 1] - ez], 1), np.stack([s[:, 0] + ex, s[:, 1] + ez], 1)


def solid_corners(s):
    """(N,8,3): bottom ring then top ring, order (-u,-w) (+u,-w) (+u,+w) (-u,+w)"""
    s = np.asarray(s, np.float64)
    u = s[:, 2:4] * s[:, 4:5]
    w = np.stack([-s[:, 3], s[:, 2]], 1) * s[:, 5:6]
    c = s[:, :2]
    r = np.stack([c - u - w, c + u - w, c + u + w, c - u + w], 1)
    out = np.zeros((len(s), 8, 3))
    out[:, :4, 0] = out[:, 4:, 0] = r[:, :, 0]
    out[:, :4, 2] = out[:, 4:, 2] = r[:, :, 1]
    out[:, :4, 1] = s[:, 8:9]
    out[:, 4, 1] = out[:, 7, 1] = s[:, 6]
    out[:, 5, 1] = out[:, 6, 1] = s[:, 7]
    return out


def solid_mesh(s, name="solids"):
    """12 triangles per box; aux = solid row"""
    c = solid_corners(s)
    f = np.array([[4, 7, 6], [4, 6, 5], [0, 1, 2], [0, 2, 3], [0, 4, 5], [0, 5, 1], [1, 5, 6], [1, 6, 2], [2, 6, 7], [2, 7, 3], [3, 7, 4], [3, 4, 0]])
    n = len(s)
    return Mesh(c.reshape(-1, 3), (f[None] + np.arange(n)[:, None, None] * 8).reshape(-1, 3), aux=np.repeat(np.arange(n), 12), name=name)


class Solids:
    """boxes (N,9) with src ids; queries follow co_data.gd / mc_data.gd (solid_h, solid_ceil, solid_box_at)"""

    def __init__(self, s, src=None, names=None):
        self.s = np.asarray(s, np.float64).reshape(-1, 9)
        self.src = np.zeros(len(self.s), np.int32) if src is None else np.asarray(src)
        self.names = names or [""]
        lo, hi = solid_lo_hi(self.s)
        self.hash = Hash(lo, hi, 8.)

    def _pairs(self, x, z):
        p, i = self.hash.pairs(x, z)
        s = self.s[i]
        dx, dz = x[p] - s[:, 0], z[p] - s[:, 1]
        u = dx * s[:, 2] + dz * s[:, 3]
        ok = (np.abs(u) <= s[:, 4]) & (np.abs(dz * s[:, 2] - dx * s[:, 3]) <= s[:, 5])
        p, i, s, u = p[ok], i[ok], s[ok], u[ok]
        top = s[:, 6] + (s[:, 7] - s[:, 6]) * (u / np.maximum(s[:, 4], 1e-9) * .5 + .5)
        return p, i, top, s[:, 8]

    def at(self, x, z):
        """all boxes covering each point: (point, solid row, top there, bottom)"""
        return self._pairs(np.atleast_1d(np.asarray(x, np.float64)), np.atleast_1d(np.asarray(z, np.float64)))

    def top(self, x, z, below=1e9):
        """highest top among boxes whose bottom is under `below`; -1e9 when none. Returns (y, row or -1)"""
        x, z = np.atleast_1d(np.asarray(x, np.float64)), np.atleast_1d(np.asarray(z, np.float64))
        below = np.broadcast_to(below, x.shape)
        p, i, t, b = self._pairs(x, z)
        k = b < below[p]
        p, i, t = p[k], i[k], t[k]
        o = np.lexsort((t, p))
        y, r = np.full(len(x), -1e9), np.full(len(x), -1)
        y[p[o]] = t[o]
        r[p[o]] = i[o]
        return y, r

    def ceil(self, x, z, above):
        """lowest bottom at or over `above`; 1e9 when none. Returns (y, row or -1)"""
        x, z = np.atleast_1d(np.asarray(x, np.float64)), np.atleast_1d(np.asarray(z, np.float64))
        above = np.broadcast_to(above, x.shape)
        p, i, t, b = self._pairs(x, z)
        k = b >= above[p]
        p, i, b = p[k], i[k], b[k]
        o = np.lexsort((-b, p))
        y, r = np.full(len(x), 1e9), np.full(len(x), -1)
        y[p[o]] = b[o]
        r[p[o]] = i[o]
        return y, r

    def inside(self, x, y, z):
        """row of a box containing the point, -1 when free"""
        x, z = np.atleast_1d(np.asarray(x, np.float64)), np.atleast_1d(np.asarray(z, np.float64))
        y = np.broadcast_to(np.asarray(y, np.float64), x.shape)
        p, i, t, b = self._pairs(x, z)
        k = (y[p] >= b) & (y[p] <= t)
        r = np.full(len(x), -1)
        r[p[k]] = i[k]
        return r
