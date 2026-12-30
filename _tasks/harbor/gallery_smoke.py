"""Open the file:// gallery in a new, temporary Chrome profile. No network server."""
from inspect_web import asyncio, base64, CHROME, CACHE, json, probe, subprocess, tempfile, websockets
from pathlib import Path
import sys


def check_shortcuts(work):
    """Use the launcher's Windows argument parser, without starting the engine."""
    import os
    if os.name != 'nt':
        return
    launcher=Path(__file__).with_name('PlayBay.cmd').read_text(encoding='ascii')
    # Run the exact :options loop. Print the resolved arguments and exit before :play.
    assert launcher.count('\n:play\n')==1
    proxy=Path(work)/'probe.cmd'
    proxy.write_text(launcher.split('\n:play\n')[0]+
                     '\n:play\necho %stop% %hour% %input%\n'+'popd\nendlocal\n',encoding='ascii')
    tests=[(f'{i:02}',str(i)+' 13.55') for i in range(1,54)]
    tests+=[('gl shrine rain','48 22.63 --touch'),('50 sunset','50 17.60'),('beacon blue','49 18.93'),
            ('iris','52 13.55'),('ruri blue','51 18.93'),('99','1 13.55'),('50 gl','50 13.55 --touch'),('40','40 13.55'),('03','3 13.55')]
    for args,expected in tests:
        out=subprocess.check_output(['cmd.exe','/d','/c','probe.cmd',*args.split()],
                                    cwd=work,creationflags=subprocess.CREATE_NO_WINDOW)
        assert out.strip()==expected.encode('ascii'),(args,expected,out)
    print('launcher',len(tests),'passed')


