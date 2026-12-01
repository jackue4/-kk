# 上古传承 经济节奏蒙特卡洛（审查 logic+econ 写的；复刻 inherit_store 的概率 / 保底 / 加持 / 融合 / 分解 / 合成）
# 用法: python -I _tasks/inherit/review_econ_sim.py   （纯 Python，不跑 Godot；收入按 sim.gd 的「一小时粗估」口径，15 杀/分）
import random, statistics, sys
ODDS=[45,30,16,7,2]; PITY_HI=20; PITY_TOP=80; SOFT=60; STEP=4.0
NT=[12,13,11,8,4]
SYN=[20,30,50,80,150]; DUP=[5,8,12,20,40]
TW=[1.0,0.2,0.04,0.008,0.0015]
def tier_dist(luck):
    w=[TW[t]*4*1.6**(luck*t) for t in range(5)]; s=sum(w); return [x/s for x in w]
def dist(boost,khi,ktop,first,extra):
    p=[0.0 if (boost and t==0) else float(ODDS[t]) for t in range(5)]; s=sum(p); p=[x*100/s for x in p]
    if ktop>=SOFT:
        t0=p[4]; t1=min(100,t0+STEP*(ktop-SOFT+1)); f=(100-t1)/(100-t0)
        for t in range(4): p[t]*=f
        p[4]=t1
    mn=0
    if ktop>=PITY_TOP: mn=4
    elif first: mn=3
    elif khi>=PITY_HI: mn=3
    mn=max(mn,extra)
    if mn>0:
        for t in range(mn): p[t]=0
        s=sum(p); p=[x*100/s for x in p]
    return p
def roll(p,r):
    x=r.random()*100; a=0
    for t in range(5):
        if p[t]<=0: continue
        a+=p[t]; last=t
        if x<a: return t
    return last
def run(r, draws_hr, guhun_hr, shard_hr_by_tier, rateup=0.0, hours_cap=300, use_synth=True, use_fuse=True, step_h=0.25):
    own={}  # (t,i)->[aw,spare]
    own[(4,0)]=[0,0]  # hualong = (4,0)
    pity=[0,0]; draws=0; mats=10.0; gh=1.0; sh=[0.0]*5
    h=0.0
    mats+=0  # starter: 80/20 => 10 draws
    nd_total=0
    def gain(t,i):
        k=(t,i)
        if k not in own: own[k]=[0,0]; return
        e=own[k]
        if e[0]<4: e[0]+=1
        else: e[1]+=1
    while h<hours_cap:
        # draw as much as possible in batches of 10
        while mats>=1:
            n=int(min(10,mats)); mats-=n
            b=int(min(gh,n)); gh-=b
            got=False
            for j in range(n):
                boosted=j<b
                ten= 2 if (n>=10 and j==n-1 and not got) else 0
                p=dist(boosted,pity[0]+1,pity[1]+1,draws==0,ten)
                t=roll(p,r)
                if t==4 and rateup>0 and own[(4,0)][0]<4 and r.random()<rateup: i=0
                else: i=r.randrange(NT[t])
                gain(t,i)
                pity[1]=0 if t>=4 else pity[1]+1
                pity[0]=0 if t>=3 else pity[0]+1
                draws+=1; got=got or t>=2
            nd_total+=n
        # forge
        if use_fuse:
            for t in range(4):
                while True:
                    tot=sum(e[1] for k,e in own.items() if k[0]==t)
                    if tot<5: break
                    need=5
                    for k,e in own.items():
                        if k[0]==t and need>0:
                            u=min(e[1],need); e[1]-=u; need-=u
                    i=r.randrange(NT[t+1])
                    if t+1==4 and rateup>0 and own[(4,0)][0]<4 and r.random()<rateup: i=0
                    gain(t+1,i)
        # decompose non-hualong 神 spares; hualong spares too after done
        for k,e in own.items():
            if k[0]==4 and e[1]>0:
                sh[4]+=DUP[4]*e[1]; e[1]=0
        if use_synth:
            while own[(4,0)][0]<4 and sh[4]>=SYN[4]:
                sh[4]-=SYN[4]; gain(4,0)
        if own[(4,0)][0]>=4: return h, nd_total
        h+=step_h
        mats+=draws_hr*step_h; gh+=guhun_hr*step_h
        for t in range(5): sh[t]+=shard_hr_by_tier[t]*step_h
    return h, nd_total
