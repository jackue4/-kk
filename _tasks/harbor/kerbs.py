"""Anti-aliased signed kerb distances for the rendered single-player city.

The grid is exactly the one captured by --hb-blocks, after the map applies its
district patches. Red = road distance in 4 cm increments, positive inside.
SCN-12: inside the ring road (and the blocks it cuts) the distances come from the
set-out line in _tasks/city_hero/kerb_plan.json, exact, so straight kerbs are straight;
in the two Sakuragaoka blocks from the street layout (machi_blocks).
Green = the existing building clearance, verbatim. This replaces GPU gmap
only. Leave the original R/G road and navigation queries untouched.
"""
from center import Atlas,ART,CACHE,np,cv2,Image
from mesh import Pack
from statistics import NormalDist
import math,sys,os
sys.path.append(os.path.normpath(os.path.dirname(os.path.abspath(__file__))+'/../city_hero'))
import kerb_design as KD

# The closed districts (CE-01, city_ext/ce_zones.gd) clear the road inside their own site only, so the two wide streets
# that used to run into each leave a 3 m bay in the kerb. No street there any more: carry the pavement straight across.
BAYS=[(704,-496,736,-493),(704,-707,736,-704),(-736,493,-704,496),(-736,704,-704,707)]

def ironwork(src,dist):
    """Match existing ground hardware in the two flagship meshes to the fitted kerbs.
    Keep a small record of contiguous vertex groups, not another pair of hero meshes.
    The runtime checks the source lengths and both ends before applying a group.
    """
    from center import GAME,struct
    from gardens import elevation
    import gzip,json
    shifts=[(-61.,.4,-61.46,-.43),(62.,-3.6,62.,-4.77),(-2.,-9.5,-3.14,-10.1),(-12.,30.,-11.63,28.67)]
    moves={}
    for file,lod in (('hero','l'),('hero_d','d')):
        tag='c0_0'+lod
        with (GAME/f'content/map_shibuya/data/{file}.bin').open('rb') as f:
            assert f.read(4)==b'MCH1'
            h=json.loads(f.read(struct.unpack('<I',f.read(4))[0]))
            b=next(r for r in h['blocks'] if r[0]==tag+'.pos')
            f.seek(b[1],1)
            a=np.frombuffer(gzip.decompress(f.read(b[2])),'<f4').reshape(-1,3)
        runs=[]
        for x,z,tx,tz in shifts:
            group=np.where((np.hypot(a[:,0]-x,a[:,2]-z)<.381)&(abs(a[:,1])<1.25))[0]
            n=len(group)
            assert n in (7,145,165) and group[-1]-group[0]+1==n
            pts=a[group][:,[0,2]]
            def clearance(xz):
                return cv2.remap(dist,(xz[:,None,:]+1023.5).astype('f'),None,cv2.INTER_LINEAR).ravel()
            end=pts+[tx-x,tz-z]
            gap=clearance(end)
            # All rim vertices clear both the yellow guide path and the gutter strip.
            assert (gap.min()>.61 or np.min(abs(gap+KD.STRIP))>.207),(tag,tx,tz,gap.min(),gap.max())
            y=elevation(src.elev,np.array([x,z]))
            y1=elevation(src.elev,np.array([tx,tz]))
            runs.append([int(group[0]),n,x,z,tx-x,float(y1-y),tz-z])
        moves[tag]=[len(a),runs]
    print('moved drain covers',len(shifts),'x',len(moves),'LODs')
    return moves

def machi_blocks(sd,x,z,own):
    """South of the ring road the two Sakuragaoka blocks are set out in city_machi/layout.py; their own
    street meshes follow that contour. Use the same contour here, so the ground kerb meets the mesh kerb
    and does not step along with the 1 m raster."""
    from importlib import util
    here=os.path.normpath(os.path.dirname(os.path.abspath(__file__))+'/../city_machi')
    was=sys.path[:]
    spec=util.spec_from_file_location('machi_layout',here+'/layout.py')      # another tool folder also has a layout.py
    LY=util.module_from_spec(spec)
    spec.loader.exec_module(LY)
    sys.path[:]=was
    for zone in (LY.zone_a(),LY.zone_d()):
        b=zone.box
        q=(x>b[0]+2.6)&(x<b[2]-2.6)&(z>b[1]+2.6)&(z<b[3]-2.6)&~own
        sd[q]=-LY.bil(zone.true,x[q],z[q],b[0],b[1],LY.S)

