"""Matching street hardware for the fast renderer. Dimensions of the existing
fixtures are retained. Small welds are replaced by vertex colours and curved rails
share their cross sections. No changes to the original solid shapes or anchors.
"""
import numpy as np
from mesh import Pack
from street import K, V, C, dim, fin, WHT, GRN, GRNL, IRON, REDD, arc, Z_


def green():
    g=K()
    dark=dim(GRN,.72)
    for x in (-1.551,-1.449):
        g.box((x,.012,0),(.091,1.06,.10),lo=dark,hi=dim(GRN,1.12))
    g.box((-1.5,0,0),(.27,.024,.16),lo=dark)
    g.pipe([(-1.5,.955,0),(1.5,.955,0)],.046,dim(GRN,1.18),5)
    g.pipe([(-1.5,.17,0),(1.5,.17,0)],.028,GRN,4)
    points=[(-1.17,.50,0),(-1.03,.73,0),(-.72,.882,0),(-.32,.896,0),
            (-.166,.831,0),(-.08,.624,0),(.031,.855,0),(.221,.901,0),
            (.724,.747,0),(1.023,.484,0),(1.168,.166,0)]
    g.pipe(points,.019,GRN,3)
    g.pipe([(-1.5,.515,0),(-.493,.515,0),(-.41,.42,0),(-.41,.177,0)],.019,GRN,3)
    g.pipe([(-.183,.173,0),(-.183,.396,0),(-.106,.47,0),(1.495,.47,0)],.019,GRN,3)
    return fin(g,.14,.78)


def white():
    g=K()
    path=[(-.97,0,0),(-.97,.26,0),(-.97,.6,0),(-.97,.89,0),(-.932,.982,0),
          (-.84,1.02,0),(-.48,1.02,0),(.48,1.02,0),(.84,1.02,0),(.932,.982,0),
          (.97,.89,0),(.97,.6,0),(.97,.26,0),(.97,0,0)]
    g.pipe(path,.038,[GRNL,WHT,GRNL,GRNL,GRNL,WHT,GRNL,WHT,GRNL,GRNL,GRNL,WHT,GRNL],4)
    g.pipe([(-.97,.56,0),(.97,.56,0)],.023,WHT,3)
    for x in (-.97,.97):
        g.lathe((x,0,0),[(.078,0),(.043,.03)],5,dim(GRNL,.8),caps=(False,False))
    return fin(g,.12,.80)


def scarlet():
    g=K()
    for x in (-.5,.5):
        g.lathe((x,0,0),[(.08,0),(.043,.031),(.043,.28),(.043,.5),(.043,.79),(.025,.835)],
                5,[REDD,REDD,WHT,REDD,dim(REDD,1.25)],caps=(False,True))
    g.pipe([(-1+i*.4,.74,0) for i in range(6)],.033,[WHT,REDD,WHT,REDD,WHT],4,caps=True)
    g.pipe([(-1,.4,0),(1,.4,0)],.022,WHT,4)
    return fin(g,.12,.80)


def crook():
    g=K()
    brighter=dim(IRON,1.43)
    g.lathe((0,0,0),[(.19,0),(.19,.061),(.138,.12),(.138,.62),(.074,.84),(.047,3.56)],
            6,[IRON,brighter,IRON,brighter,IRON],caps=(False,False))
    g.pipe(np.concatenate([[(0,3.5,0)],arc((0,3.74,.4),.4,180,0,6,Z_)]),.038,IRON,4)
    g.pipe([(0,3.18,.04),(0,3.47,.282),(0,3.61,.092)],.019,brighter,3)
    g.lathe((0,3.45,.8),[(.328,0),(.34,.048),(.172,.151),(.061,.238),(.057,.328)],
            7,[brighter,IRON,IRON,IRON],caps=(False,True))
    g.lathe((0,3.45,.8),[(.077,-.123),(.19,-.066),(.246,.022)],
            6,C(1.,.941,.79,.723),caps=(True,False))
    return fin(g)


def store(pack: Pack):
    for name,fn in [('guard_green',green),('guard_wg',white),('guard_rw',scarlet),('streetlamp',crook)]:
        arrays=fn().weld()
        p,n,uv,l,c,idx=arrays
        triangles=idx.reshape(-1,3)
        tri=p[triangles]
        area=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        front=(area*n[triangles].mean(1)).sum(axis=1)<-1.e-8
        assert np.mean(front)>.98
        assert np.max(np.abs(np.linalg.norm(n,axis=1)-1))<.002
        pack.mesh('street.'+name,(*arrays[:-1],triangles[front].ravel()))
        print(name,int(front.sum()),np.ptp(p,axis=0).round(3))
