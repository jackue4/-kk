import json
from pathlib import Path
p=Path(__file__).parent
d=json.loads((p/'diagram.json').read_text(encoding='utf-8-sig'))
dx,dy=-400,-3400
for n in d['nodes']:
    n['x']+=dx
    n['y']+=dy
    if n['type']=='connector':
        c=n['connector']
        for end in ['start','end']:
            if 'position' in c[end]:
                c[end]['position']['x']+=dx
                c[end]['position']['y']+=dy
(p/'upload.json').write_text(json.dumps(d,ensure_ascii=False,indent=2),encoding='utf-8')
print(json.dumps({'nodes':len(d['nodes']),'bounds':[min(n['x'] for n in d['nodes']),min(n['y'] for n in d['nodes']),max(n['x']+n['width'] for n in d['nodes']),max(n['y']+n['height'] for n in d['nodes'])]}))
