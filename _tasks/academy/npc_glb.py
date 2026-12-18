# -*- coding: utf-8 -*-
"""学院学生 NPC 的模型：miniw_assets 的皮肤 → assets/academy/npc/*.glb + 一张公用贴图 npc.png

  python _tasks/academy/npc_glb.py <miniw_assets/01_主角动画皮肤>

每个人：先用 _tasks/hero_skin/strip_glb.py 剥（只留点名的网格和动画、用得到的骨骼），这里再做：
  · 全身并成一件网格、一个表面（一个人一次绘制）。几件网格绑定矩阵不一样的：给那根骨骼挂一个不动的子骨骼带着另一份绑定矩阵
  · 贴图全部拼进一张 npc.png（八个人一张图、一份材质），每块四周留 4 像素同色边（缩小后不串色）
  · 顶点焊一遍、权重压成 u8；动画按误差抽掉多余的帧
"""
import io
import json
import os
import struct
import subprocess
import sys
import tempfile

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, 'assets', 'academy', 'npc')
PAD = 4
ATLAS = 1024
# 名字：(源目录前缀, 留哪几件网格, 留哪几段动画（100100 待机 / 100101 走）)
WHO = {
    'boy': ('青春校园套_Avatar_1000_162-163', 'part1,1,162,163,164,2', '100100,100101'),
    'sailor': ('可瑞尔_', 'body1,body,body2,body3', '100100,100101'),
    'hoodie': ('清夏_', 'face,body', '100100,100101'),
    'glasses': ('梅嘉_', 'body0,body1,body2,body3,body4,body5', '100100'),
    'cyber': ('电玩少女铃音_', 'face,body', '100100'),
    'bucket': ('马克_', 'face,hair,male1,male', '100100,100101'),
    'cat': ('栗子_', 'body0,body,body1,body2,body6', '100100'),
    'maid': ('琉璃酱_', 'body,eye', '100100'),
}
CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load(path):
    data = open(path, 'rb').read()
    off, js, blob = 12, None, b''
    while off < len(data):
        n, t = struct.unpack_from('<II', data, off)
        off += 8
        if t == 0x4E4F534A:
            js = json.loads(data[off:off + n].decode('utf-8'))
        else:
            blob = data[off:off + n]
        off += n
    return js, blob


def acc(js, blob, i):
    a = js['accessors'][i]
    bv = js['bufferViews'][a['bufferView']]
    n = NC[a['type']]
    return np.frombuffer(blob, CT[a['componentType']], a['count'] * n, bv.get('byteOffset', 0) + a.get('byteOffset', 0)).reshape(a['count'], n).copy()


def trs(n):
    if 'matrix' in n:
        return np.array(n['matrix'], float).reshape(4, 4).T
    m = np.eye(4)
    x, y, z, w = n.get('rotation', [0, 0, 0, 1])
    m[:3, :3] = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                          [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                          [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]) * np.array(n.get('scale', [1, 1, 1]), float)
    m[:3, 3] = n.get('translation', [0, 0, 0])
    return m


class Buf:
    def __init__(self):
        self.b, self.v, self.a = bytearray(), [], []

    def add(self, arr, kind, target=None, mm=False, norm=False):
        arr = np.ascontiguousarray(arr)
        while len(self.b) % 4:
            self.b.append(0)
        v = {'buffer': 0, 'byteOffset': len(self.b), 'byteLength': arr.nbytes}
        if target:
            v['target'] = target
        self.b.extend(arr.tobytes())
        self.v.append(v)
        a = {'bufferView': len(self.v) - 1, 'componentType': {x: k for k, x in CT.items()}[arr.dtype.type], 'count': len(arr), 'type': kind}
        if norm:
            a['normalized'] = True
        if mm:
            f = arr.reshape(len(arr), -1)
            a['min'], a['max'] = [float(x) for x in f.min(0)], [float(x) for x in f.max(0)]
        self.a.append(a)
        return len(self.a) - 1


