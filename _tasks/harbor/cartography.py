"""Draw the whole Shibuya raid map once, using the same game-space layers.

Run after the city, coastal transport, park and garden groups have been
baked. The 4096 m map is north-up. Pixel centres of the player texture
remain at 4*i+2 metres; the review copy keeps two-metre samples.
"""
from pathlib import Path
import re
import json
import cv2
import numpy as np
from PIL import Image
from center import Atlas
from outskirts import Archive
from elevation import ART, GAME, CACHE
from fairspace import Package, U

HERE=Path(__file__).resolve().parent
DATA=GAME/'content/map_shibuya'
HALF=2048
SEA=(45,111,159)
SHALLOW=(71,157,183)
TRUNK=(255,224,167)
STREET=(226,238,233)
EDGE=(75,111,137)
RAIL=(55,74,98)
MINT=(75,173,141)
GOLD=(248,164,72)
TIER=[(140,204,158),(255,204,115),(255,122,158)]


def at(p):
    return (np.asarray(p)+HALF)*.5-.5


def pixel(p):
    return tuple(np.floor(at(p)+.5).astype('i'))


def path(a,points,rgb,w):
    ps=at(points)
    cv2.polylines(a,[np.rint(ps*8).astype('i')],False,rgb,max(1,round(w*.5)),cv2.LINE_AA,shift=3)


def oval(a,c,r,rgb,d=-1):
    cv2.circle(a,tuple(np.rint(at(c)*8).astype('i')),int(round(r*4)),rgb,d,cv2.LINE_AA,3)


def footprint(a,points,rgb):
    cv2.fillConvexPoly(a,np.rint(at(points)*8).astype('i'),rgb,cv2.LINE_AA,shift=3)


def obb(row):
    x,z,u,v,w,d=row[:6]
    t=np.array([1.,1.,-1.,-1.])*w
    s=np.array([-1.,1.,1.,-1.])*d
    return np.stack([x+u*t-v*s,z+v*t+u*s],axis=1)


def building(h):
    color=np.array([40,74,102])+np.array([61,46,46])*np.clip(h/108.,0.,1.)
    return tuple(int(x) for x in color)


def base(p):
    # Surface cell centres from the original two-metre height lattice.
    h=p.read('height',2049,'<u2').astype('f')
    h=(h[:-1,:-1]+h[:-1,1:]+h[1:,:-1]+h[1:,1:])*.0025-20.
    assert h.shape==(2048,2048)
    sea=h<=p.head['sea']
    dist=cv2.distanceTransform(sea.astype('u1'),cv2.DIST_L2,3)
    i=np.clip(np.floor(8.*np.exp(-dist*.072)),0,7).astype('u1')
    a=np.array([SEA,SHALLOW],'f')
    ramp=np.rint(np.linspace(a[0],a[1],8)).astype('u1')
    img=ramp[i]
    # Hillshade and stepped contours. Use a small, closed palette on the
    # game map; the street, rail, bridge and play-area layers come last.
    dz,dx=np.gradient(cv2.GaussianBlur(h,(0,0),1.25))
    light=np.clip(np.rint((dx*.51+dz*.69)*3.),-3,3)
    lowland=np.clip(np.floor(h/27.),0,7)
    cn=np.where((h>36.)&(np.mod(h,32.)<1.04),-6.,0.)
    c=np.stack([122-7*lowland,169-4*lowland,134-3*lowland],axis=2)
    c+=((light*6.+cn)[:,:,None])
    c[h<5.55]=(197,191,152)
    img[~sea]=np.uint8(c[~sea])
    return img


