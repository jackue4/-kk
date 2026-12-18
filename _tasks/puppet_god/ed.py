"""小改工具：ed.edit(文件, [(旧, 新), ...])，旧文找不到就报错"""
def edit(p,rs):
    t=open(p,encoding='utf-8').read()
    for a,b in rs:
        assert t.count(a)>=1,(p,a[:90]); t=t.replace(a,b)
    open(p,'w',encoding='utf-8',newline='\n').write(t)
S='scripts/puppet_god/'