def thin(t, v, tol):
    """直线插值的关键帧抽稀：去掉中间那些离连线不到 tol 的"""
    keep = [0]
    i, n = 0, len(t)
    while i < n - 1:
        j = n - 1
        while j > i + 1:
            k = np.arange(i + 1, j)
            f = ((t[k] - t[i]) / max(t[j] - t[i], 1e-9))[:, None]
            if np.abs(v[i] + (v[j] - v[i]) * f - v[k]).max() <= tol:
                break
            j = i + (j - i) * 3 // 4 if j - i > 8 else j - 1
        keep.append(j)
        i = j
    return keep


class Atlas:
    def __init__(self):
        self.im = Image.new('RGBA', (ATLAS, ATLAS), (255, 255, 255, 255))
        self.todo = {}

    def want(self, key, im, scale=1.0):
        w, h = im.size
        self.todo[key] = im.resize((max(16, int(w * scale)), max(16, int(h * scale))), Image.LANCZOS) if scale != 1.0 else im

    def pack(self):
        self.at = {}
        free = [(0, 0, ATLAS, ATLAS)]
        for key, im in sorted(self.todo.items(), key=lambda t: -max(t[1].size) * 4096 - t[1].size[0] * t[1].size[1]):
            w, h = im.size
            free.sort(key=lambda r: (min(r[2] - w, r[3] - h), r[1], r[0]))
            r = next((r for r in free if r[2] >= w and r[3] >= h), None)
            assert r, ('贴图放不下', key)
            free.remove(r)
            x, y, rw, rh = r
            if rw - w < rh - h:
                free += [(x + w, y, rw - w, h), (x, y + h, rw, rh - h)]
            else:
                free += [(x + w, y, rw - w, rh), (x, y + h, w, rh - h)]
            inner = im.resize((w - PAD * 2, h - PAD * 2), Image.LANCZOS)
            a = np.array(inner)
            a = np.pad(a, ((PAD, PAD), (PAD, PAD), (0, 0)), mode='edge')
            self.im.paste(Image.fromarray(a), (x, y))
            self.at[key] = ((x + PAD) / ATLAS, (y + PAD) / ATLAS, (w - PAD * 2) / ATLAS, (h - PAD * 2) / ATLAS)


