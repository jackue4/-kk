# Boss 的身子（2026-12-18 负责人：换成吕布）：资源库「01_主角动画皮肤/裂穹 吕布_140499」第三人称主体 → assets/sword_god/boss_body.glb + boss_body.png
# 只带用得到的：身子、头发、脸（一套表情）、披风、一条翎子（库里三条翎子是叠在一起的同一条带子，只留一条，颜色自己画）；
# 方天画戟不要（它用四柄名剑）、动画全不要（动作由 sg_rig.gd 现算）。网格按「站立待机」第 0 帧摆好再烘进去，骨头静止转角全部归零、名字换成 sg_rig 的。
# 两个面：0 = 身子（贴图图集：身子 512 + 头发 256 + 翎子渐变条），1 = 甲上的紫晶（sg_rig 里当「战纹」，跟着手里的剑变色发亮）。
# 坐标：脚底原点、脸朝 -Z、+X 是它拿剑的手，身子（不算翎子）总高 2.1。python -X utf8 build_body.py [--view 出图.jpg]
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np, glbin
from mk import Part,merge,write_glb
from PIL import Image
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/sword_god/')
SRC='01_主角动画皮肤/裂穹 吕布_140499/裂穹 吕布_第三人称主体_PREFAB_body.glb'
KEEP={'body_base','body_hair','face','body_Colak','body_toushi'}      # face1~3 是别的表情；tx_* 是叠在 body_toushi 上的同一条翎子
LIFT=4.0                                                               # 翎子后半截每节往上抬几度：原样拖到地上，蹲马步、低空飞会插进地里
g=glbin.Glb(glbin.fetch(SRC))

# ---------- 摆到待机第 0 帧 ----------
def trs(x): return [np.array(x.get('translation',[0,0,0]),float),np.array(x.get('rotation',[0,0,0,1]),float),np.array(x.get('scale',[1,1,1]),float)]
L=[trs(x) for x in g.N]
an=g.j['animations'][0]
for c in an['channels']:
    s=an['samplers'][c['sampler']]; L[c['target']['node']][{'translation':0,'rotation':1,'scale':2}[c['target']['path']]]=np.array(g.acc(s['output'])[0],float)
G=[None]*len(g.N)
def glob(i):
    if G[i] is None:
        t,r,s=L[i]; m=np.eye(4); m[:3,:3]=glbin.qm(r)*s; m[:3,3]=t; G[i]=glob(g.par[i])@m if i in g.par else m
    return G[i]
for i in range(len(g.N)): glob(i)
# 主骨架（第一棵树）：骨头的位置和父子都看它；蒙皮挂在「仿射V_骨头名」辅助节点上，按名字对回来
main={}; mpar={}
def walk(i,p):
    n=g.N[i]['name']
    if n not in main: main[n]=i; mpar[n]=p
    for c in g.N[i].get('children',[]): walk(c,n)
walk([i for i in range(len(g.N)) if i not in g.par][0],None)
P={n:G[i][:3,3].copy() for n,i in main.items()}

# ---------- 骨头对照 ----------
side=('L','R') if P['Bip01 L Hand'][0]>0 else ('R','L')               # 库里标 L 的那边是 +X = 它拿剑的手
MAP=[('hips','Bip01 Pelvis',None),('spine','Bip01 Spine','hips'),('chest','Bip01 Spine1','spine'),('neck','Neck','chest'),('head','Head','neck')]
for s,o in(('R',side[0]),('L',side[1])):
    MAP+=[('clav'+s,'Bip01 %s Clavicle'%o,'chest'),('uarm'+s,'Bip01 %s UpperArm'%o,'clav'+s),('farm'+s,'Bip01 %s Forearm'%o,'uarm'+s),('hand'+s,'Bip01 %s Hand'%o,'farm'+s),
          ('thigh'+s,'Bip01 %s Thigh'%o,'hips'),('shin'+s,'Bip01 %s Calf'%o,'thigh'+s),('foot'+s,'Bip01 %s Foot'%o,'shin'+s)]
def chain(nm,par,src):
    for i,b in enumerate(src): MAP.append(('%s_%d'%(nm,i),b,par if i==0 else '%s_%d'%(nm,i-1)))
def lr(a,b,probe):                                                     # 哪一串在 +X：那串叫 R
    return (a,b) if P[probe%a][0]>P[probe%b][0] else (b,a)
