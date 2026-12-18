import cv2,sys,numpy as np
o=sys.argv[1]; c=int(sys.argv[2]); w=int(sys.argv[3]); ims=[cv2.imdecode(np.fromfile(p,np.uint8),1) for p in sys.argv[4:]]
h=int(w*ims[0].shape[0]/ims[0].shape[1]); ims=[cv2.resize(i,(w,h),interpolation=cv2.INTER_AREA) for i in ims]
while len(ims)%c: ims.append(np.zeros_like(ims[0]))
cv2.imencode('.jpg',np.vstack([np.hstack(ims[i:i+c]) for i in range(0,len(ims),c)]),[1,88])[1].tofile(o)
