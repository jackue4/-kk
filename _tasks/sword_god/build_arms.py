# 四柄名剑 + 五种插满城的神剑：全部取自资源库 03_道具 的现成剑 → assets/sword_god/swords.glb + swords.png（一张 512 图集）
# 名剑：握把中心在原点、剑尖 +Y、刃朝 ±X；神剑：总高 1、剑尖朝下在 y=0；giant = 万剑合成的那柄（剑身由着色器铺满小剑，底子沿用程序网格）。
# 图集 alpha = 发光程度（40/255 起算：再低会被导入时的边缘处理改色）。python -X utf8 build_arms.py [--view 图]
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
import numpy as np, glbin, subprocess
from mk import Part,merge,write_glb_multi
from build_swords import god
from PIL import Image
OUT=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../assets/sword_god/')
LS=subprocess.run(['git','-C',glbin.REPO,'-c','core.quotepath=false','ls-tree','-r','--name-only','HEAD','--','miniw_assets/03_道具'],capture_output=True).stdout.decode().split('\n')
def load(i):
    g=glbin.Glb(glbin.fetch([l for l in LS if '_%d/'%i in l and l.endswith('.glb') and '第一人称' not in l][0].replace('miniw_assets/',''))); V=[];N=[];U=[];F=[];o=0
    for p in g.prims():
        M=g.M(p['node']) if p['skin'] is None else np.eye(4); v=p['V']@M[:3,:3].T+M[:3,3]; n=p['N']@M[:3,:3].T
        if i==11777: v=np.stack([v[:,0],-v[:,2],v[:,1]],1); n=np.stack([n[:,0],-n[:,2],n[:,1]],1)
        else: v=np.stack([v[:,2],v[:,1],-v[:,0]],1); n=np.stack([n[:,2],n[:,1],-n[:,0]],1)
        V.append(v);N.append(n);U.append(p['UV']);F.append(p['F']+o);o+=len(v)
    V=np.concatenate(V);N=np.concatenate(N);N/=np.linalg.norm(N,axis=1,keepdims=True)+1e-9; U=np.concatenate(U);F=np.concatenate(F)
    c=(V.min(0)+V.max(0))/2; V=(V-[c[0],V[:,1].min(),c[2]])/np.ptp(V[:,1])      # 总高 1，柄底在 0
    t=np.asarray(g.image(0).convert('RGB').resize((256,256) if i==11777 else (128,128),Image.LANCZOS)).astype(float)/255
    return V,N,U,F,t