chain('cape','chest',['Colak%02d'%i for i in range(1,8)])
r_,l_=lr('R','L','Colak_%s03'); chain('capeR','spine',['Colak_%s%02d'%(r_,i) for i in range(1,6)]); chain('capeL','spine',['Colak_%s%02d'%(l_,i) for i in range(1,6)])
for nm,src in(('skirtB','Skirt_B'),('skirtF','Skirt_F')): chain(nm,'hips',['%s%02d'%(src,i) for i in range(1,5)])
r_,l_=lr('R','L','Skirt_%s02'); chain('skirtR','hips',['Skirt_%s%02d'%(r_,i) for i in range(1,5)]); chain('skirtL','hips',['Skirt_%s%02d'%(l_,i) for i in range(1,5)])
r_,l_=lr('M_R','M_L','Skirt_%s02'); chain('skirtMR','hips',['Skirt_%s%02d'%(r_,i) for i in range(1,5)]); chain('skirtML','hips',['Skirt_%s%02d'%(l_,i) for i in range(1,5)])
r_,l_=lr('R','L','Ribbon_%s03'); chain('ribbonR','hips',['Ribbon_%s%02d'%(r_,i) for i in range(1,7)]); chain('ribbonL','hips',['Ribbon_%s%02d'%(l_,i) for i in range(1,7)])
chain('hairB','head',['Hair_B%02d'%i for i in range(1,8)]); chain('hairC','hairB_3',['Hair_B%02d'%i for i in range(9,12)]); chain('hairD','hairB_3',['Hair_B%02d'%i for i in range(13,16)])
r_,l_=lr('R','L','Hair_%s05'); PL={'plumeR':'Hair_%s'%r_,'plumeL':'Hair_%s'%l_}
for nm,src in PL.items(): chain(nm,'head',['%s%02d'%(src,i) for i in range(1,14)])
src_of={b:a for a,b,_ in MAP}
def ours(n):                                                           # 库里的骨头 → 我们的：没对上的找最近的、对上了的祖先
    while n is not None and n not in src_of: n=mpar.get(n)
    return src_of[n] if n else 'hips'

# ---------- 翎子后半截往上抬 ----------
def rz(axis,deg):
    a=np.radians(deg); x,y,z=axis/np.linalg.norm(axis); c,s=np.cos(a),np.sin(a); C=1-c
    return np.array([[c+x*x*C,x*y*C-z*s,x*z*C+y*s],[y*x*C+z*s,c+y*y*C,y*z*C-x*s],[z*x*C-y*s,z*y*C+x*s,c+z*z*C]])
bend={}                                                                 # 我们的翎子骨头 → (旋转, 原来的根, 新的根)
for nm,src in PL.items():
    J=[P['%s%02d'%(src,i)] for i in range(1,15)]                       # 13 节 + 末端
    hi=int(np.argmax([p[1] for p in J]))                               # 最高点之后的往上抬
    Q=[J[0]]; R=np.eye(3)
    for b in range(13):
        if b>hi: R=rz(np.array([1.0,0,0]),-LIFT)@R
        bend['%s_%d'%(nm,b)]=(R.copy(),J[b],Q[b]); Q.append(Q[b]+R@(J[b+1]-J[b]))
    for b in range(13): P['%s%02d'%(src,b+1)]=Q[b]

# ---------- 网格 ----------
def skinned(p):
    sk=g.j['skins'][p['skin']]; js=sk['joints']; ib=g.acc(sk['inverseBindMatrices']).reshape(-1,4,4).transpose(0,2,1)
    S=np.array([G[j]@ib[k] for k,j in enumerate(js)]); V=np.c_[p['V'],np.ones(len(p['V']))]; o=np.zeros((len(V),4)); on=np.zeros((len(V),3))
    for k in range(4):
        w=p['W'][:,k][:,None]; M=S[p['J'][:,k]]; o+=w*np.einsum('nij,nj->ni',M,V); on+=w*np.einsum('nij,nj->ni',M[:,:3,:3],p['N'])
    names=[g.N[j]['name'].replace('仿射V_','').replace('仿射S_','').replace('仿射TUR_','') for j in js]
    return o[:,:3],on,names
ATLAS=(1024,512)
def uvmap(p,nm):
    uv=p['UV'].copy()
    if p['tex']==1: uv[:,0]*=0.5                                          # 身子贴图：左半
    elif p['tex']==2: uv=np.c_[0.5+uv[:,0]*0.25,uv[:,1]*0.5]               # 头发贴图：右上角
    return uv
