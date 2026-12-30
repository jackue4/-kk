"""Drive the real keyboard, pointer, HTML toolbar and touch controls in the local Web renderer."""
import asyncio
import json
import math


async def review(page, photo, data, width, height):
    events = data['interaction'] = {}
    issues = data['interaction_errors'] = []

    async def state(tag, check=lambda s: True):
        result = {}
        for _ in range(26):
            await asyncio.sleep(.11)
            raw = await page.ev("""JSON.stringify({...window.bayOverview,
                label: document.querySelector(".bay-name")?.textContent,
                displayTime: document.querySelector(".bay-hour")?.textContent,
                collapsed: document.getElementById("bay-tour")?.hidden})""")
            if not raw:
                continue
            result = json.loads(raw)
            if 'i' in result and check(result):
                break
        else:
            issues.append('No expected state at ' + tag)
        events[tag] = result
        print('Input', tag, result.get('view'), result.get('displayTime'), result.get('at'), flush=True)
        return result

    async def key(code, vk, delay=.08):
        for op in ['keyDown', 'keyUp']:
            await page.call('Input.dispatchKeyEvent', {'type': op, 'key': code[3:].lower() if code.startswith('Key')
                             else ' ' if code=='Space' else code, 'code':code,
                             'windowsVirtualKeyCode':vk, 'nativeVirtualKeyCode': vk})
            if op == 'keyDown':
                await asyncio.sleep(delay)

    async def mouse(kind,x,y,**info):
        await page.call('Input.dispatchMouseEvent', {'type':kind,'x':x,'y':y,**info})

    async def click(selector):
        raw=await page.ev("""(()=>{const box=document.querySelector(%s).getBoundingClientRect();
            return JSON.stringify([box.x+box.width*.5,box.y+box.height*.5]);})()"""%json.dumps(selector))
        x,y=json.loads(raw)
        await mouse('mouseMoved',x,y)
        await mouse('mousePressed',x,y,button='left',buttons=1,clickCount=1)
        await mouse('mouseReleased',x,y,button='left',buttons=0,clickCount=1)

    async def screen(size, touch=False):
        await page.call('Emulation.setDeviceMetricsOverride',{'width':size[0],'height':size[1],
                                                               'mobile':touch,'deviceScaleFactor':1})
        await asyncio.sleep(.65)
        raw=await page.ev("""JSON.stringify([...document.querySelectorAll('#bay-tour button,.bay-name,.bay-hour')]
            .map(el=>{const r=el.getBoundingClientRect();return [Math.round(r.x),Math.round(r.y),Math.round(r.right),Math.round(r.bottom)];}))""")
        data.setdefault('controls',{})[str(size)]=rects=json.loads(raw)
        if any(x<0 or y<0 or r>size[0] or b>size[1] or r<=x or b<=y for x,y,r,b in rects):
            issues.append('Toolbar out of bounds '+str(size))

    origin=await state('start',lambda s:s['view']=='station' and s['label']=='全向十字路口')
    if not 'at' in origin:
        return
    await screen((width,height))
    await photo('start')
    # Try the heaviest district on the first interaction, before warming the
    # other views. Inspect both the first visible frame and the settled one.
    await page.ev("""(()=>{const s=document.querySelector('#bay-select');
        s.value='heart';s.dispatchEvent(new Event('change'));return true})()""")
    await state('direct_bay',lambda s:s['view']=='heart' and not s['fog'])
    await photo('first_bay')
    await asyncio.sleep(1.)
    await photo('after_bay')
    await page.ev("""(()=>{const s=document.querySelector('#bay-select');
        s.value='station';s.dispatchEvent(new Event('change'));return true})()""")
    await state('direct_return',lambda s:s['view']=='station')
    await key('ArrowLeft',37)
    await state('wrap',lambda s:s['view']=='rain' and s['fog'])
    await asyncio.sleep(.85)
    await photo('storm')
    await key('KeyR',82)
    await state('clear',lambda s:not s['fog'])
    await key('KeyF',70)
    await state('restore',lambda s:s['fog'])
    await key('Space',32)
    await state('back',lambda s:s['view']=='station')
    await click('[data-k="KeyR"]')
    await state('drizzle',lambda s:s['fog'] and s['hour']==origin['hour'])
    await asyncio.sleep(.8)
    await photo('drizzle')
    await page.ev("""(()=>{const s=document.querySelector('#bay-select');
        s.value='heart';s.dispatchEvent(new Event('change'));return true})()""")
    await state('select',lambda s:s['view']=='heart' and not s['fog'])
    await page.ev("""(()=>{const s=document.querySelector('#bay-select');
        s.value='station';s.dispatchEvent(new Event('change'));return true})()""")
    await state('return',lambda s:s['view']=='station' and not s['fog'])
    await click('[data-k="ArrowRight"]')
    view=await state('next',lambda s:s['view']=='high')
    await photo('first_high')
    await click('[data-k="ArrowUp"]')
    await state('later',lambda s:abs(s['hour']-view['hour']-.5)<.01)
    await key('ArrowDown',40)
    await state('earlier',lambda s:abs(s['hour']-view['hour'])<.01)
    await key('KeyW',87,.76)
    await state('forward',lambda s:math.dist(s['at'],view['at'])>.65)
    x,y=int(width*.41), int(height*.47)
    await mouse('mouseMoved',x,y)
    await mouse('mousePressed',x,y,buttons=1,button='left', clickCount=1)
    for k in range(1,6):
        await mouse('mouseMoved',x+12*k,y+5*k,buttons=1,button='left')
        await asyncio.sleep(.06)
    await mouse('mouseReleased',x+60,y+25,button='left',clickCount=1)
    await state('orbit',lambda s:abs(s['yaw']-view['yaw'])>.04 and abs(s['pitch']-view['pitch'])>.01)
    await mouse('mouseWheel',x,y,deltaX=0,deltaY=-120)
    await state('zoom',lambda s:s['fov']<view['fov'])
    await click('#bay-tour [data-k="KeyH"]')
    await state('hide',lambda s:s['hidden'] and s['collapsed'])
    await photo('panorama')
    await key('KeyH',72)
    await state('open',lambda s:not s['hidden'] and not s['collapsed'])
    await click('[data-k="KeyF"]')
    await state('reset',lambda s:s['at']==view['at'] and abs(s['yaw']-view['yaw'])<.001 and s['fov']==view['fov'])
    await page.call('Emulation.setTouchEmulationEnabled', {'enabled':True, 'maxTouchPoints':2})
    await screen((844,390),True)
    await photo('landscape')
    async def touch(op,x,y):
        points=[] if op=='touchEnd' else [{'x':x,'y':y, 'id':1}]
        await page.call('Input.dispatchTouchEvent', {'type':op,'touchPoints':points})
        await asyncio.sleep(.08)
    await touch('touchStart',362,142)
    for j in range(1,5):
        await touch('touchMove',362+16*j,142+j*6)
    await touch('touchEnd',426,166)
    await state('swipe',lambda s:abs(s['yaw']-view['yaw'])>.05)
    await screen((390,844),True)
    await photo('portrait')
    await screen((width,height))
    await key('KeyF',70)
    await state('end',lambda s:s['at']==view['at'])
