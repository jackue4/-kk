"""Material transfers for the original toy racers, air traffic, cargo
and fruit. UVs for specials are retained, text and marks are replaced.
"""
from machi import *
import cv2

def kit():
    src=Image.open(P/'cl_rides.webp').convert('RGB')
    q=Image.new('RGB',(1024,1024),'#ffc963')
    for j,(slot,amount,col) in enumerate([
            (54,.64,'#9e5ac9'),(54,.69,'#eb2452'),(54,.63,'#11bfba'),(54,.75,'#204eae'),
            (38,.44,'#df8531'),(38,.31,'#df8531'),(11,.66,'#f08334'),(11,.69,'#f53781'),
            (54,.78,'#d8382e'),(47,.84,'#f6bd34'),(47,.76,'#426cd8')]):
        x=j%4*256
        y=j//4*256
        im=src.crop((x,y,x+256,y+256))
        p=np.asarray(carbon(im,slot,amount),np.float32)
        contrast=p.max(2)-p.min(2)
        lit=p.max(2,keepdims=True)/255.
        rgb=np.frombuffer(bytes.fromhex(col[1:]),dtype=np.uint8)
        # Pearlescent paint in the coloured panels, separate from trim.
        paint=np.clip((contrast-40.)/58.,0.,1.)[:,:,None]
        panels=lit*rgb+(lit**3)*np.array([3.,7.,16.])
        ds=.47 if j in [6,7] else .36
        p+=paint*ds*(panels-p)
        im=Image.fromarray(np.uint8(np.clip(p,0,255)))
        d=ImageDraw.Draw(im)
        if j==5:
            a=Image.new('RGB',(80,18),SUN)
            label(a,(6,3,68,12),'低 速',NAVY,JAP)
            im.paste(a.transpose(Image.Transpose.ROTATE_180),(150,118))
            a=Image.new('RGB',(46,49),'#175198')
            label(a,(4,7,38,32),'04',WHITE,SANS)
            im.paste(a.transpose(Image.Transpose.ROTATE_270),(98,210))
        if j in [6,7]:
            a=Image.new('RGB',(95,35),CREAM)
            label(a,(13,7,67,24),'C • 08' if j==6 else 'S • 16',NAVY,SANS)
            im.paste(a.transpose(Image.Transpose.ROTATE_270),(5,161))
            # Small mon at the seam of the hood in place of the old mascot.
            d.ellipse((171,165,221,211),NAVY,WHITE,3)
            star(d,196,188,18,SUN,5)
            for u,v,r in [(83,183,18),(105,204,19),(122,187,17)]:
                d.ellipse((u-r,v-r,u+r,v+r),col)
                star(d,u,v,r*.84,CREAM)
        q.paste(im,(x,y))
    # A flat decal sheet in the old rides atlas has an empty fourth row
    # and one free third-row cell. Fit the smaller UV islands there.
    src=Image.open(P/'cl_minis.webp').convert('RGB')
    for j,slot in enumerate([58,8,11,32,24,56,33,57,47]):
        x=j%4*128
        y=j//4*128
        im=carbon(src.crop((x,y,x+128,y+128)),slot,.83)
        if j<3:
            d=ImageDraw.Draw(im,'RGBA')
            d.rectangle((2,2,125,125),outline=(224,208,185,120),width=2)
        if j==6:
            d=ImageDraw.Draw(im)
            d.rectangle((69,16,115,34),'#eac992')
            label(im,(73,18,38,13),'青果',NAVY,JAP)
        q.paste(im,(j*128,768) if j<8 else (768,512))
    q.save(ART/'hb_cargo.png')
    q.save(CACHE/'cargo.jpg',quality=94,subsampling=0)

def aggregate():
    noise=np.random.default_rng(10571)
    src=np.array(Image.open(P/'hr_ground.png').convert('RGBA')).astype('f')/255.
    grain=read(0,(512,512))[:,:,3]
    fine=read(1,(512,512),2)[:,:,3]
    coarse=read(3,(512,512))[:,:,3]
    p=.37*(src[:,:,0]-.5)+.57*(grain-.5)+.35*(fine-.5)+.17*(coarse-.5)+noise.normal(0,.023,grain.shape)
    stones=np.clip(.516+(p-p.mean())*.102/p.std(),.105,.904)
    patch=(fine-.5)*.089+src[:,:,3]
    metal=np.uint8(np.clip(np.stack([stones,stones,stones,patch],2)*255.+.5,0,255))
    Image.fromarray(metal).save(ART/'hb_roadbed.png')
    # Retain the SDF for the original asphalt repairs. Preserve centreline
    # positions, modulating the strength rather than moving the tyre marks.
    r=Image.open(P/'hr_wear.png')
    alpha=r.getchannel('A')
    v=np.array(r.getchannel('L')).astype('f')
    tex=read(1,r.size,7)[:,:,3]-.5
    u=(v-127.5)/127.5
    wear=127.5+132.*u*(1.+.6*tex)
    p=Image.fromarray(np.uint8(np.clip(wear,0,255))).convert('RGB')
    p.putalpha(alpha)
    p.save(ART/'hb_ruts.png')
    # Original path is a rectangular-ended signed distance field. Refit the
    # ends with rounded stone shoulders, avoid the hard black end stripe.
    a=np.array(Image.open(P/'walk_lane.png').convert('RGB')).astype('f')/255.
    yy,xx=np.mgrid[:512,:256].astype('f')
    x=86.+(xx+.5)*(28./256)
    d=6.+(yy+.5)*(56./512)
    field=(a[:,:,0]-.5)/.32
    rows=np.flatnonzero(field.max(1)>.812)
    left=[];right=[]
    for i in rows:
        q=np.flatnonzero(field[i]>0)
        left.append(x[i,q[0]]-field[i,q[0]])
        right.append(x[i,q[-1]]+field[i,q[-1]])
    for slot,mask,depth in [(0,d<20.,d-16.627),(-1,d>56.,60.692-d)]:
        slope=(left[6]-left[0])/(d[rows[6],0]-d[rows[0],0]) if slot==0 else (left[-1]-left[-7])/(d[rows[-1],0]-d[rows[-7],0])
        piece=x-(d-d[rows[slot],0])*slope
        tail=np.minimum(piece-left[slot],right[slot]-piece)
        r=1.26
        side=np.maximum(r-tail,0.)
        end=np.maximum(r-depth,0.)
        fd=r-np.hypot(side,end)-np.minimum(np.maximum(r-tail,r-depth),0.)
        weight=np.clip((2.49-depth)*2.,0.,1.)*mask
        field+=(fd-field)*weight
    a[:,:,0]=(field*.32+.5).clip(0,1)
    # Give warm lamps and the fish tank a slightly longer throw at the sill.
    a[:,:,1:]*=1.12
    Image.fromarray(np.uint8(np.clip(a*255.+.5,0,255))).save(ART/'hb_passage.png')
    print('road grain',round(stones.std(),4),'tyre wear',round(float(wear.std()),3),'aisle',len(rows))
if __name__=='__main__':
    kit()
    aggregate()
