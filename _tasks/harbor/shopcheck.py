"""Run after both --hb-meshes exports to catch changes to grade and RNG consumption."""
import sys
from elevation import GAME
from center import Atlas
from gardens import elevation
from districts import load_meshes
from pathlib import Path
import numpy as np
def thresholds(s,folder,tier="pc"):
    m=load_meshes(folder/f"blocks_{tier}.hbx")
    entries=[]; signs=set();huts=set()
    for name,(p,n,uv,k,c,ix) in m.items():
        if not name.startswith('ext.') or 'House' not in name:continue
        cols=np.arange(0,len(p)-3,4)
        dy=p[cols+2,1]-p[cols+1,1]
        span=np.linalg.norm(p[cols,::2]-p[cols+1,::2],axis=1)
        select=(k[cols,0]==5.)&(abs(dy-.22)<.004)&(span>2.6)
        labels=(k[cols,0]==100.)&(dy>.792)&(dy<1.211)
        for j in cols[labels]:
            sig=tuple(np.rint(np.r_[p[j],p[j+2],uv[j],k[j,1]]*1000.).astype(int))
            signs.add(sig)
        for j in cols[np.where((abs(dy-2.5)<.002)&(abs(span-3.2)<.003),True,False)]:
            huts.add(tuple(np.round(p[j],3)))
        for j in cols[select]:
            a=p[j];b=p[j+1]
            surface=np.linspace(a,b,7)
            edge=[q[1]-elevation(s.elev,q[::2])-.06 for q in surface]
            entries.append(np.r_[surface[3,::2],edge])
    arr=np.array(entries)
    assert len(arr)>495,len(arr)
    print(tier,len(arr),'storefronts / relative base vs paving, corners/mid/peak',
          [np.round(np.quantile(a,[0,.5,.95,.99,1]),3).tolist() for a in (arr[:,[2,-1]],arr[:,5],arr[:,2:].max(1))])
    assert arr[:,2:].max()<.025 and arr[:,2:].min()>-.145
    print('sampled labels',len(signs),'unique direct prints',len(set(p[-1] for p in signs if p[-1]>0)),'service hut long edges',len(huts))
    return arr,signs,huts

def check(folder):
    s=Atlas()
    a,x,p=thresholds(s,folder)
    b,y,q=thresholds(s,folder,'lite')
    print('different signs',len(x-y),len(y-x),'different hut edges',len(p-q),len(q-p))
    assert len(x)==len(y)==len(a) and x==y
    assert len(p)>0 and p==q
    assert np.allclose(a,b)
if __name__=="__main__":check(Path(sys.argv[1]) if len(sys.argv)>1 else GAME/'_shots')
