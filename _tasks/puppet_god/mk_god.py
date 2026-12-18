"""资源库怪物 → 牵丝之神的模型。只读 Git LFS 缓存，不动资源库。
  python -I -X utf8 _tasks/puppet_god/mk_god.py
05_生物动画/虚空幻影-迅_100068 → assets/puppet_god/pg_god.glb（拆成 core / claw_l / claw_r 三个网格共一副骨架，只留用到的动作）
05_生物动画/婆娑莲华0级_110151 → assets/puppet_god/pg_lotus.glb（只留待机）"""
import json, struct, subprocess, re, os
import numpy as np
REPO = 'H:/游戏资源'
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'puppet_god')
CT = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}


def lfs(p):
    t = subprocess.run(['git', '-C', REPO, 'show', 'HEAD:miniw_assets/' + p], capture_output=True).stdout.decode()
    o = re.search(r'sha256:(\w+)', t).group(1)
    return open(f'{REPO}/.git/lfs/objects/{o[:2]}/{o[2:4]}/{o}', 'rb').read()


class G:
    def __init__(s, b):
        n = struct.unpack('<I', b[12:16])[0]
        s.j = json.loads(b[20:20 + n]); s.b = b[28 + n:]
        s.out = bytearray(); s.bv = []; s.ac = []

    def acc(s, i):
        a = s.j['accessors'][i]; v = s.j['bufferViews'][a['bufferView']]; c = NC[a['type']]; d = np.dtype(CT[a['componentType']])
        o = v.get('byteOffset', 0) + a.get('byteOffset', 0); st = v.get('byteStride', 0)
        if st and st != d.itemsize * c:
            r = np.frombuffer(s.b, np.uint8, offset=o, count=st * (a['count'] - 1) + d.itemsize * c)
            r = np.lib.stride_tricks.as_strided(r, (a['count'], d.itemsize * c), (st, 1)).copy().view(d)
        else:
            r = np.frombuffer(s.b, d, count=a['count'] * c, offset=o)
        return r.reshape(a['count'], c), a

    def view(s, raw):
        while len(s.out) % 4: s.out.append(0)
        s.bv.append({'buffer': 0, 'byteOffset': len(s.out), 'byteLength': len(raw)}); s.out += raw
        return len(s.bv) - 1

    def add(s, arr, like, mm=False):
        d = {'bufferView': s.view(arr.tobytes()), 'componentType': like['componentType'], 'count': len(arr), 'type': like['type']}
        if like.get('normalized'): d['normalized'] = True
        if mm: d['min'] = arr.min(0).tolist(); d['max'] = arr.max(0).tolist()
        s.ac.append(d); return len(s.ac) - 1


def thin(t, v, eps):
    """去掉线性插值就能还原的关键帧"""
    keep = [0]; n = len(t); i = 0
    while i < n - 1:
        k = i + 1
        while k + 1 < n:
            u = ((t[i + 1:k + 1] - t[i]) / (t[k + 1] - t[i]))[:, None]
            if np.abs(v[i] * (1 - u) + v[k + 1] * u - v[i + 1:k + 1]).max() > eps: break
            k += 1
        keep.append(k); i = k
    return np.array(keep)


