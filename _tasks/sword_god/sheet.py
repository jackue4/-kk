"""拼图：python sheet.py <前缀> [列数] [单格宽] [起] [止] → _shots/preview/sheet_<前缀>.jpg"""
import sys, glob, os
from PIL import Image, ImageDraw
pre=sys.argv[1]; col=int(sys.argv[2]) if len(sys.argv)>2 else 3; w=int(sys.argv[3]) if len(sys.argv)>3 else 640
fs=sorted(glob.glob(f'_shots/preview/{pre}*.jpg'))
if len(sys.argv)>4: fs=fs[int(sys.argv[4]):int(sys.argv[5])]
ims=[Image.open(f).convert('RGB') for f in fs]
h=int(w*ims[0].height/ims[0].width); rows=(len(ims)+col-1)//col
o=Image.new('RGB',(col*w,rows*h))
for i,im in enumerate(ims):
    im=im.resize((w,h),Image.LANCZOS); ImageDraw.Draw(im).text((4,4),os.path.basename(fs[i])[:-4].replace(pre,''),fill=(255,60,60))
    o.paste(im,(i%col*w,i//col*h))
o.save(f'_shots/preview/sheet_{pre}.jpg',quality=88); print(len(ims),o.size)