def core(a,src):
    # The actual patched city rather than the legacy tile prior to HR/MC/CE.
    bid=src.bid[64:-64,64:-64]
    g=src.ground[64:-64,64:-64]
    h=src.elev[64:-64,64:-64]
    assert bid.shape==(1920,1920)
    clear=np.minimum(38,src.clear[64:-64,64:-64])
    road=g[:,:,1].astype('f')/255.
    z,x=np.ogrid[-959.5:960.:1.,-959.5:960.:1.]
    rr=x*x+z*z
    zone=(rr<600**2).astype('i')+(rr<300**2)
    tint=np.array(TIER,'f')[zone]
    sky=np.rint(np.clip(h/16.,-.01,5.))
    empty=np.full((*bid.shape,3),[146,176,183],'f')
    empty+=sky[:,:,None]*np.array([1.,3.,1.],'f')
    empty[clear>21.]=(128,174,148)
    empty=empty*.84+tint*.16
    block=np.array([building(max(0,t-b)) for t,b in zip(src.top,src.base)],'u1')
    empty+=road[:,:,None]*(np.array(STREET,'f')-empty)
    empty[bid>0]=block[bid[bid>0]]
    core=cv2.resize(np.uint8(empty), (960,960),interpolation=cv2.INTER_AREA)
    a[544:1504,544:1504]=core
    # Original park and district footprints already account for buildings
    # replaced with gardens. Small themed courtyards get a location colour.
    p=Package('hb_plaza')
    for _,_,_,point in p.head['rooms']:
        oval(a,point[::2],7.9,MINT)
    p.file.close()
    for key in ('machi','cu_sites'):
        p=Package(key)
        for row in p.read('solids',9):
            x,z,u,v,w,d,y,k,bt=row
            if max(abs(x),abs(z))>958. or min(w,d)<1.6 or y-bt<3.4:continue
            footprint(a,obb(row),building(y-bt))
        p.file.close()
    # Old shrine approach and the existing footbridge across the pond.
    cv2.ellipse(a,pixel((-800,-722)),(11,14),0.,0.,360.,SHALLOW,-1,cv2.LINE_AA)
    path(a,[(-824,-722),(-776,-722)],(190,92,59),4.9)
    path(a,[(-646,-616),(-646,-696)],(216,103,67),5.)
    for x in (-740,-700):
        path(a,[(x,-630),(x,-680)],(173,88,57),3.5)
    for row in json.loads((DATA/'data/meta.json').read_bytes())['props']['elevated']:
        x,z,q,r,w,y,kind=row
        if kind==1:continue
        if kind==0:path(a,[(x,z),(q,r)],RAIL,2.9)
        elif w>=3.:path(a,[(x,z),(q,r)],(165,136,104),w*.86)


def rail_line(a,route,w=2.2):
    p=at(route)
    lengths=np.linalg.norm(np.diff(p,axis=0),axis=1)
    distance=np.r_[0.,np.cumsum(lengths)]
    points=np.arange(0.,distance[-1],2.3)
    marks=np.stack([np.interp(points,distance,c) for c in p.T],axis=1)
    path(a,route,RAIL,w+1.4)
    for j in range(0,len(marks)-1,2):
        start,end=np.rint(marks[j:j+2]*4).astype('i')
        cv2.line(a,start,end,(238,194,128),1,cv2.LINE_AA,2)


def residential(a,p):
    # Match the transforms in coast.bin to the original homes and shops.
    solids=p.read('solids',9)
    count=0
    for kind in p.head['inst']:
        if not kind.startswith(('home','shop')):continue
        for entry in p.read('i.'+kind,16):
            c=entry[[3,11]]
            i=np.argmin(np.linalg.norm(solids[:,:2]-c,axis=1))
            s=solids[i]
            assert np.linalg.norm(s[:2]-c)<.03
            footprint(a,obb(s),building(s[6]-s[8]) if kind.startswith('home') else (146,102,83))
            count+=1
    assert count==625,count
    for name,desc in p.head['roads'].items():
        points=p.read('road.'+name,3)[:,::2]
        path(a,points,EDGE,desc['w']+3.)
        path(a,points,TRUNK if name in ('coast','west_link','north') else STREET,desc['w']-.6)