def build(path, dst, clips, split):
    g = G(lfs(path)); j = g.j; nd = j['nodes']
    memo = {}
    def cp(i, mm=False):
        if i not in memo:
            a, like = g.acc(i); memo[i] = g.add(a, like, mm)
        return memo[i]
    mi = [i for i, x in enumerate(nd) if 'mesh' in x][0]; sk = j['skins'][nd[mi]['skin']]
    pr = j['meshes'][nd[mi]['mesh']]['primitives'][0]
    idx = g.acc(pr['indices'])[0].reshape(-1, 3).astype(np.int64)
    at = {k: g.acc(v) for k, v in pr['attributes'].items()}
    lab = np.zeros(len(idx), int)
    if split:
        for s, side in enumerate('LR'):
            sub = set()
            def walk(i): sub.add(i); [walk(c) for c in nd[i].get('children', [])]
            walk([i for i, x in enumerate(nd) if x.get('name') == f'Bip001 {side} Forearm'][0])
            js = np.array([1.0 if n in sub else 0.0 for n in sk['joints']])
            w = (js[at['JOINTS_0'][0]] * at['WEIGHTS_0'][0]).sum(1) / at['WEIGHTS_0'][0].sum(1).clip(1e-6)
            # 按连在一起的壳分，不从中间切断
            _, weld = np.unique(np.round(at['POSITION'][0], 3), axis=0, return_inverse=True); weld = weld.ravel()
            p = np.arange(weld.max() + 1)
            def f(x):
                while p[x] != x: p[x] = p[p[x]]; x = p[x]
                return x
            for t in weld[idx]:
                a = f(t[0]); p[f(t[1])] = a; p[f(t[2])] = a
            root = np.array([f(x) for x in weld[idx[:, 0]]])
            for r in np.unique(root):
                m = root == r; mean = w[idx[m]].mean()
                if mean > 0.02: pass
            lab[w[idx].mean(1) > 0.5] = s + 1
    meshes = []
    for l, nm in enumerate(['core', 'claw_l', 'claw_r'] if split else ['lotus']):
        t = idx[lab == l]; u, inv = np.unique(t, return_inverse=True)
        a = {k: g.add(v[0][u], v[1], k == 'POSITION') for k, v in at.items()}
        ii = g.add(inv.reshape(-1, 1).astype(np.uint16), {'componentType': 5123, 'type': 'SCALAR'})
        meshes.append({'name': nm, 'primitives': [{'attributes': a, 'indices': ii, 'material': 0}]}); print(' ', nm, len(t), '面')
    sk['inverseBindMatrices'] = cp(sk['inverseBindMatrices'])
    an = []
    for a in j['animations']:
        k = a['name'].split('_')[-1]
        if k not in clips: continue
        ns = []; nc = []
        for c in a['channels']:
            s = a['samplers'][c['sampler']]; t, tl = g.acc(s['input']); v, vl = g.acc(s['output'])
            if v.dtype == np.float32 and s.get('interpolation', 'LINEAR') == 'LINEAR':
                v = v.copy()
                if c['target']['path'] == 'scale' and np.abs(v - 1).max() < 2e-3: continue
                if c['target']['path'] == 'rotation':
                    for q in range(1, len(v)):
                        if (v[q] * v[q - 1]).sum() < 0: v[q] = -v[q]
                kp = thin(t[:, 0], v, 0.0015 if c['target']['path'] == 'rotation' else 0.003) if len(t) > 2 else np.arange(len(t))
                t = t[kp]; v = v[kp]
            ns.append({'input': g.add(t, tl, True), 'output': g.add(v, vl), 'interpolation': s.get('interpolation', 'LINEAR')})
            nc.append({'sampler': len(ns) - 1, 'target': c['target']})
        an.append({'name': k, 'samplers': ns, 'channels': nc})
    j['animations'] = an
    im = j['images'][0]; v = j['bufferViews'][im['bufferView']]
    im['bufferView'] = g.view(g.b[v.get('byteOffset', 0):][:v['byteLength']])
    j['meshes'] = meshes; base = nd[mi]; base['mesh'] = 0; base['name'] = meshes[0]['name']
    par = [x for x in nd if mi in x.get('children', [])]
    for m in range(1, len(meshes)):
        nd.append({'name': meshes[m]['name'], 'mesh': m, 'skin': base['skin']}); 
        if par: par[0]['children'].append(len(nd) - 1)
        else: j['scenes'][0]['nodes'].append(len(nd) - 1)
    for k in ('extras', 'extensionsUsed'): j.pop(k, None)
    j['accessors'] = g.ac; j['bufferViews'] = g.bv
    while len(g.out) % 4: g.out.append(0)
    j['buffers'] = [{'byteLength': len(g.out)}]
    js = json.dumps(j, ensure_ascii=False, separators=(',', ':')).encode()
    js += b' ' * (-len(js) % 4)
    b = struct.pack('<4sII', b'glTF', 2, 28 + len(js) + len(g.out)) + struct.pack('<I4s', len(js), b'JSON') + js + struct.pack('<I4s', len(g.out), b'BIN\0') + bytes(g.out)
    open(os.path.join(OUT, dst), 'wb').write(b); print(dst, len(b) // 1024, 'KB', [a['name'] for a in an])


build('05_生物动画/虚空幻影-迅_100068/虚空幻影-迅_第三人称主体_OMOD_body.glb', 'pg_god.glb',
      '100100 100101 100107 100504 100505 100507 100508 100510 100511 100512 100513 100514 100106'.split(), True)
build('05_生物动画/婆娑莲华0级_110151/' + [l.split('/')[-1] for l in subprocess.run(['git', '-C', REPO, '-c', 'core.quotepath=false', 'ls-tree', '--name-only', 'HEAD', 'miniw_assets/05_生物动画/婆娑莲华0级_110151/'], capture_output=True).stdout.decode().split('\n') if l.endswith('.glb')][0],
      'pg_lotus.glb', ['100100'], False)
