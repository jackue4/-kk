"""Inspect a locally built PF-69 site with the PF-50 HUD and a new temporary browser profile.

Screenshots are optional so readback never affects the timing run. Does not publish anything.
"""
import argparse
import asyncio
import base64
import json
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import websockets
from web_art import GAME, CACHE

sys.path.insert(0,str(GAME/'_tasks/web_probe'))
import city_web_probe as probe

CHROME = Path(r'C:\Program Files\Google\Chrome\Application\chrome.exe')


def check_streams(data,site):
    """Check the actual browser requests and the live hill mesh count."""
    import struct
    meta=json.loads((site/'content_manifest.json').read_bytes())['packs']['map_shibuya']
    streams={Path(x['path']).name:x for x in meta['files'] if x['path'].startswith('data/hb_')}
    for name,spec in streams.items():
        if spec['load']!='required' or data['requests'].get(name)!=200:
            data['errors'].append('Unprepared archive '+name)
    binfile=site/'content/map_shibuya'/meta['version']/'data/hb_rim.bin'
    raw=binfile.read_bytes()
    head=json.loads(raw[8:8+struct.unpack_from('<I',raw,4)[0]])
    expected=len(head['branches'])
    actual=data['segs']['ready'].get('rim',0)
    if not expected or actual!=expected:
        data['errors'].append('Horizon batches %s / %s'%(actual,expected))


def check_excursions(data,site):
    """Verify the actual display placard draw on five consumer views and
    the platform, not merely a shader being linked or a resource being present."""
    import struct, hashlib
    pack=json.loads((site/'content_manifest.json').read_bytes())['packs']['map_shibuya']
    spec=next(x for x in pack['files'] if x['path']=='data/hb_platform.bin')
    raw=next(f.read_bytes() for f in (site/'content/map_shibuya').glob('*/data/hb_platform.bin')
             if f.stat().st_size==spec['bytes'] and hashlib.sha256(f.read_bytes()).hexdigest()==spec['sha256'])
    assert raw[:4]==b'MCH1'
    head=json.loads(raw[8:8+struct.unpack_from('<I',raw,4)[0]])
    records={r[0]:r for r in head['platforms']+head['excursions']}
    checks={'rail':['stop0'],'citrus':['atrium','leaf_atrium'],'skywalk':['sky','leaf_sky'],
            'windclock':['gate'],'quay':['wharf'],'vessel':['wharf']}
    batches=data['batches']
    submitted=data.setdefault('public_art',{})
    for name,groups in checks.items():
        for group in groups:
            tiers=records[group][6:8]
            tex='m_leaf' if group.startswith('leaf_') else 'm_route_art'
            found=[n for sid,mode,n,count in batches['segments'].get(name,[])
                   if mode==4 and n in tiers and count==1
                   and tex in batches['programs'].get(str(sid),'').split()]
            if not found:data['errors'].append('Missing public art '+name+' '+group)
            else:submitted.setdefault(name,{})[group]=max(found)//3


