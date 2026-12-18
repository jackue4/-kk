"""拼联系表：python sheet.py <输出名> <列数> <宽> 图1 图2 …（_shots/preview 下的名字，可带通配）"""
import sys, glob, os
from PIL import Image
d='_shots/preview/'; out,col,w=sys.argv[1],int(sys.argv[2]),int(sys.argv[3]); fs=[]
for a in sys.argv[4:]: fs+=sorted(glob.glob(d+a+'.jpg'))
ims=[Image.open(f).convert('RGB') for f in fs]; h=int(w*ims[0].height/ims[0].width)
S=Image.new('RGB',(w*col,h*((len(ims)+col-1)//col)))
for i,m in enumerate(ims): S.paste(m.resize((w,h)),(i%col*w,i//col*h))
S.save(d+out+'.jpg',quality=88); print(len(ims),S.size)