def resort(a):
    # The amusement district occupies a real island on an earlier sea tile.
    pkg=Package('cu_sites')
    assert pkg.head['rect']==[1340.,-650.,1920.,250.]
    x,y=pixel((1340,-650))
    surface=U.layout()[0]
    stone=np.array([SEA,(178,202,200),STREET,(116,182,139),(156,187,187),(232,205,163),MINT],'u1')
    tile=stone[surface]
    a[y:y+450,x:x+290]=tile
    path(a,[(957.,U.BLVD_Z),(1748.,U.BLVD_Z)],EDGE,27.)
    path(a,[(957.,U.BLVD_Z),(1748.,U.BLVD_Z)],TRUNK,21.)
    for arc,hw in U.park_lines():
        path(a,arc[:,::2],(247,229,184),2.*hw)
    for x,z,r in U.PARK_DISCS:
        oval(a,[x,z],r,(217,204,173))
    for row in pkg.read('solids',9):
        x,z,u,v,w,d,h,e,lo=row
        if not (1340<x<1920 and -650<z<250): continue
        if min(w,d)>2.1 and h-lo>3.2 and max(w,d)<86:
            footprint(a,obb(row),building(h-lo))
    ext=Package('hb_fair')
    for row in ext.read('solids',9):
        x,z,u,v,w,d,h,k,lo=row
        if min(w,d)>1.32 and h-lo>=1.77:
            footprint(a,obb(row),(82,108,129))
    for _,x,z,_ in ext.head['plazas']:oval(a,(x,z),6.,GOLD)
    for x,_,z,*_ in ext.head['garden']:oval(a,(x,z),2.8,(59,148,111))
    ext.file.close()
    path(a,U.elev_line(),EDGE,19.)
    path(a,U.elev_line(),(225,207,171),14.)
    for name,x1,z1,x2,z2,_ in pkg.head['sites']:
        if name not in ('tower','ferris','coaster','gate'):continue
        c=((x1+x2)*.5,(z1+z2)*.5)
        oval(a,c,12.,RAIL)
        oval(a,c,8.5,GOLD)
    pkg.file.close()


def south(a,dist,park,lots,bridges,hf):
    # Retain the exact road and parcel rasters used to bake the playable city.
    from shore import START
    terrain=cv2.resize(hf,None,fx=4.,fy=4.,interpolation=cv2.INTER_CUBIC)
    terrain=terrain[2:-2,2:-2]
    j,i=pixel(START)
    bed=a[i:i+terrain.shape[0],j:j+terrain.shape[1]]
    bed[terrain>2.]=(211,186,145)
    bed[terrain>6.9]=(87,144,113)
    tile=np.full((640,1920,3),(146,176,183),'u1')
    tile[park[:640,:1920]>64]=(98,163,134)
    tile[dist[:640,:1920]<.45]=STREET
    x,y=pixel((-64,1280))
    a[y:y+320,x:x+960]=cv2.resize(tile,(960,320),interpolation=cv2.INTER_AREA)
    for plot in lots:
        footprint(a,plot.corners(),GOLD if plot.source=='marker' else building(plot.height))
    for k,bridge in enumerate(bridges):
        pts=bridge[:,::2]
        path(a,pts,EDGE,25. if k==0 else 22.)
        path(a,pts,TRUNK,18. if k==0 else 15.)
    p=Archive(ART/'hb_city.bin')
    # Docks, landings, stage frontage and rail decks.
    for row in p.array('solids',9):
        x,z,u,v,w,d,h,e,lo=row
        if z>1920 and max(w,d)>1.2:footprint(a,obb(row),(194,174,138))
    for k,(_,typ,n) in enumerate(p.head['paths']):
        if typ=='train':
            line=p.array('path%d'%k,3)
            assert n==len(line)
            rail_line(a,line[:,::2])
    for name,x,z,_ in p.head['landmarks']:
        oval(a,[x,z],10.,GOLD)


def skypark(a):
    from greenway import Terrace
    park=Package('hb_plaza')
    trail=park.head['walkway']['trail']
    t=np.arange(16.,218.,2.)
    jog=np.stack((Terrace.trail_x(t),-t),axis=1)
    path(a,jog,MINT,14.)
    path(a,jog,(255,209,149),2.9)
    step=park.head['walkway']
    for row in park.read('solids',9)[step['first']:step['last']]:
        if row[4]*row[5]>=51:
            footprint(a,obb(row),(39,161,163))
    for line in [trail[:2],trail[2:]]:
        path(a,line,(80,72,54),6.)
        path(a,line,(254,154,82),2.)
    park.file.close()


