"""Recessed ceiling lights, display boards and bench details at both Shiosai stops.
The platform origin, direction and curved alignments are read from the actual
published line. No changes to any track, solid, platform or timetable.
"""
import numpy as np
from mesh import X,Z,ART,Geo,Pack,store_mesh,v3
from outskirts import Archive
from settle import settle

BRUSH, PLY, COVE, FLUOR, TRIM = 1,2,3,4,5
POSTER, CHART, TIMER, EXIT = 10,11,12,13
STRIP, ENAMEL, LENS, GRILLE, VENEER = 20,21,22,23,24
INK='273746'
WARM='fff4d5'
RAIL='9aaab4'
BRASS='ce9361'
PEARL='dae2df'
RED='c8392c'


def fixtures(g,f,d,u,v,side,station):
    # Parallel luminous coves in the existing three-slope roof. All points
    # are below the metal skin and above the existing passenger information.
    profile=[(0.,4.61),(3.36,3.67),(6.82,3.27),(8.56,3.84)]
    for k,((a,y),(b,h)) in enumerate(zip(profile,profile[1:])):
        pts=[v3(v*a-u*23.46,y-.238),v3(v*a+u*23.46,y-.238),
             v3(v*b+u*23.46,h-.238),v3(v*b-u*23.46,h-.238)]
        g.quad(*pts[::-1],COVE,'c4c6bc' if k!=2 else 'a88165',(46.92,b-a))
        mark=np.array(v3(v*b,h-.318))
        f.beam(mark+np.array(v3(-23.51*u,0.)),mark+np.array(v3(23.51*u,0.)),.078,INK,.086,BRUSH)
    for j in range(8):
        x=j*5.7-19.95
        center=u*x+v*5.25
        # Clear the lamp housing. An opal rib separates two fluorescent tubes.
        for i in (-1.,1.):
            g.box(center+v*(i*.058),u,4.212,.062,2.905,2.944,FLUOR,'f8f7eb',bot=True)
            f.box(center+v*(i*.113),u,4.445,.046,2.9,2.963,BRUSH,INK,bot=True)
            f.box(center+u*(i*2.151),u,.128,.258,2.882,2.99,BRUSH,RAIL,bot=True)
        f.box(center,u,4.501,.032,2.901,2.933,BRUSH,INK,bot=True)
        if j%2==1:
            p=u*x+v*6.31
            f.box(p,u,.845,.471,3.004,3.128,GRILLE,RAIL,bot=True)
            f.box(p-v*.224,u,.912,.056,2.997,3.061,BRUSH,INK,bot=True)
        # Narrow rail above the tracks, out of the car and pantograph envelope.
        e=u*x+v*3.77
        g.box(e,u,5.67,.137,3.312,3.421,BRUSH,INK,bot=True)
        g.box(e,u,4.961,.066,3.297,3.315,FLUOR,'ffeeb3',bot=True)
    for s in (-21.,-14.,-7.,0.,7.,14.,21.):
        p=u*s+v*7.26
        g.box(p,u,.333,.359,1.952,2.053,BRUSH,'a6b3bc')
        g.box(p,u,.343,.358,.244,.305,BRUSH,INK)
        f.box(p+v*.268,u,.076,.084,.311,3.34,BRUSH,'707f90')
        for dx in (-1,1):
            f.box(p+u*.16*dx,u,.028,.36,1.93,2.28,BRUSH,RAIL)
        if abs(s)==14. and np.sign(s)==-side:
            # Emergency intercom within the existing pillar envelope.
            p-=v*.205
            f.box(p,u,.27,.15,1.031,1.59,BRUSH,'e0b024')
            f.box(p-v*.083,u,.229,.033,1.127,1.473,BRUSH,RED)
            d.box(p-v*.109,u,.113,.031,1.263,1.393,LENS,RED)
            d.box(p-v*.091,u,.241,.021,1.491,1.542,FLUOR,'ffc646')
    for side_x in (-10.5,10.5):
        # Two original tourism prints, one above each bench.
        k=side_x
        box=u*k+v*7.833
        g.box(box,u,4.646,.147,1.142,3.033,BRUSH,INK,bot=True)
        g.wall(box+u*2.27-v*.079,box-u*2.27-v*.079,1.192,2.988,POSTER)
        f.box(box+v*(-.164),u,4.45,.098,3.006,3.069,FLUOR,WARM,bot=True)
        for a in (-1,1):
            f.box(box+u*(2.294*a)-v*.076,u,.057,.061,1.156,3.005,BRUSH,RAIL)
        seat=g
        mid=u*k+v*6.67
        seat.box(mid-v*.302,u,3.87,.074,.391,.498,BRUSH,'43535e',bot=True)
        for i in range(5):
            p=mid+u*((i-2)*.738)
            seat.box(p-v*.057,u,.699,.495,.552,.616,PLY,'bb905f')
            seat.box(p+v*.154,u,.719,.158,.594,1.051,ENAMEL,'6fadc2')
            seat.wall(p+u*.336+v*.07,p-u*.336+v*.07,.694,.984,VENEER,'d6b893')
            f.box(p+v*.163,u,.708,.216,1.041,1.079,BRUSH,PEARL)
            for r in (-1,1):
                d.box(p+u*(r*.271)-v*.298,u,.026,.04,.561,.589,BRUSH,RAIL)
        for dx in (-1.81,-.603,.603,1.81):
            arm=mid+u*dx
            f.box(arm-v*.014,u,.085,.498,.775,.835,BRUSH,RAIL,bot=True)
            f.box(arm-v*.014,u,.086,.46,.833,.857,PLY,'724638')
    # A backlit bilingual strip route map. Preserve the existing emergency,
    # destination and exit positions at each end of the station.
    panel=u*3.42+v*7.629
    g.box(panel,u,4.66,.133,1.219,2.557,BRUSH,INK,bot=True)
    g.wall(panel+u*2.29-v*.073,panel-u*2.29-v*.073,1.274,2.507,CHART)
    for dx in (-1.81,1.81):
        f.box(panel+u*dx,u,.069,.087,.914,3.196,BRUSH,RAIL)
    # The cross-platform timer is a metre away from the nearest existing
    # crossbar. The indicator faces are separated from the enclosure.
    center=-u*5.07+v*5.67
    g.box(center,u,.18,3.036,2.303,2.915,BRUSH,INK,bot=True)
    for sign in (-1,1):
        p=center+u*(sign*.097)
        g.wall(p+v*(1.476*sign),p-v*(1.476*sign),2.331,2.882,TIMER)
        f.box(center+v*(1.214*sign),u,.058,.078,2.876,3.324,BRUSH,INK)
        f.box(center+v*(1.545*sign),u,.201,.083,2.302,2.917,ENAMEL,'14bea9',bot=True)
    f.box(center,u,.089,2.846,2.274,2.298,FLUOR,WARM,bot=True)
    # Recessed skirting below the line that passengers cross. The station
    # coping itself is still the existing raised, walkable edge.
    for k in (-19.42,-7.78,7.78,19.42):
        s=u*k+v*3.776                 # SCN-11 离站台板外沿 3 厘米
        f.box(s,u,5.19,.016,-.245,-.13,BRUSH,INK)
        f.box(s-v*.014,u,4.93,.021,-.213,-.168,STRIP,WARM)
    for k in (-17,-11,11,17):
        s=u*k+v*3.78
        d.box(s,u,2.33,.018,-1.069,-.38,GRILLE,'47617c')
        d.box(s-v*.019,u,2.431,.046,-.391,-.333,BRUSH,RAIL)


