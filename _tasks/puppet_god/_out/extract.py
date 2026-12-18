import json,re,glob,os,sys
t=max(glob.glob(os.path.expanduser('~')+'/.claude/projects/*/3c09542f-9609-4f4f-a385-548ce97d9025.jsonl'),key=os.path.getmtime)
best=None
for line in open(t,encoding='utf-8'):
    if 'pg_boss.gd' not in line: continue
    try: d=json.loads(line)
    except Exception: continue
    c=(d.get('message') or {}).get('content')
    if not isinstance(c,list): continue
    for b in c:
        if b.get('type')=='tool_use' and 'cat > scripts/puppet_god/pg_boss.gd' in str(b.get('input',{}).get('command','')): best=b['input']['command']
assert best
for m in re.finditer(r"cat > (scripts/\S+) <<'EOF'\n(.*?)\nEOF\n",best,re.S):
    open(m[1],'w',encoding='utf-8',newline='\n').write(m[2]+'\n'); print(m[1],len(m[2]))
