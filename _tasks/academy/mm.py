import sys,os
from PIL import Image
names=sys.argv[2:]; W=int(os.environ.get('W','640')); C=int(os.environ.get('C','2'))
ims=[Image.open('_shots/preview/%s.jpg'%n).convert('RGB') for n in names]
ims=[i.resize((W,int(i.size[1]*W/i.size[0])),Image.LANCZOS) for i in ims]
h=max(i.size[1] for i in ims); R=(len(ims)+C-1)//C
S=Image.new('RGB',(W*C,h*R))
for k,i in enumerate(ims): S.paste(i,((k%C)*W,(k//C)*h))
S.save(sys.argv[1],quality=88)
