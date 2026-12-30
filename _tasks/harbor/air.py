"""Mineral grain, surface weathering and chipped paint. Sky is generated in anime_sky.py."""
from elevation import ART
import cv2
import numpy as np
from PIL import Image


def streets():
    rng = np.random.default_rng(8843)
    w=512
    y,x=np.indices((w,w),np.float32)
    def n(f):
        return cv2.remap(rng.normal(size=(f,f)).astype('f'),x*f/w,y*f/w,cv2.INTER_CUBIC,borderMode=cv2.BORDER_WRAP)
    grit=n(370)*.103+n(213)*.047+n(82)*.043+n(27)*.027+n(7)*.019
    worn=np.clip(.40+n(12)*.12+n(36)*.08+n(150)*.105+grit*.7,0,1)
    # R mineral mix, G road surface changes, B worn paint and vertical run-off.
    a=.50+grit+.06*((grit>.11)*1.0)-.11*(grit<-.14)
    b=.50+n(4)*.135+n(8)*.076+n(24)*.053+n(76)*.030
    return np.clip(np.stack([a,b,worn],axis=-1)*255,0,255).astype('uint8')


if __name__=='__main__':
    ART.mkdir(exist_ok=True,parents=True)
    Image.fromarray(streets()).save(ART/'hb_grain.png')
