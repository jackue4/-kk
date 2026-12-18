"""估手机档每个机位的绘制和三角（按类），改距离 / 合批规则时先算再跑。"""
import sys; sys.path[:0]=["_tasks/city_machi"]
import life_mask,json,collections,numpy as np
h,B=life_mask.load(); P=h["protos"]; I=B("inst","<f4").reshape(-1,16); V={v[0]:v for v in json.load(open("_tasks/city_machi/views.json",encoding="utf-8"))}
K=dict(a.split("=") for a in sys.argv[1:] if "=" in a); kd=float(K.get("det",.32)); kp=float(K.get("plant",.45)); ka=float(K.get("all",.55)); merge=int(K.get("merge",0)); cellm=K.get("cell","")
nodes={}
for k,o,n,v0,v1,sh,c,cell in h["groups"]:
    if c=="tree0" or (c=="via" and v1!=0): continue
    f={"det":kd,"plant":kp}.get(c,ka); v0=0 if c in("tree1","viafar") else v0*f; v1*=f; p=I[o:o+n][:,[3,11]]; solo=c in("roof","inner") or (not merge and c in("prop","det"))
    for s in P[k]:
        key=(k,s[0],o) if solo else (c,cell,int(v0),int(v1),s[0]); q=nodes.setdefault(key,[c,v0,v1,0,[],0]); q[3]+=s[2]*n; q[4].append(p); q[5]+=s[1]*n
print("节点",len(nodes),"合并后顶点",sum(q[5] for q in nodes.values()))
st=collections.Counter()
for nm in ("hill1","shops0","cross","lane1","air_n"):
    v=V[nm]; e=np.array(v[1:3],float); d=np.array(v[4:6],float)-e; d/=np.hypot(*d); C=collections.defaultdict(lambda:[0,0])
    for q in nodes.values():
        p=np.concatenate(q[4]); c=(p.min(0)+p.max(0))/2; r=np.hypot(*(p.max(0)-p.min(0)))/2+4; D=np.hypot(*(c-e))
        if D<q[1] or (q[2]>0 and D>q[2]): continue
        w=c-e; x=w@d; y=abs(w@np.array([-d[1],d[0]]))
        if x<-r or y>x*1.08+r*1.5: continue
        C[q[0]][0]+=1; C[q[0]][1]+=q[3]
    print(nm,"合计",sum(a for a,_ in C.values()),sum(b for _,b in C.values()),dict(C))
