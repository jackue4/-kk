"""One solid glTF primitive per prop. Six chamfered panels and round hardware.
The stock surface atlas is shared by the nine Shibuya search props.
"""
from itertools import product
import json
from math import cos, sin, tau
from pathlib import Path
import struct

import numpy as np
from PIL import ImageColor

I = np.eye(3)
AXES = {"+x":(-I[2],I[1]), "-x":(I[2],I[1]), "+y":(I[0],-I[2]),
        "-y":(I[0],I[2]), "+z":(I[0],I[1]), "-z":(-I[0],I[1])}
QUAD = ((0,1),(1,1),(1,0),(0,0))


def unit(v):
    return v/np.linalg.norm(v)


def color(rgb):
    s = np.array(ImageColor.getrgb(rgb),float)/255.
    return np.where(s>.04045,((s+.055)/1.055)**2.4,s/12.92)


class Parts:
    def __init__(self, name, metallic=.18, roughness=.48):
        self.name,self.metal,self.rough = name,metallic,roughness
        self.pos,self.normal,self.uv,self.rgba,self.index = [],[],[],[],[]

    def patch(self, pts, normal, tint, tile=0, uv=None, gain=1.):
        nn = np.array(normal)
        if nn.ndim==1:nn = np.tile(unit(nn),(len(pts),1))
        if uv is None:uv=QUAD[:len(pts)]
        assert len(nn)==len(pts)==len(uv)
        base = len(self.pos)
        for pt,(u,v),n in zip(pts,uv,nn):
            self.pos.append(pt)
            self.normal.append(n)
            self.rgba.append([*(color(tint)*gain),1])
            self.uv.append(((tile%4 + .03+u*.94)*.25,(tile//4+.03+v*.94)*.25))
        for i in range(2,len(pts)):
            d = np.cross(pts[i-1]-pts[0],pts[i]-pts[0])
            # glTF triangles use counterclockwise winding.
            signed = np.dot(d,nn[i])
            assert abs(signed)>1.e-9,(self.name,signed,pts)
            self.index.extend((base,base+i-1,base+i) if signed>0 else (base,base+i,base+i-1))

    def box(self, center, size, tint, bevel=0., tile=0, decals=None, omit=()):
        p = np.array(center)
        h = np.array(size)*.5
        r = h-bevel
        assert np.min(r)>0
        for key,(u,v) in AXES.items():
            if key in omit:continue
            n=np.cross(u,v)
            k=p+n*h
            t=tile
            c=tint
            if decals and key in decals:
                t=decals[key]
                c='#ffffff'
            self.patch([k + (u*a+v*b)*r for a,b in ((-1,-1),(1,-1),(1,1),(-1,1))],n,c,t)
        if bevel<=0:return
        # Rounded edges are narrow facets. Small details stay single planes.
        for i,j,k in ((0,1,2),(1,2,0),(2,0,1)):
            for a,b in product((-1,1),repeat=2):
                w,t = a*I[i],b*I[j]
                m=p+r*(w+t)
                d=I[k]*r
                self.patch([m-d+w*bevel,m+d+w*bevel,m+d+t*bevel,m-d+t*bevel],
                           w+t,tint,0,gain=1.09)
        for a,b,c in product((-1,1),repeat=3):
            n=np.array((a,b,c))
            m=p+r*n
            self.patch([m+v*n*bevel for v in I],n,tint,gain=1.13)

    def decal(self, center, size, tile, side='+z', tint='#ffffff'):
        u,v = AXES[side]
        p=np.array(center)
        self.patch([p+(u*a*size[0]+v*b*size[1])*.5 for a,b in ((-1,-1),(1,-1),(1,1),(-1,1))],
                   np.cross(u,v),tint,tile)

    def bar(self, a, b, radius, tint, count=8, start=True, end=True, taper=1., tile=0, face=None):
        a,b=np.array(a),np.array(b)
        axis=unit(b-a)
        up=I[1] if abs(axis[1])<.99 else -I[2]
        u=unit(np.cross(up,axis))
        v=np.cross(axis,u)
        ring=[cos(tau*j/count)*u+sin(tau*j/count)*v for j in range(count)]
        r=[a+t*radius for t in ring]
        s=[b+t*(radius*taper) for t in ring]
        normals=[unit(t-axis*((taper-1.)*radius/np.linalg.norm(b-a))) for t in ring]
        for j in range(count):
            k=(j+1)%count
            self.patch([r[j],r[k],s[k],s[j]],[normals[j],normals[k],normals[k],normals[j]],tint,tile,
                       [(j/count,1),((j+1)/count,1),((j+1)/count,0),(j/count,0)])
        uv=[(.5+.5*np.dot(t,u),.5-.5*np.dot(t,v)) for t in ring]
        if start:self.patch(r,-axis,tint,tile,uv)
        if end:self.patch(s,axis,tint if face is None else '#ffffff',tile if face is None else face,uv)

    def save(self, folder):
        folder.mkdir(exist_ok=True,parents=True)
        # Fixed local-space contact shade under each part. Do not bake a light direction.
        pos=np.array(self.pos,dtype=np.float32)
        normals=np.array(self.normal)
        assert len(pos)<65535 and np.allclose(np.linalg.norm(normals,axis=1),1)
        col=np.array(self.rgba)
        y=(pos[:,1]-pos[:,1].min())/np.ptp(pos[:,1])
        col[:,:3]*=(.72+.28*np.clip(y*5,0,1))[:,None]
        col[:,:3]*=(1.+.15*np.minimum(normals[:,1],0.))[:,None]
        idx=np.array(self.index,dtype='<u2')
        tri=pos[idx.reshape(-1,3)]
        assert np.min(np.linalg.norm(np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0]),axis=1))>1.e-9
        data=bytearray()
        views=[]
        access=[]
        def attribute(a,t,shape,**extra):
            raw=a.tobytes()
            views.append(dict(buffer=0,byteOffset=len(data),byteLength=len(raw),target=34963 if shape=='SCALAR' else 34962))
            access.append(dict(bufferView=len(views)-1,componentType=t,count=len(a),type=shape,**extra))
            data.extend(raw)
            data.extend(b'\0'*(-len(raw)%4))
        attribute(pos,5126,'VEC3',min=pos.min(axis=0).tolist(),max=pos.max(axis=0).tolist())
        attribute(normals.astype('<f4'),5126,'VEC3')
        attribute(np.array(self.uv,dtype='<f4'),5126,'VEC2')
        attribute(np.rint(np.clip(col,0,1)*255).astype('u1'),5121,'VEC4',normalized=True)
        attribute(idx,5123,'SCALAR')
        name='hb_stock_'+self.name
        obj=dict(asset=dict(version='2.0',generator='Shibuya / search props'),
                 scene=0,scenes=[dict(nodes=[0])],nodes=[dict(name=name,mesh=0)],
                 buffers=[dict(byteLength=len(data))],bufferViews=views,accessors=access,
                 images=[dict(uri='../textures/hb_stock.png')],textures=[dict(source=0)],
                 materials=[dict(name=name,pbrMetallicRoughness=dict(baseColorTexture=dict(index=0),
                                          metallicFactor=self.metal,roughnessFactor=self.rough))],
                 meshes=[dict(name=name,primitives=[dict(attributes=dict(POSITION=0,NORMAL=1,TEXCOORD_0=2,COLOR_0=3),
                                                           indices=4,material=0)])])
        js=json.dumps(obj,separators=(',',':')).encode('ascii')
        js+=b' '*(-len(js)%4)
        out=struct.pack('<4sIIII',b'glTF',2,28+len(js)+len(data),len(js),0x4e4f534a)
        out+=js+struct.pack('<II',len(data),0x004e4942)+data
        (folder/(name+'.glb')).write_bytes(out)
        print(self.name,len(idx)//3,'tri',len(pos),'v',np.ptp(pos,axis=0).round(3),len(out),'bytes')
        return len(idx)//3