def bake():
    archive=Archive(ART/'hb_city.bin')
    mid=np.mean([archive.array('path%d'%k) for k in range(2)],axis=0)
    assert len(mid)==604
    data=Pack()
    data.head['platforms']=[]
    for i,index in enumerate([29,574]):
        ends=mid[index+np.array([-23,23]),:][:,[0,2]]
        c=(mid[index,::2]+ends.mean(0))*.5
        t=ends[1]-ends[0]; t/=np.linalg.norm(t)
        b=mid[index,1]-.284+1.36
        g,f,d=Geo(),Geo(),Geo()
        for side in (-1,1):
            fixtures(g,f,d,X*side,Z*side,side,i)
        settle([g,f,d])
        arrays=[o.arrays() for o in (g,f,d)]
        group=Geo()
        group.extras.extend(arrays)
        mesh=group.arrays()
        p=mesh[0]
        # Nothing projects into the walking area between the tactile strip
        # and existing seat front below the lowest sign.
        inside=(p[:,1]>.01)&(p[:,1]<2.24)&(abs(p[:,2])<6.30)
        assert not np.any(inside)
        assert np.max(abs(p[:,0]))<=23.565 and np.min(p[:,1])>=-1.1
        key='stop%d'%i
        store_mesh(data,key,mesh)
        data.head['platforms'].append([key,float(c[0]),float(b),float(c[1]),float(t[0]),float(t[1]),
                                       len(arrays[0][4]),len(arrays[0][4])+len(arrays[1][4]),
                                       len(arrays[0][0])+len(arrays[1][0])])
        print(i,'station',c,t,b,[len(m[4])//3 for m in arrays],'triangles')
    from pavilions import append_halls
    append_halls(data,archive)
    print('platforms',data.save(ART/'hb_platform.bin'))


if __name__=='__main__':bake()
