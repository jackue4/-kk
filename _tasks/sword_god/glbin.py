# 读资源库里的 GLB（只读）：网格、蒙皮、贴图。--只给本目录的烘焙脚本用
import json,struct,io,subprocess,os
import numpy as np
REPO='H:/游戏资源'
def fetch(rel):
    """miniw_assets 里的相对路径 → 字节（工作区没有就从本机 LFS 缓存取，不联网、不动资源库）"""
    p=REPO+'/miniw_assets/'+rel
    if os.path.exists(p):
        b=open(p,'rb').read()
        if b[:4]==b'glTF': return b
    t=subprocess.run(['git','-C',REPO,'show','HEAD:miniw_assets/'+rel],capture_output=True,check=True).stdout.decode()
    o=[l for l in t.split('\n') if l.startswith('oid')][0].split(':')[1].strip()
    return open('%s/.git/lfs/objects/%s/%s/%s'%(REPO,o[:2],o[2:4],o),'rb').read()
def qm(q):
    X,Y,Z,W=q; return np.array([[1-2*(Y*Y+Z*Z),2*(X*Y-Z*W),2*(X*Z+Y*W)],[2*(X*Y+Z*W),1-2*(X*X+Z*Z),2*(Y*Z-X*W)],[2*(X*Z-Y*W),2*(Y*Z+X*W),1-2*(X*X+Y*Y)]])
class Glb:
    def __init__(s,b):
        n=struct.unpack('<I',b[12:16])[0]; s.j=json.loads(b[20:20+n]); s.b=b[20+n+8:]; s.N=s.j['nodes']; s.par={c:i for i,x in enumerate(s.N) for c in x.get('children',[])}
    def acc(s,i):
        a=s.j['accessors'][i]; v=s.j['bufferViews'][a['bufferView']]; o=v.get('byteOffset',0)+a.get('byteOffset',0)
        t={5126:'f4',5123:'u2',5121:'u1',5125:'u4'}[a['componentType']]; k={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}[a['type']]; z=np.dtype(t).itemsize*k; st=v.get('byteStride') or z
        r=np.stack([np.frombuffer(s.b,t,k,o+q*st) for q in range(a['count'])]) if st!=z else np.frombuffer(s.b,t,a['count']*k,o).reshape(-1,k)
        r=r.astype(np.float64) if t!='u4' else r.copy()
        if a.get('normalized'): r=r/{'u1':255.,'u2':65535.}[t]
        return r
    def M(s,i):
        x=s.N[i]; m=np.eye(4)
        if 'matrix' in x: m=np.array(x['matrix']).reshape(4,4).T
        else: m[:3,:3]=qm(x.get('rotation',[0,0,0,1]))*np.array(x.get('scale',[1,1,1])); m[:3,3]=x.get('translation',[0,0,0])
        return s.M(s.par[i])@m if i in s.par else m
    def image(s,i):
        from PIL import Image
        v=s.j['bufferViews'][s.j['images'][i]['bufferView']]; o=v.get('byteOffset',0); return Image.open(io.BytesIO(s.b[o:o+v['byteLength']]))
    def prims(s):
        for ni,x in enumerate(s.N):
            if 'mesh' not in x: continue
            for p in s.j['meshes'][x['mesh']]['primitives']:
                a=p['attributes']; m=s.j['materials'][p['material']]; t=m['pbrMetallicRoughness'].get('baseColorTexture')
                yield dict(node=ni,skin=x.get('skin'),V=s.acc(a['POSITION']),N=s.acc(a['NORMAL']),UV=s.acc(a['TEXCOORD_0']) if 'TEXCOORD_0' in a else None,J=s.acc(a['JOINTS_0']).astype(int) if 'JOINTS_0' in a else None,W=s.acc(a['WEIGHTS_0']) if 'WEIGHTS_0' in a else None,
                    F=s.acc(p['indices']).astype(int).reshape(-1,3),mat=m,tex=s.j['textures'][t['index']]['source'] if t else None)
    def skin(s,i):
        k=s.j['skins'][i]; return [s.N[q]['name'] for q in k['joints']],s.acc(k['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