def plain_islands(sd):
    """Very small traffic islands have no walkable interior. Avoid drawing a tiny loop."""
    _,label,stat,_=cv2.connectedComponentsWithStats(np.uint8(sd<-KD.STRIP))
    small=stat[:,4]<20
    small[0]=False
    sd[small[label]]=.6-KD.STRIP
    return sd

def generate():
    src=Atlas()
    ground=src.ground
    assert ground.shape==(2048,2048,4)
    area=ground[:,:,1].astype('f')/255.
    for x0,z0,x1,z1 in BAYS:
        area[z0+1024:z1+1024,x0+1024:x1+1024]=0
    # The linear approximation d = coverage - 1/2 holds at a perpendicular
    # pixel crossing only. Fit an antialiased half-plane in a 7x7 neighbourhood.
    # Inverse of the Gaussian step response gives distances independent of slope.
    sigma=.969
    blur=cv2.GaussianBlur(area,(9,9),sigma,borderType=cv2.BORDER_REPLICATE)
    nd=NormalDist(0,math.hypot(sigma,1/math.sqrt(12)))
    lut=np.array([nd.inv_cdf((j+.5)/65536) for j in range(65536)],'f')
    near=lut[np.uint16(np.rint(blur*65535))]
    # Most streets run along integer axes, for which area samples are hard
    # 0/1 at the pixel centres. Calibrate the discrete filter response in m/m
    # using the robust local median, excluding junctions from the fit.
    dy,dx=np.gradient(near)
    fit=(abs(near)<.74)&(np.hypot(dx,dy)>.55)
    near/=np.median(np.hypot(dx,dy)[fit])
    # Use the coarser distance transform for pavement and the road interior.
    inside=np.uint8(area>=.5)
    d=cv2.distanceTransform(inside,cv2.DIST_L2,5)-cv2.distanceTransform(1-inside,cv2.DIST_L2,5)
    d=d-np.sign(d)*.48
    far=cv2.GaussianBlur(d,(7,7),.83)
    k=np.clip((abs(near)-1.47)/1.76,0,1)
    sd=(near*(1-k)+far*k)
    g=np.arange(2048)-1023.5
    x,z=np.meshgrid(g,g)
    own=KD.owns(x,z)
    sd[own]=KD.distance(x[own],z[own])
    machi_blocks(sd,x,z,own)
    sd=plain_islands(sd)
    out=np.dstack((np.uint8(np.clip(np.round(sd*25+128),0,255)),ground[:,:,2]))
    pack=Pack()
    pack.head.update(covers=ironwork(src,(out[:,:,0].astype('f')-128.)/25.),source=src.digest,tile=960,pad=2,size=964,ppm=25)
    for j in range(4):
        x,z=62+(j%2)*960,62+(j//2)*960
        tile=out[z:z+964,x:x+964]
        pack.put(str(j),tile,'u1')
    # Long stripes use exactly the same distances on either side of a tile seam.
    b=sum(len(q[1]) for q in pack.b)
    active=abs(sd)<.82
    gy,gx=np.gradient((out[:,:,0].astype('f')-128.)/25.)
    print('verge',b,'bytes, near gradient p10/50/90',np.percentile(np.hypot(gx,gy)[active],[10,50,90]).round(3))
    assert abs(np.median(np.hypot(gx,gy)[active])-1)<.1
    pack.save(ART/'hb_kerb.bin')
    print('coverage',np.mean(inside),'smoothed',np.mean(sd>0),'delta m2',round(np.sum(np.clip(.5+sd,0,1)-area)))
    ss=cv2.resize((out[984:1064,984:1064,0].astype('f')-128)/25.,(1160,1160),interpolation=cv2.INTER_LINEAR)
    pic=np.zeros((1160,1160,3),dtype='u1')
    pic[:]=[121,115,110];pic[(ss>0)]=[78,81,95];pic[(abs(ss+.096)<.1)]=[190,193,180]
    pic[(abs(ss+KD.STRIP)<.17)]=[240,183,86];pic[(abs(ss-.46)<.062)]=[226,169,56]
    Image.fromarray(pic).save(CACHE/'kerbs.png')
if __name__=='__main__':
    generate()