def draw_zones(a):
    # The same radii and tints as CityGeo and CityRaid. No change to live
    # objectives, search indicators, pings, rewards or their coordinates.
    geo=(GAME/'scripts/city_raid/city_geo.gd').read_text(encoding='utf8')
    for key,r,t in [('R_IN',300.,2),('R_MID',600.,1)]:
        assert float(re.search(key+r'\s*:=\s*([\d.]+)',geo)[1])==r
        color=np.array(TIER[t],'f')
        z,x=np.ogrid[-959:960:2,-959:960:2]
        keep=np.abs(np.hypot(x,z)-r)<3.2
        core=a[544:1504,544:1504]
        core[keep]=np.rint(color*.85+core[keep]*.15).astype('u1')


def write(dist,park,lots,bridges,hf):
    chart=Package('coast')
    img=base(chart)
    src=Atlas()
    core(img,src)
    residential(img,chart)
    resort(img)
    for key in chart.head['sky']:
        rail_line(img,chart.read('sky.'+key,3)[:,::2])
    chart.file.close()
    skypark(img)
    south(img,dist,park,lots,bridges,hf)
    train=(GAME/'scripts/city_coast/co_train.gd').read_text(encoding='utf8')
    stations=re.findall(r'Vector2\(([-0-9.]+),\s*([-0-9.]+)\),\s*"[^"]+駅"',train)
    assert len(stations)==5
    for x,z in stations:
        point=(float(x),float(z))
        oval(img,point,10.,RAIL)
        oval(img,point,6.,(252,239,188))
    master=Image.fromarray(img)
    master.save(CACHE/'districts.webp',quality=94,method=6)
    draw_zones(img)
    # Quantise only after coverage has been filtered, so no isolated dark
    # pixels displace narrow roads or cause the rings to break at a diagonal.
    raid=Image.fromarray(img).resize((1024,1024),Image.Resampling.BOX)
    # Reserve sparse location colours; area-based quantisers favour the sea.
    reserve=[*TIER,RAIL,(252,239,188),GOLD,(216,103,67),(237,152,158),MINT,(174,118,63)]
    key=raid.quantize(128,dither=Image.Dither.NONE)
    key.putpalette(key.getpalette()[:384]+[v for c in reserve for v in c])
    raid=raid.quantize(palette=key,dither=Image.Dither.NONE).convert('RGB')
    # The game now uses _tasks/worldmap/bake_sheets.py. This sheet is only for review.
    out=CACHE/'coast-chart.webp'
    raid.save(out,lossless=True,method=6)
    raid.resize((672,672),Image.Resampling.LANCZOS).save(CACHE/'chart-probe.png')
    for pos in [(1470,-580),(1832,-241)]:
        x,z=pixel(pos)
        assert tuple(img[z,x])==GOLD,(pos,img[z,x])
    for x,z in [(1470,-580),(1832,-241),(1140,-240.5),(1656,1280),(960,1196),(1248,1949.5)]:
        sample=np.array(raid.getpixel((int((x+2048)//4),int((z+2048)//4))))
        assert sample[0]>145 and sample[1]>124,(x,z,sample)
    for x,z in stations:
        u,v=pixel((float(x),float(z)))
        assert img[v,u][0]>240,(x,z)
    print('Travel map',len(lots),'sites',out.stat().st_size,'bytes')


if __name__=='__main__':
    import lots
    import bridges
    from mesh import City
    from shore import PAD
    r=lots.roads()
    dist,_,park,_=lots.fields(r)
    parcels,_,_=lots.town(r,dist,park)
    f=Archive(ART/'hb_city.bin')
    _,_,w,h,step=f.head['ext']
    hf=f.array('dem',int(w/step)+1,'<u2').astype('f')*.01
    local=hf[PAD[0][0]:-PAD[0][1],PAD[1][0]:-PAD[1][1]]
    assert local.shape==(81,241)
    spans=bridges.connect(City(),local)
    write(dist,park,parcels,spans,hf)
