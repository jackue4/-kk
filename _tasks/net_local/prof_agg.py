import re,sys,collections
L=open(sys.argv[1],encoding='utf-8',errors='replace').read().splitlines()
# 只取 enter 之后
i0=next(i for i,l in enumerate(L) if '"seg":"enter"' in l)
fr=[];cur=None;name=None
for l in L[i0:]:
    if l.startswith('FRAME:'): cur=[];fr.append(cur);continue
    if cur is None: continue
    m=re.match(r'^\d+:(res://\S+?)::(\d+)::(.*)$',l)
    if m: name=(m[1].replace('res://scripts/',''),m[3]);continue
    m=re.match(r'^\s+total: ([\d.e-]+)/.*self: ([\d.e-]+)/.*tcalls: (\d+)',l)
    if m and name: cur.append((name,float(m[1])*1000,float(m[2])*1000,int(m[3])));name=None
fr=[f for f in fr if len(f)>100][int(sys.argv[2]):]
n=len(fr);print('帧',n)
F=collections.Counter();S=collections.Counter();T=collections.Counter();C=collections.Counter()
for f in fr:
    for (p,fn),t,s,c in f: S[(p,fn)]+=s/n;T[(p,fn)]+=t/n;C[(p,fn)]+=c/n;F[p]+=s/n
print('合计 self %.2f'%sum(F.values()))
print('-- 文件 self');[print('%6.3f %s'%(v,k)) for k,v in F.most_common(45)]
print('-- 函数 self');[print('%6.3f tot %6.3f ×%6.1f %s %s'%(v,T[k],C[k],*k)) for k,v in S.most_common(60)]