def main():
    src = sys.argv[1]
    os.makedirs(OUT, exist_ok=True)
    tmp = tempfile.mkdtemp()
    at = Atlas()
    data = {}
    for nm, (pre, keep, anims) in WHO.items():
        d = [x for x in os.listdir(src) if x.startswith(pre)][0]
        f = [x for x in os.listdir(os.path.join(src, d)) if '第三人称主体_PREFAB' in x and x.endswith('.glb')][0]
        p = os.path.join(src, d, f)
        q = os.path.join(tmp, nm + '.glb')
        r = subprocess.run([sys.executable, os.path.join(ROOT, '_tasks', 'hero_skin', 'strip_glb.py'), p, q, '--name', nm, '--keep', keep, '--anims', anims],
                           capture_output=True, env=dict(os.environ, PYTHONIOENCODING='utf-8'))
        assert r.returncode == 0, r.stderr.decode('utf-8', 'replace')
        js, blob = load(q)
        data[nm] = (js, blob, os.path.getsize(p))
        for k, im in enumerate(js['images']):
            bv = js['bufferViews'][im['bufferView']]
            img = Image.open(io.BytesIO(blob[bv.get('byteOffset', 0):bv.get('byteOffset', 0) + bv['byteLength']])).convert('RGBA')
            if nm == 'bucket' and k == 0:      # 帽子上印的别家商标涂掉
                px = np.array(img)
                px[34:108, 100:127] = px[60, 92]
                img = Image.fromarray(px)
            if im['name'] == 'face.png' and nm == 'boy':
                w, h = img.size
                img = img.crop((int(w * 0.86), int(h * 0.04), w, int(h * 0.34)))
                at.boy = (0.86, 0.04, 0.14, 0.30)
            at.want((nm, k), img, 0.5 if img.size[0] == 71 or img.size[0] == 72 else (0.75 if img.size[0] == 512 else 1.0))
    at.pack()
    at.im.save(os.path.join(OUT, 'npc.png'), optimize=True)
    tot = 0
    for nm, (js, blob, size0) in data.items():
        nodes = js['nodes']
        parent = {c: i for i, n in enumerate(nodes) for c in n.get('children', [])}

        joints, ibms, key = [], [], {}

        def joint(node, ibm):
            k = (node, tuple(np.round(ibm.reshape(-1), 4)))
            if k in key:
                return key[k]
            n2 = node
            if node in joints:      # 同一根骨骼、另一份绑定矩阵：挂个不动的子骨骼
                nodes.append({'name': nodes[node]['name'] + '_b%d' % len(joints)})
                n2 = len(nodes) - 1
                nodes[node].setdefault('children', []).append(n2)
            joints.append(n2)
            ibms.append(ibm)
            key[k] = len(joints) - 1
            return key[k]

        P, N, U, J, W, I = [], [], [], [], [], []
        base = 0
        wrap = 0
        carrier = None
        for ni, n in enumerate(list(nodes)):
            if 'mesh' not in n:
                continue
            sk = js['skins'][n['skin']]
            ib = acc(js, blob, sk['inverseBindMatrices']).reshape(-1, 4, 4)
            carrier = ni if carrier is None else carrier
            for p in js['meshes'][n['mesh']]['primitives']:
                a = p['attributes']
                pos, nor, uv = [acc(js, blob, a[x]).astype(np.float32) for x in ('POSITION', 'NORMAL', 'TEXCOORD_0')]
                jj, ww = acc(js, blob, a['JOINTS_0']).astype(int), acc(js, blob, a['WEIGHTS_0']).astype(float)
                idx = acc(js, blob, p['indices']).reshape(-1, 3).astype(int)
                ti = js['textures'][js['materials'][p['material']]['pbrMetallicRoughness']['baseColorTexture']['index']]['source']
                if nm == 'boy' and js['images'][ti]['name'] == 'face.png':
                    uv = (uv - at.boy[:2]) / np.array(at.boy[2:])
                # 拆成独立三角形（一会儿再焊）；贴图坐标出了 0~1 的整块挪回来
                tuv = uv[idx]
                tuv = tuv - np.floor(tuv.mean(axis=1, keepdims=True))
                wrap += int(((tuv < -0.02) | (tuv > 1.02)).any(axis=(1, 2)).sum())
                tuv = np.clip(tuv, 0.0, 1.0)
                x, y, w, h = at.at[(nm, ti)]
                U.append((tuv * (w, h) + (x, y)).reshape(-1, 2).astype(np.float32))
                lut = {}
                for k in np.unique(jj[ww > 1e-4]):
                    lut[int(k)] = joint(sk['joints'][k], ib[k])
                f = idx.reshape(-1)
                P.append(pos[f])
                N.append(nor[f])
                jn = np.vectorize(lambda z: lut.get(int(z), 0))(jj[f])
                jn[ww[f] <= 1e-4] = 0
                J.append(jn)
                W.append(ww[f])
        P, N, U, J, W = [np.concatenate(x) for x in (P, N, U, J, W)]
        wq = np.round(W * 255).astype(int)
        wq[np.arange(len(wq)), wq.argmax(1)] += 255 - wq.sum(1)
        s = np.abs(P).max()
        k = np.column_stack([np.round(P / s * 20000).astype(int), np.round(N * 40).astype(int), np.round(U * 4096).astype(int), J, wq])
        _, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True)
        inv = inv.reshape(-1, 3)
        inv = inv[(inv[:, 0] != inv[:, 1]) & (inv[:, 1] != inv[:, 2]) & (inv[:, 0] != inv[:, 2])]
        o = Buf()
        at_ = {'POSITION': o.add(P[first].astype(np.float32), 'VEC3', 34962, mm=True), 'NORMAL': o.add(N[first].astype(np.float32), 'VEC3', 34962),
               'TEXCOORD_0': o.add(U[first].astype(np.float32), 'VEC2', 34962), 'JOINTS_0': o.add(J[first].astype(np.uint8), 'VEC4', 34962),
               'WEIGHTS_0': o.add(wq[first].astype(np.uint8), 'VEC4', 34962, norm=True)}
        ix = o.add(inv.reshape(-1, 1).astype(np.uint16), 'SCALAR', 34963)
        skin = {'name': nm, 'joints': joints, 'inverseBindMatrices': o.add(np.array(ibms, np.float32).reshape(-1, 16), 'MAT4')}
        for ni, n in enumerate(nodes):
            n.pop('mesh', None)
            n.pop('skin', None)
        nodes[carrier].update({'mesh': 0, 'skin': 0, 'name': 'npc_mesh'})
        an = []
        keys = [0, 0]
        for a in js['animations']:
            sm, ch = [], []
            for c in a['channels']:
                q = a['samplers'][c['sampler']]
                assert q.get('interpolation', 'LINEAR') in ('LINEAR', 'STEP'), q
                t, v = acc(js, blob, q['input']).reshape(-1), acc(js, blob, q['output']).astype(np.float32)
                if c['target']['path'] == 'rotation':
                    for z in range(1, len(v)):
                        if (v[z] @ v[z - 1]) < 0:
                            v[z] = -v[z]
                keys[0] += len(t)
                kk = thin(t, v, 0.004 if c['target']['path'] == 'rotation' else 0.08)
                if len(kk) == 2 and np.abs(v[kk[0]] - v[kk[1]]).max() < 1e-4:
                    kk = kk[:1]
                keys[1] += len(kk)
                sm.append({'input': o.add(t[kk].astype(np.float32).reshape(-1, 1), 'SCALAR', mm=True), 'output': o.add(v[kk], 'VEC4' if v.shape[1] == 4 else 'VEC3')})
                ch.append({'sampler': len(sm) - 1, 'target': c['target']})
            an.append({'name': a['name'], 'samplers': sm, 'channels': ch})
        out = {'asset': {'version': '2.0', 'generator': 'npc_glb.py'}, 'scene': 0, 'scenes': js['scenes'], 'nodes': nodes,
               'meshes': [{'name': nm, 'primitives': [{'attributes': at_, 'indices': ix, 'material': 0}]}],
               'materials': [{'name': 'npc', 'pbrMetallicRoughness': {'metallicFactor': 0.0, 'roughnessFactor': 1.0}}],
               'skins': [skin], 'animations': an, 'accessors': o.a, 'bufferViews': o.v, 'buffers': [{'byteLength': len(o.b)}]}
        j = json.dumps(out, ensure_ascii=False, separators=(',', ':')).encode('utf-8')
        j += b' ' * (-len(j) % 4)
        while len(o.b) % 4:
            o.b.append(0)
        fp = os.path.join(OUT, nm + '.glb')
        open(fp, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(j) + len(o.b)) + struct.pack('<II', len(j), 0x4E4F534A) + j + struct.pack('<II', len(o.b), 0x004E4942) + bytes(o.b))
        sz = os.path.getsize(fp)
        tot += sz
        print('%-8s 源 %5.1f MB → %4d KB  三角 %5d 顶点 %5d 骨骼 %d 关键帧 %d→%d 出界 %d' % (nm, size0 / 1e6, sz // 1024, len(inv), len(first), len(joints), keys[0], keys[1], wrap))
    print('合计 %d KB + 贴图 %d KB；源文件 %.0f MB' % (tot // 1024, os.path.getsize(os.path.join(OUT, 'npc.png')) // 1024, sum(x[2] for x in data.values()) / 1e6))


if __name__ == '__main__':
    main()
