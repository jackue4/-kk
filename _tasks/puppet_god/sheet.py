"""拼图：python sheet.py <输出名> <列数> <单格宽> <前缀或通配>...  （从 _shots/preview 取）"""
import sys,glob,os
from PIL import Image,ImageDraw
d=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..','..','_shots','preview')
out,cols,w=sys.argv[1],int(sys.argv[2]),int(sys.argv[3])
fs=[]
for p in sys.argv[4:]: fs+=sorted(glob.glob(os.path.join(d,p+'.jpg')))
ims=[Image.open(f).convert('RGB') for f in fs]
h=int(w*ims[0].height/ims[0].width)
s=Image.new('RGB',(w*cols,h*((len(ims)+cols-1)//cols)))
dr=ImageDraw.Draw(s)
for i,m in enumerate(ims):
    x,y=(i%cols)*w,(i//cols)*h
    s.paste(m.resize((w,h)),(x,y)); dr.text((x+w-150,y+4),os.path.basename(fs[i])[:-4],fill=(0,0,0))
s.save(os.path.join(os.path.dirname(os.path.abspath(__file__)),'_out',out+'.jpg'),quality=88); print(len(ims),s.size)
