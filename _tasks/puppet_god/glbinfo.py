import json,struct,sys
for f in sys.argv[1:]:
    d=open(f,'rb').read(); n=struct.unpack('<I',d[12:16])[0]; j=json.loads(d[20:20+n])
    print('==',f); 
    for a in j.get('animations',[]):
        mx=max(j['accessors'][s['input']]['max'][0] for s in a['samplers']); print('  anim',a['name'],round(mx,2))
    sk=j['skins'][0]['joints']; print('  bones',[j['nodes'][k].get('name') for k in sk])
    print('  verts',sum(j['accessors'][p['attributes']['POSITION']]['count'] for m in j['meshes'] for p in m['primitives']),'surf',sum(len(m['primitives']) for m in j['meshes']))