body=[]; rune=[]; solid=[]                                             # solid：量身高用（不算翎子）
for p in g.prims():
    nm=g.N[p['node']]['name']
    if nm not in KEEP: continue
    V,N,names=skinned(p); F=p['F']; used=np.unique(F); ix=-np.ones(len(V),int); ix[used]=np.arange(len(used)); F=ix[F]
    V,N=V[used],N[used]; Jn=p['J'][used]; Wn=p['W'][used]
    W=[]; s_=np.zeros(len(V))
    for v in range(len(V)):
        w={}
        for k in range(4):
            if Wn[v,k]>1e-3: q=ours(names[Jn[v,k]]); w[q]=w.get(q,0)+float(Wn[v,k])
        W.append(w)
    if nm=='body_toushi':                                                  # 翎子：后半截往上抬 + 沿长度画渐变
        for v in range(len(V)):
            o=np.zeros(3); on=np.zeros(3); t=sum(W[v].values()); s=0.0
            for q,w in W[v].items():
                if q in bend: R,a,b=bend[q]; o+=w*(R@(V[v]-a)+b); on+=w*(R@N[v]); s+=w*int(q.split('_')[1])/12.0
                else: o+=w*V[v]; on+=w*N[v]
            V[v]=o/t; N[v]=on/t; s_[v]=s/t
        uv=np.c_[np.full(len(V),0.875),np.clip(s_,0.002,0.998)]
    else: uv=uvmap(p,nm)[used]
    q=Part(V,F,np.ones((len(V),4)),uv,W,N/np.maximum(np.linalg.norm(N,axis=1,keepdims=True),1e-9))
    (rune if p['mat']['name']=='body_base_crystal' else body).append(q)
    if nm!='body_toushi': solid.append(q)
B=merge(body); Rn=merge(rune)
# 归一：身子（不算翎子）2.1 高、脚底在 0、胯在原点正上方
y0=min(q.V[:,1].min() for q in solid); top=max(q.V[:,1].max() for q in solid); K=2.1/(top-y0)
off=np.array([0.0,-y0*K,0.0]); off[2]=-P['Bip01 Pelvis'][2]*K
for q in(B,Rn): q.V=q.V*K+off
Rn.V=Rn.V+Rn.N*0.003                                                   # 晶片浮出来一点，不和甲抢深度
idx={a:i for i,(a,_,_) in enumerate(MAP)}; bones=[(a,idx[p] if p else -1,tuple(P[b]*K+off)) for a,b,p in MAP]

# ---------- 贴图图集 ----------
A=Image.new('RGB',ATLAS,(40,30,60))
A.paste(g.image(1).convert('RGB').resize((512,512)),(0,0)); A.paste(g.image(2).convert('RGB').resize((256,256)),(512,0))
# 翎子：根部银白 → 中段紫 → 深紫 → 尖上又亮回银白（雉鸡翎的根和梢浅、中间深）
st=np.array([0.0,0.22,0.5,0.78,1.0]); cs=np.array([[0.95,0.93,1.0],[0.80,0.66,1.0],[0.46,0.22,0.88],[0.66,0.44,1.0],[0.97,0.95,1.0]])
col=np.stack([np.interp(np.linspace(0,1,512),st,cs[:,k]) for k in range(3)],-1)
A.paste(Image.fromarray((np.repeat(col[:,None,:],224,1)*255).astype(np.uint8)),(784,0))
A.save(OUT+'boss_body.png',optimize=True)
write_glb(OUT+'boss_body.glb',bones,[('body',B,1),('rune',Rn,1)])
print('面',len(B.F),len(Rn.F),'顶点',len(B.V)+len(Rn.V),'骨头',len(bones),os.path.getsize(OUT+'boss_body.glb')//1024,'KB','K',round(K,4))
for k in('hips','spine','chest','neck','head','clavR','uarmR','farmR','handR','thighR','shinR','footR','plumeR_0','plumeR_12'): print(k,np.round(dict((a,c) for a,_,c in bones)[k],3))
if '--view' in sys.argv:
    from rast import render
    t=np.asarray(Image.open(OUT+'boss_body.png').convert('RGB')); M=[(B.V,B.F,(B.UV,t,(1,1,1)),B.N),(Rn.V,Rn.F,(Rn.UV,t,(1.3,1.1,1.5)),Rn.N)]
    ims=[render(M,e,(0,1.3,0.6),(800,900),190) for e in((0,1.4,-5),(5,1.6,0.6),(-3,2.0,4))]; I=Image.new('RGB',(2400,900)); [I.paste(m,(800*i,0)) for i,m in enumerate(ims)]; I.save(sys.argv[sys.argv.index('--view')+1],quality=90)