def check_meadows(data,site):
    """Match the two garden labels and the flower instances to the exported mesh.
    The texture name on its own also belongs to the older dunes and island trees.
    """
    import hashlib, struct
    pack=json.loads((site/'content_manifest.json').read_bytes())['packs']['map_shibuya']
    spec=next(x for x in pack['files'] if x['path']=='data/hb_hama.bin')
    raw=next(f.read_bytes() for f in (site/'content/map_shibuya').glob('*/data/hb_hama.bin')
             if f.stat().st_size==spec['bytes'] and hashlib.sha256(f.read_bytes()).hexdigest()==spec['sha256'])
    assert raw[:4]==b'MCH1'
    start=8+struct.unpack_from('<I',raw,4)[0]
    head=json.loads(raw[8:start])
    sizes={name:n//64 for name,_,_,n in head['blocks']}
    batches=data['batches']
    for name in ('ruri','ayame'):
        zone=head['meadow'][name]
        lod,keys,count=zone['flowers']
        counts=[sizes[k] for k in keys]
        assert sum(counts)==count
        art=data.setdefault('public_art',{}).setdefault(name,{})
        for sid,mode,n,k in batches['segments'].get(name,[]):
            if mode!=4:continue
            program=batches['programs'].get(str(sid),'').split()
            if n in zone['display'] and k==1 and 'm_meadow_ink' in program:
                art['signs']=n//3
            if n in lod[:2] and k in counts and 'm_leaf' in program:
                art['flowers']=art.get('flowers',0)+k
        if not art.get('signs') or not art.get('flowers'):
            data['errors'].append('Missing garden '+name+' '+str(art))


def check_bay_meshes(data,site):
    """R-53. Match GL draws to the actual exported cells in the view.
    The old single total counted offscreen triangles from much larger cells.
    Project the two known routes in exhibit.gd onto land, markings, facades
    and shopfronts. Matching is by independent shader, index count and mode.
    """
    from collections import Counter
    import hashlib, struct
    manifest=json.loads((site/'content_manifest.json').read_bytes())['packs']['map_shibuya']
    entry=next(row for row in manifest['files'] if row['path']=='data/hb_city.bin')
    files=[file for file in (site/'content/map_shibuya').glob('*/data/hb_city.bin')
           if file.stat().st_size==entry['bytes'] and hashlib.sha256(file.read_bytes()).hexdigest()==entry['sha256']]
    assert files,'No matching bay mesh in exported site'
    with files[0].open('rb') as f:
        magic,n=struct.unpack('<4sI',f.read(8))
        assert magic==b'MCH1'
        groups=json.loads(f.read(n))['groups']
    samples={
        'heart':{'land':[(1056,1632),(864,1632),(864,1440)],'paint':[(967,1495),(967,1672)],
                 'base':[(1052,1527),(872,1523)],'mid':[(994,1509),(989,1610)]},
        'slope':{'land':[(672,1440),(480,1440),(480,1288)],'paint':[(613,1358)],
                 'base':[(722,1392),(557,1390)],'mid':[(675,1411),(568,1345)]}}
    actual=data['batches']
    for region,tiers in samples.items():
        batches=actual['segments'].get(region,[])
        counts={'m_lanes':Counter(),'m_bays':Counter()}
        for sid,mode,size,instances in batches:
            if mode!=4 or instances>1:continue
            for token in counts:
                if token in actual['programs'].get(str(sid),'').split():
                    counts[token][size]+=1
        data.setdefault('bay_geometry',{})[region]=sum(n*m//3 for c in counts.values() for n,m in c.items())
        checked=data.setdefault('bay_checks',{})[region]={}
        for tier,points in tiers.items():
            shader='m_lanes' if tier in ('land','paint') else 'm_bays'
            rows=[g for g in groups if g[1]==tier]
            checked[tier]=[]
            for x,z in points:
                def gap(g):
                    return ((g[2][0]+g[3][0])*.5-x)**2+((g[2][2]+g[3][2])*.5-z)**2
                group=min(rows,key=gap)
                name,_,lo,hi,faces=group
                assert lo[0]<=x<=hi[0] and lo[2]<=z<=hi[2] and name not in checked[tier]
                if counts[shader][3*faces]<=0:
                    data['errors'].append(f'Bay cell not submitted {region} {tier} {name} ({faces})')
                    continue
                counts[shader][3*faces]-=1
                checked[tier].append(name)


def water_fraction(image):
    """Detect sea in place of the city at two known cameras, even on a clean GL log."""
    patch=image.crop((0,round(.44*image.height),image.width,image.height)).convert('RGB').resize((120,48))
    return sum(1 for y in range(48) for x in range(120)
               for r,g,b in [patch.getpixel((x,y))]
               if b>95 and b-r>68 and b-g>27 and g-r>24)/(120*48.)


def hill_gap(image):
    """The two hillsides either side of the shrine are opaque, even while flying."""
    width,height=image.size
    crop=image.crop((round(.11*width),round(.82*height),round(.51*width),height))
    pixels=crop.convert('RGB').resize((128,48))
    return sum(1 for y in range(48) for x in range(128)
               for r,g,b in [pixels.getpixel((x,y))]
               if b>226 and b-r>70 and g-r>36)/(128*48.)


def check_hill(data, image, key):
    portion=hill_gap(image)
    data.setdefault('hill_gap',{})[key]=round(portion,5)
    if portion>.006:
        data['errors'].append('Sky through Sakuragaoka '+key)


async def verify(a, url, profile, folder):
    command=[a.browser,'--headless=new','--enable-gpu','--use-angle=d3d11',
             '--disable-background-networking','--no-first-run','--no-default-browser-check','--mute-audio',
             '--autoplay-policy=no-user-gesture-required','--disable-renderer-backgrounding',
             '--disable-background-timer-throttling','--disable-backgrounding-occluded-windows',
             '--remote-debugging-port=0','--remote-debugging-address=127.0.0.1',
             '--user-data-dir='+str(profile),'--window-size=%d,%d'%(a.width,a.height),'about:blank']
    proc=subprocess.Popen(command,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,
                          creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    cdp=page=None
    pending=[]
    data={'console':[],'requests':{},'failures':[],'frames':[],'segs':{},'ok':False,'browser_log':[]}
    def event(msg):
        kind=msg.get('method')
        info=msg.get('params',{})
        if kind=='Runtime.consoleAPICalled':
            line=' '.join(str(x.get('value',x.get('description',''))) for x in info.get('args',[]))
            data['console'].append(line[:4000])
            if ' ERROR' in line or line.startswith('ERROR:') or line.startswith('[harbor]'):
                print(line[:260],flush=True)
            if line.startswith('PFCITY '):
                k=line.split(' ',2)[1]
                print('Segment',k,line[0:118],flush=True)
                if a.photos:pending.append(k)
                try:data['segs'][k]=json.loads(line.split(' ',2)[-1])
                except ValueError:pass
        elif kind=='Log.entryAdded':
            e=info['entry']
            text=e.get('text','')[:1280]
            if len(data['browser_log'])<300 and text not in data['browser_log']:
                data['browser_log'].append(text)
                if len(data['browser_log'])<12:print('Browser',text[:190],flush=True)
        elif kind=='Network.responseReceived':
            r=info['response']
            key=r['url'].split('/')[-1]
            data['requests'][key]=r['status']
            if int(r['status'])>=400: print('HTTP',r['status'],key,flush=True)
        elif kind in ('Runtime.exceptionThrown','Inspector.targetCrashed','Network.loadingFailed'):
            data['failures'].append([kind,str(info)[:2048]])
            print(kind,str(info)[:225],flush=True)
    async def photo(segment):
        shot=await page.call('Page.captureScreenshot',{'format':'jpeg','quality':97},timeout=30)
        raw=shot.get('result',{}).get('data')
        if raw and re.fullmatch(r'[a-z0-9_-]+',segment):
            (folder/(segment+'.jpg')).write_bytes(base64.b64decode(raw))

    try:
        marker=Path(profile)/'DevToolsActivePort'
        for _ in range(120):
            if marker.exists() and len(marker.read_text().splitlines())>=2:break
            if proc.poll() is not None:raise RuntimeError('Browser closed during startup')
            await asyncio.sleep(.12)
        port=int(marker.read_text().splitlines()[0])
        ver=probe.http_json(port,'/json/version')
        print('Browser',ver['Browser'],flush=True)
        cdp=probe.Cdp(await websockets.connect(ver['webSocketDebuggerUrl'],max_size=None))
        info=next(t for t in probe.http_json(port,'/json/list') if t['type']=='page')
        page=probe.Cdp(await websockets.connect(info['webSocketDebuggerUrl'],max_size=None),event)
        for name in ('Runtime.enable','Page.enable','Network.enable','Inspector.enable','Log.enable'):
            await page.call(name)
        if not a.timing:
            await page.call('Page.addScriptToEvaluateOnNewDocument',{'source':probe.HOOK})
        if a.gl_check:
            await page.call('Page.addScriptToEvaluateOnNewDocument',{'source':"""(()=>{
                const p = WebGL2RenderingContext.prototype, link = p.linkProgram, use = p.useProgram;
                const parameter=p.getProgramParameter, completed=new WeakMap();
                // Observe real driver queries from the asynchronous compiler. A LINK_STATUS
                // query in the probe itself would serialize the shader queue.
                p.getProgramParameter=function(prog,key){
                    const answer=parameter.apply(this,arguments);
                    if(key===0x91B1 && answer && !completed.has(prog))completed.set(prog,performance.now());
                    if(key===this.LINK_STATUS && answer===false){
                        const names=this.getAttachedShaders(prog).map(s=>this.getShaderSource(s).match(/uniform [^;]*sampler[^;]*/g));
                        console.error('ERROR: GL program',this.getProgramInfoLog(prog),JSON.stringify(names).slice(0,2200));
                    }
                    return answer;
                };
                const checked=new WeakSet(), types=new Set([0x8b5e,0x8b5f,0x8b60,0x8b62,0x8dc1,0x8dc4,0x8dc5,0x8dca,0x8dd2,0x8dd7]);
                const labels=new WeakMap(), issued=new WeakMap(), profile=window.__draws={segments:{},programs:{},timings:{}};
                let current=null, batch=[], lastCount=0, serial=0;
                function begin(){
                    const tape=window.__pfCity?.segs||[];
                    if(tape.length>lastCount){
                        const tag=tape[tape.length-1].seg;
                        if(batch.length)profile.segments[tag]=batch;
                        lastCount=tape.length;
                    }
                    batch=[];
                    if(!window.__pfCity?.done)requestAnimationFrame(begin);
                }
                requestAnimationFrame(begin);
                p.useProgram=function(prog){
                    current=prog;
                    return use.apply(this,arguments);
                };
                function inspect(gl,prog){
                    checked.add(prog);
                    const n=gl.getProgramParameter(prog,gl.ACTIVE_UNIFORMS), names={}, binds={};
                    let conflict=false;
                    for(let i=0; i<n; i++){
                        const u=gl.getActiveUniform(prog,i);
                        if(!types.has(u.type))continue;
                        const idx=gl.getUniform(prog,gl.getUniformLocation(prog,u.name));
                        if(idx in binds && binds[idx]!==u.type)conflict=true;
                        binds[idx]=u.type;
                        names[u.name]=idx;
                    }
                    const label=++serial;
                    if(names.m_gcls!=null){
                        profile.ground??={};
                        profile.ground[label]=gl.getAttachedShaders(prog)?.map(s=>(gl.getShaderSource(s)||'').split('\\n').filter(l=>/^#define [A-Z_]+$/.test(l)||/m_hb_lod|m_fine/.test(l)))||[];
                    }
                    labels.set(prog,label);
                    profile.timings[label]=[issued.get(prog)??-1,performance.now(),completed.get(prog)??-1];
                    profile.programs[label]=Object.keys(names).filter(n=>n.startsWith('m_')).join(' ');
                    if(conflict || Object.keys(names).length>=11){
                        console.log(conflict?'ERROR: sampler conflict':'GL sampler bindings', gl.getParameter(gl.MAX_TEXTURE_IMAGE_UNITS),JSON.stringify(names));
                    }
                }
                for(const which of ['drawElements','drawArrays','drawElementsInstanced','drawArraysInstanced']){
                    const draw=p[which];
                    p[which]=function(){
                        if(current&&!checked.has(current))inspect(this,current);
                        const instanced=which.endsWith('Instanced');
                        const base=which.startsWith('drawElements')?arguments[1]:arguments[2];
                        batch.push([labels.get(current),arguments[0],base,instanced?arguments[which==='drawElementsInstanced'?4:3]:1]);
                        return draw.apply(this,arguments);
                    };
                }
                p.linkProgram=function(prog) {
                  issued.set(prog,performance.now());
                  return link.apply(this,arguments);
                };
              })();"""})
        await page.call('Emulation.setDeviceMetricsOverride',{'width':a.width,'height':a.height,
                                                              'mobile':False,'deviceScaleFactor':1})
        await page.call('Page.navigate',{'url':url})
        start=time.monotonic()
        last=0
        while time.monotonic()-start<a.timeout and proc.poll() is None:
            now=time.monotonic()-start
            if not a.timing and (now-last>2.0 or pending):
                last=now
                raw=await page.ev('window.__mem_snap ? __mem_snap() : null',timeout=30)
                if isinstance(raw,str):
                    stats=json.loads(raw)
                    stats['s']=round(now,2)
                    data['frames'].append(stats)
                if len(data['frames'])%10==5:
                    print('After',round(now,2),len(data['requests']),'requests',data['console'][-1][:124] if data['console'] else '',flush=True)
            while pending:
                seg=pending.pop(0)
                if seg not in ['boot','entry']:await photo(seg)
            if a.interactive and 'ready' in data['segs']:
                from check_visit import review
                await review(page, photo, data, a.width, a.height)
                break
            if 'done' in data['segs']:break
            if any("No interface 'XiuxianTransport'" in v for v in data['console']):break
            if any(s[0]=='Inspector.targetCrashed' for s in data['failures']):break
            await asyncio.sleep(.21)
        raw=await page.ev('JSON.stringify(window.__pfCity || null)',30)
        if raw:
            perf=json.loads(raw)
            if perf:data['segs'].update(perf.get('by',{}))
        if a.gl_check:
            raw=await page.ev('JSON.stringify(window.__draws || null)',30)
            if raw:data['batches']=json.loads(raw)
        raw=await page.ev(probe.INFO_JS)
        if raw:data['info']=json.loads(raw)
        data['drawing_surface']=await page.ev("Array.from(document.querySelectorAll('canvas')).map(c=>[c.width,c.height,c.clientWidth,c.clientHeight])")
        data['timing_only']=a.timing
        if not a.timing:await photo('last')
        segs=data['segs']
        data['errors']=[v for v in data['console'] if 'ERROR:' in v or 'SCRIPT ERROR' in v]
        data['errors'] += [v for v in data['browser_log'] if any(word in v for word in
                           ('GL_INVALID_', 'CONTEXT_LOST', 'shader failed', 'too many errors'))]
        ready=segs.get('ready',{})
        if 'bindings' in ready or ready.get('views',0)>=22:
            bindings=ready.get('bindings',{})
            if len(bindings)!=(11 if ready.get('views',0)>=30 else 10 if ready.get('views',0)>=28 else 9):data['errors'].append('Invalid material bindings '+str(bindings))
            for key,(owner,name,w,h) in bindings.items():
                expected={'hb_strand.png':'map_shibuya_bay','hb_platform.webp':'map_shibuya_bay','hb_motor.webp':'map_shibuya','hb_iris.webp':'map_shibuya'}.get(name,'map_shibuya_gardens')
                if name=='hb_platform.webp' and (w!=768 or h!=768):
                    data['errors'].append('Unexpected sign sheet size '+str((w,h)))
                if owner!=expected or min(w,h)<64:
                    data['errors'].append('Wrong material '+key+' '+str((owner,name,w,h)))
        required=('station','high','avenue','garden','fair','heart','slope','night')
        # New builds also visit the grove, west shore, port and the wet station.
        if segs.get('ready',{}).get('views',0)>len(required):
            required+=('climb','crown','wharf','sound','rain')
        if segs.get('ready',{}).get('views',0)>len(required):
            required+=('hachiko','rail','motor','court','sanctum','tram')
        if segs.get('ready',{}).get('views',0)>len(required):
            required+=('park','ball','wind')
        if ready.get('views',0)>=28:
            check_streams(data,CACHE/'browser'/a.tag)
            required+=('skywalk','citrus','windclock','quay','vessel','shrine')
        if ready.get('views',0)>=30:
            required+=('ruri','ayame')
        if a.gl_check:
            check_bay_meshes(data,CACHE/'browser'/a.tag)
            if ready.get('views',0)>=28:
                check_excursions(data,CACHE/'browser'/a.tag)
            if ready.get('views',0)>=30:
                check_meadows(data,CACHE/'browser'/a.tag)
        if a.interactive:
            required=()
            data['errors'].extend(data.get('interaction_errors',[]))
            from PIL import Image
            for name in ['first_high','panorama']:
                photo_path=folder/(name+'.jpg')
                if not photo_path.is_file():
                    data['errors'].append('No interactive '+name)
                    continue
                with Image.open(photo_path) as image:
                    check_hill(data,image,name)
            for name in ['first_bay','after_bay']:
                photo_path=folder/(name+'.jpg')
                if not photo_path.is_file():
                    data['errors'].append('No interactive '+name)
                    continue
                with Image.open(photo_path) as shot:
                    portion=water_fraction(shot)
                    data.setdefault('water_fraction',{})[name]=round(portion,4)
                    if portion>.27:
                        data['errors'].append('Missing interactive street '+name)
        for view in required:
            if view not in segs:
                data['errors'].append('No view '+view)
            if not a.photos:
                continue
            # A failed WebGL ground pass can leave a perfectly normal FPS.
            # At these fixed cameras the bottom fifth must not show the sky.
            from PIL import Image
            shot=folder/(view+'.jpg')
            if not shot.is_file():
                data['errors'].append('Missing photo '+view)
                continue
            with Image.open(shot) as image:
                patch=image.crop((0,4*image.height//5,image.width,image.height)).convert('RGB').resize((48,8))
                blue=sum(1 for r,g,b in (patch.getpixel((x,y)) for y in range(8) for x in range(48))
                         if b>214 and g>188 and b-r>48 and b>=g+15)
                data.setdefault('sky_fraction',{})[view]=round(blue/384.,4)
                if blue > 245:
                    data['errors'].append('Sky below road '+view)
                if view=='high':
                    check_hill(data,image,view)
                if view in ('heart','slope'):
                    portion=water_fraction(image)
                    data.setdefault('water_fraction',{})[view]=round(portion,4)
                    if portion > (.27 if view=='heart' else .54):
                        data['errors'].append('Missing bay ground '+view)
        complete=segs.get('done',{}).get('ok')
        if a.interactive:
            complete='end' in data.get('interaction',{})
        data['ok']=bool(complete and segs.get('entry',{}).get('ok')
                        and not data['errors'] and not data['failures']
                        and all(not f.get('ctx_lost') for f in data['frames']))
        print('Done',data['ok'],'errors',len(data['errors']),'segments',list(segs),flush=True)
        return data['ok']
    finally:
        (folder/'report.json').write_text(json.dumps(data,indent=2,ensure_ascii=False),encoding='utf8')
        if cdp:
            await cdp.call('Browser.close',timeout=4)
            await cdp.ws.close()
        if page:await page.ws.close()
        try:proc.wait(timeout=10)
        except subprocess.TimeoutExpired:
            proc.terminate()
            proc.wait(timeout=8)


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--tag',required=True)
    ap.add_argument('--run',required=True)
    ap.add_argument('--browser',type=Path,default=CHROME)
    ap.add_argument('--timing',action='store_true',help='Run the normal renderer without GL hooks or readbacks')
    ap.add_argument('--photos',action='store_true')
    ap.add_argument('--interactive',action='store_true')
    ap.add_argument('--gl-check',action='store_true')
    ap.add_argument('--boss',action='store_true')
    ap.add_argument('--width',type=int,default=1152)
    ap.add_argument('--height',type=int,default=648)
    ap.add_argument('--timeout',type=int,default=395)
    ap.add_argument('--seconds',type=float,default=4.)
    ap.add_argument('--hour',type=float,default=13.53)
    a=ap.parse_args()
    if a.timing and (a.gl_check or a.interactive or a.photos):
        ap.error('--timing disables screenshots, interactions and GL instrumentation')
    for s in (a.run,a.tag):
        if not re.fullmatch('[a-z0-9_-]+',s):raise ValueError('Use a local output tag')
    site=CACHE/'browser'/a.tag
    assert (site/'content_manifest.json').exists() and (site/'index.html').exists()
    folder=CACHE/'measures'/a.run
    folder.mkdir(exist_ok=False,parents=True)
    args=['--max-lv','--city-hour='+str(a.hour),'--touch','--cwp-secs='+str(a.seconds)]
    if a.photos:args.append('--hb-photos')
    args+=['--cwp-boss-sec=12'] if a.boss else ['--cwp-no-boss']
    if a.interactive:
        from view_site import find_build, PAGE, Visitor, ThreadingHTTPServer, partial
        import threading
        assert site.resolve()==find_build(a.tag)
        assert not a.gl_check
        name=PAGE
        srv=ThreadingHTTPServer(('127.0.0.1',0),partial(Visitor,directory=str(site)))
        threading.Thread(target=srv.serve_forever,daemon=True).start()
    else:
        name='shibuya-check.html'
        probe.make_page(str(site),name,args,True)
        srv=probe.start_server(str(site),0)
    try:
        with tempfile.TemporaryDirectory(prefix='bay-probe-',ignore_cleanup_errors=True) as profile:
            return asyncio.run(verify(a,'http://127.0.0.1:%d/%s'%(srv.server_port,name),profile,folder))
    finally:
        srv.shutdown()
        srv.server_close()


if __name__=='__main__':
    raise SystemExit(0 if main() else 1)