async def check(path, work):
    errors=[]
    def event(msg):
        if msg.get('method')=='Runtime.exceptionThrown':
            errors.append(str(msg['params'])[:490])
    profile=Path(work)
    cmd=[str(CHROME),'--headless=new','--disable-background-networking','--disable-gpu','--no-default-browser-check',
         '--no-first-run','--disable-sync','--mute-audio','--remote-debugging-port=0','--remote-debugging-address=127.0.0.1',
         '--user-data-dir='+str(profile),'--window-size=1440,900','about:blank']
    proc=subprocess.Popen(cmd,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0))
    host=page=None
    try:
        f=profile/'DevToolsActivePort'
        for i in range(120):
            if f.exists() and f.read_text().strip():break
            await asyncio.sleep(.1)
        port=int(f.read_text().splitlines()[0])
        host=probe.Cdp(await websockets.connect(probe.http_json(port,'/json/version')['webSocketDebuggerUrl'],max_size=None))
        url=next(t for t in probe.http_json(port,'/json/list') if t['type']=='page')['webSocketDebuggerUrl']
        page=probe.Cdp(await websockets.connect(url,max_size=None),event)
        for k in ('Runtime.enable','Page.enable'):await page.call(k)
        async def size(w,h):
            await page.call('Emulation.setDeviceMetricsOverride',dict(width=w,height=h,deviceScaleFactor=1,mobile=w<640))
            await asyncio.sleep(.28)
        async def photograph(tag,where='top'):
            await page.ev("document.getElementById('"+where+"').scrollIntoView({block:'start',behavior:'instant'});true")
            await asyncio.sleep(.35)
            shot=await page.call('Page.captureScreenshot',dict(format='jpeg',quality=93))
            (path/(tag+'.jpg')).write_bytes(base64.b64decode(shot['result']['data']))
        async def js(code):
            return await page.ev('(()=>{'+code+'})()')
        async def wait(expr):
            for _ in range(100):
                if await page.ev(expr):return
                await asyncio.sleep(.09)
            raise AssertionError((expr,errors))
        await size(1440,900)
        await page.call('Page.navigate',{'url':(CACHE/'index.html').as_uri()})
        await wait("document.querySelectorAll('.pin').length===53&&document.querySelector('#land').naturalWidth>0")
        await photograph('cover')
        await photograph('guide','guide')
        await photograph('before','compare')
        await photograph('gallery','stills')
        if await page.ev("!$('hours').hidden"):
            await photograph('hours','hours')
            assert await page.ev("$('scenes').children.length===6&&$('forecast').children.length===6")
            for i in range(6):
                for j in range(6):
                    await page.ev(f"$('scenes').children[{i}].click();$('forecast').children[{j}].click()")
                    await wait(f"$('sunPic').complete&&$('sunPic').naturalWidth>=1280&&$('sunPic').getAttribute('src')===data.hours.places[{i}].frames[{j}].src")
            await page.ev("$('sunOpen').click();$('forward').click()")
            await wait("$('big').complete&&$('big').naturalWidth>=1280&&$('lightNum').textContent==='01 / 06'")
            await page.ev("$('close').click()")
            print('36 presets, six fixed cameras')
        if await page.ev("!$('garage').hidden"):
            await page.ev("$('autoPic').loading='eager'")
            await wait("$('autoPic').naturalWidth>=1024")
            await photograph('garage','garage')
            assert await page.ev("document.querySelectorAll('#carNames button').length===12")
            for i in range(12):
                for j in range(2):
                    for k in range(4):
                        await page.ev(f"$('carNames').children[{i}].click();$('autoMode').children[{j}].click();$('autoAngles').children[{k}].click()")
                        await wait(f"$('autoPic').complete&&$('autoPic').naturalWidth>=1024&&$('autoPic').src.endsWith(data.fleet.models[{i}].sides[{j}].pictures[{k}].src)")
            await page.ev("$('autoPhoto').click();$('forward').click()")
            await wait("$('big').complete&&$('big').naturalWidth>0&&$('lightNum').textContent.startsWith('01')")
            await page.ev("$('close').click()")
            print('96 vehicle previews')
        await page.ev("$('next').click();$('prev').click();$('prev').click()")
        assert await page.ev("$('key').innerText==='53'")
        await page.ev("$('zoomIn').click();$('locate').click();$('reset').click()")
        for i in range(6):
            await js(f"$('zones').children[{i}].click();")
            visible=await page.ev("document.querySelectorAll('.pin:not([hidden])').length")
            expected=await page.ev("document.querySelectorAll('.stop:not([hidden])').length")
            print('zone',i,visible,expected)
            assert visible==expected
        await page.ev("$('zones').children[0].click()")
        assert await js("""return [...document.querySelectorAll('.stop')].every((b,i)=>{
         b.click();return Number($('key').textContent)===i+1 && $('stopImage').src.endsWith(num(i+1)+'.jpg');})""")
        await page.ev("$('preview').click();$('forward').click()")
        await wait("$('light').open&&$('big').naturalWidth>=800")
        assert await page.ev("$('lightNum').textContent.startsWith('01')")
        await page.ev("$('close').click();$('pairs').children[7].click();$('slider').value=61;$('slider').dispatchEvent(new Event('input'));")
        await wait("$('pair').style.getPropertyValue('--split')==='61%'&&$('old').naturalWidth>=800&&$('now').naturalWidth>=800")
        await page.ev("$('showAll').click();document.querySelectorAll('img:not(#big)').forEach(i=>i.loading='eager')")
        await wait("Array.from(document.querySelectorAll('img:not(#big)')).every(i=>i.naturalWidth>0)")
        await page.ev("$('showAll').click();$('stopGrid').children[35].click()")
        await size(390,844)
        await photograph('small','guide')
        for w,h in [(320,700),(360,800),(430,860),(660,900),(768,1024),(945,780),(1080,820),(1600,900)]:
            await size(w,h)
            state=await page.ev("[document.documentElement.scrollWidth-document.documentElement.clientWidth,document.querySelectorAll('.pin:not([hidden])').length].join(',')")
            assert state=='0,53',(w,state)
        if await page.ev("!$('playFilm').hidden"):
            await page.ev("$('playFilm').click()")
            await wait("$('movie').readyState>1")
            for i in range(await page.ev("$('chapters').children.length")):
                await page.ev(f"$('chapters').children[{i}].click()")
                await wait("!$('movie').seeking&&$('movie').readyState>1")
            print('video duration',await page.ev("$('movie').duration"))
            await page.ev("$('close').click()")
        assert not errors,errors
        print('OK all profiles, stops, zoom, compare, lightbox, media')
    finally:
        if host:
            await host.call('Browser.close',timeout=6)
            await host.ws.close()
        if page:await page.ws.close()
        try:proc.wait(timeout=8)
        except subprocess.TimeoutExpired:
            proc.terminate()
            proc.wait(timeout=6)


if __name__=='__main__':
    tag=sys.argv[1] if len(sys.argv)>1 else 'page'
    assert tag.isalnum()
    folder=CACHE/'measures'/tag
    folder.mkdir(exist_ok=True,parents=True)
    with tempfile.TemporaryDirectory(prefix='shibuya-atlas-',ignore_cleanup_errors=True) as tmp:
        check_shortcuts(tmp)
        asyncio.run(check(folder,tmp))