CELL=[(0,0,256)]+[(256+128*(k%2),128*(k//2),128) for k in range(4)]+[(128*(k%4),256,128) for k in range(4)]+[(128*k,384,128) for k in range(4)]
ATL=np.zeros((512,512,4)); ATL[...,3]=40/255; cur=[0]
def st(a,b,x): x=np.clip((x-a)/(b-a),0,1); return x*x*(3-2*x)
def lum(t): return t@np.array([.3,.59,.11])
def put(name,i,hc,L,wide,grade,tip_down=False,hx=1.):
    V,N,U,F,t=load(i); x,y,s=CELL[cur[0]]; cur[0]+=1; col,gl=grade(t); col=np.clip(col,0,1); gl=np.clip(gl,0,1)
    if col.shape[0]!=s: raise SystemExit(name)
    ATL[y:y+s,x:x+s,:3]=col; ATL[y:y+s,x:x+s,3]=(40+215*gl)/255
    assert U.min()>-.02 and U.max()<1.02,(name,U.min(),U.max())
    uv=(np.clip(U,.5/s,1-.5/s)*s+[x,y])/512
    k=np.where(V[:,1]>hc*1.75,wide,hx); V=np.stack([V[:,0]*k*L,(V[:,1]-hc)*L,V[:,2]*(1+.35*(k-1)).clip(.8,2)*L],1)
    if tip_down: V=np.stack([V[:,0],1-V[:,1],-V[:,2]],1); N=N*[1,-1,-1]
    p=Part(V,F,np.ones((len(V),4)),uv,None,N)
    fn=np.cross(V[F[:,1]]-V[F[:,0]],V[F[:,2]]-V[F[:,0]]); 
    if np.einsum('ij,ij->i',fn,N[F[:,0]]).mean()<0: p.flip()
    print(name,i,len(F),V.min(0).round(2),V.max(0).round(2)); return (name,p)
def g_thunder(t): v=np.clip((t[...,2]-t[...,1]-.22)/.3,0,1)*st(.45,.8,t[...,2]); w=st(.80,.95,lum(t))*(t.max(-1)-t.min(-1)<.16); return t*[1.,.92,1.08],np.maximum(v*.9,w*.5)
def g_moon(t): v=st(.35,.7,t[...,1])*np.clip((t[...,2]-t[...,0]-.2)/.3,0,1); return t*[.95,1.05,1.1],v*.75
def g_burial(t): v=st(.62,.88,t[...,0])*np.clip((t[...,0]-t[...,2]-.3)/.3,0,1); c=np.stack([t[...,0]*.95,t[...,1]*.30,t[...,2]*.55+.02],-1); d=(1-st(.3,.65,t[...,0]))[...,None]; return c*(1-d*.55),v*.8
def g_mount(t):
    n=t.shape[0]; yy,xx=np.mgrid[0:n,0:n]/n; r=np.random.RandomState(7); f=np.zeros((n,n))      # 岩纹里透金光：脊状噪声
    for o,a in((4,1.),(9,.45),(17,.2)):
        q=np.asarray(Image.fromarray((r.rand(o,o)*255).astype(np.uint8)).resize((n,n),Image.BICUBIC))/255.; f+=a*(q-.5)
    v=1-st(.0,.045,np.abs(f)); stone=(t.max(-1)-t.min(-1)<.16); v=v*stone; c=t*[.66,.52,.44]; return c*(1-v[...,None])+np.array([1.,.66,.16])*v[...,None],v
def g_steel(k=1.,tint=(1,1,1)): return lambda t:((lum(t)[...,None]*.72+t*.28)*k*np.array(tint),st(.80,.97,lum(t))*.55)
H=[put('thunder',11777,.18,2.80,1.3,g_thunder),put('mountain',12012,.16,3.10,1.85,g_mount,hx=1.1),put('moon',12005,.16,3.45,.62,g_moon,hx=.8),put('burial',11061,.19,2.85,1.0,g_burial)]
G=[put('god0',12003,0,1,.78,g_steel(1.02),True,.8),put('god1',12761,0,1,.55,g_steel(.95),True,.6),put('god2',12762,0,1,.9,g_steel(.95),True,.9),put('god3',12012,0,1,1.05,g_steel(1.),True),put('god4',11061,0,1,.95,g_steel(1.35),True)]
Image.fromarray((ATL*255).round().astype(np.uint8)).save(OUT+'swords.png',optimize=True)
write_glb_multi(OUT+'swords.glb',H+G+[('giant',god(0))]); print(os.path.getsize(OUT+'swords.glb')//1024,os.path.getsize(OUT+'swords.png')//1024,'KB')
if '--view' in sys.argv:
    from rast import render
    t=(ATL[...,:3]*255).astype(np.uint8); ims=[render([(p.V,p.F,(p.UV,t,(1,1,1)),p.N)],(1.,1.2,3.4),(0,1.15,0),(330,900),235) for n,p in H]+[render([(p.V*2.6,p.F,(p.UV,t,(1,1,1)),p.N)],(1.2,1.2,3.4),(0,1.3,0),(240,900),300) for n,p in G]
    I=Image.new('RGB',(sum(i.width for i in ims),900)); x=0
    for i in ims: I.paste(i,(x,0)); x+=i.width
    I.save(sys.argv[sys.argv.index('--view')+1],quality=90)
