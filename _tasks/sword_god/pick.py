# 挑几张拼一张：pick.py <前缀> <列数> <单格宽> <序号,序号…|起-止-步>
import sys,glob
from PIL import Image
pre,c,w,sel=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]),sys.argv[4]
fs=sorted(f for f in glob.glob('_shots/preview/'+pre+'*.jpg'))
if '-' in sel:
    a,b,s=[int(x) for x in sel.split('-')]; ix=range(a,min(b,len(fs)),s)
else: ix=[int(x) for x in sel.split(',')]
ims=[Image.open(fs[i]).convert('RGB') for i in ix if i<len(fs)]
h=int(w*ims[0].height/ims[0].width)
o=Image.new('RGB',(w*c,h*((len(ims)+c-1)//c)))
for i,x in enumerate(ims): o.paste(x.resize((w,h)),(i%c*w,i//c*h))
o.save('_shots/preview/pick.jpg',quality=87); print(len(fs),o.size,[fs[i][-10:-4] for i in ix if i<len(fs)])
