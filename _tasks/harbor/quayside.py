"""Project the permanent homes into the long-range coastal pass.

Keep the real base mesh and colours of each lot, even long after the close mesh
has left the mobile view. Never invent buildings or add physics from this pass.
"""
from mesh import ART
from outskirts import Archive
import numpy as np


def hamlet(pos,normal,data,triangles):
    a=Archive(ART/'hb_hama.bin')
    houses=walls=roofs=trim=0
    for q,base,_,__,n in a.head['pieces']:
        p=a.array(q+'.pos')[:n]
        normals=a.array(q+'.nrm')[:n]
        tag=a.array(q+'.mix',2)[:n]
        t=a.array(q+'.idx',3,'<i4')[:base//3]
        surface=tag[:,0].astype('i')
        # Remove implements, rooftop panels and 23 cm fascia strips.
        # Preserve the flat buildings' visible parapets.
        wall=surface>=1000
        top=((surface>=36)&(surface<=39))|(surface==53)
        flank=surface==54
        t=t[(wall|top|flank)[t[:,0]]]
        if not len(t):continue
        assert np.all(np.ptp(tag[t],1)==0)
        walls+=int(wall[t[:,0]].sum())
        roofs+=int(top[t[:,0]].sum())
        trim+=int(flank[t[:,0]].sum())
        keys,mapping=np.unique(t.ravel(),return_inverse=True)
        pigments=tag[keys,1].astype('i')[:,None]
        rgb=((pigments>>np.int32([16,8,0]))&255).astype('f')/255.
        # Fractional UV payloads have a guard band at both ends, preserving
        # material IDs over a large screen triangle on low-precision hardware.
        r,g,b=rgb.T
        k=np.where(wall[keys],4.,np.where(top[keys],5.,6.))
        uv=np.column_stack([k+.125+r*.75,np.round(b*31)+.125+g*.75])
        triangles.extend((mapping.reshape(-1,3)+len(pos)).tolist())
        pos.extend(p[keys].tolist())
        normal.extend(normals[keys].tolist())
        data.extend(uv.tolist())
        houses+=int(wall[t[:,0]].sum())//8
    print('Coast skyline:',houses,'lots;',walls,'walls,',roofs,'roof faces,',trim,'edges')
    assert houses>0 and walls==8*houses and roofs>=2*houses