def shards_by_tier(ri, dep=0.5):
    # per hour: mob 9 (luck ri+dep), elite 4.5 (ri+.5+dep), wander 1 (ri+.8+dep), lair 2 (ri+1.3+dep), AI .9 (ri+.9+dep)
    out=[0]*5
    for n,l in [(9,ri+dep),(4.5,ri+.5+dep),(1,ri+.8+dep),(2,ri+1.3+dep),(.9,ri+.9+dep)]:
        d=tier_dist(l)
        for t in range(5): out[t]+=n*d[t]
    return out
SYN_ORIG=list(SYN)
def run_ms(r, draws_hr, guhun_hr, sh_hr, rateup=0.0, syn4=150, cap=200, step=0.25):
    SYN[4]=syn4
    own={(4,0):[0,0]}; pity=[0,0]; draws=0; mats=10.0; gh=1.0; sh=[0.0]*5; h=0.0; ms={}
    def gain(t,i):
        k=(t,i)
        if k not in own: own[k]=[0,0]; return
        e=own[k]
        if e[0]<4: e[0]+=1
        else: e[1]+=1
    while h<cap:
        while mats>=1:
            n=int(min(10,mats)); mats-=n; b=int(min(gh,n)); gh-=b; got=False
            for j in range(n):
                ten=2 if (n>=10 and j==n-1 and not got) else 0
                t=roll(dist(j<b,pity[0]+1,pity[1]+1,draws==0,ten),r)
                i=0 if (t==4 and rateup>0 and own[(4,0)][0]<4 and r.random()<rateup) else r.randrange(NT[t])
                gain(t,i); pity[1]=0 if t>=4 else pity[1]+1; pity[0]=0 if t>=3 else pity[0]+1; draws+=1; got=got or t>=2
        for t in range(4):
            while sum(e[1] for k,e in own.items() if k[0]==t)>=5:
                need=5
                for k,e in own.items():
                    if k[0]==t and need>0:
                        u=min(e[1],need); e[1]-=u; need-=u
                i=0 if (t+1==4 and rateup>0 and own[(4,0)][0]<4 and r.random()<rateup) else r.randrange(NT[t+1])
                gain(t+1,i)
        for k,e in own.items():
            if k[0]==4 and e[1]>0: sh[4]+=DUP[4]*e[1]; e[1]=0
        while own[(4,0)][0]<4 and sh[4]>=SYN[4]: sh[4]-=SYN[4]; gain(4,0)
        a=own[(4,0)][0]
        for m in range(1,a+1): ms.setdefault(m,h)
        if a>=4: break
        h+=step; mats+=draws_hr*step; gh+=guhun_hr*step
        for t in range(5): sh[t]+=sh_hr[t]*step
    SYN[4]=SYN_ORIG[4]
    return ms
r=random.Random(7)
def show(label,dh,gh,shk,ru,syn4,ri=3):
    sh=[x*shk*(dh/22) for x in shards_by_tier(ri)]
    rs=[run_ms(r,dh,gh,sh,ru,syn4) for _ in range(400)]
    out=[]
    for m in range(1,5):
        v=sorted(x.get(m,200) for x in rs); out.append(f"aw{m} {v[200]:.1f}h(p90 {v[360]:.1f})")
    print(f"{label:34s}", "  ".join(out))
show("current, bot pace 22/h",22,2.3,1,0,150)
show("current, real pace 15/h",15,1.6,1,0,150)
show("rate-up 50%",15,1.6,1,0.5,150)
show("rate-up 50% + 神synth 100 + shards x2",15,1.6,2,0.5,100)
show("no rate-up, 神synth 100 + shards x2",15,1.6,2,0,100)
show("no rate-up, 神synth 80 + shards x3",15,1.6,3,0,80)
