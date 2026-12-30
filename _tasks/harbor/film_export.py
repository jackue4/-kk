"""Assemble only real 30 Hz Godot frames, without frame interpolation or cut overlays.
One or more --roll capture folders may be supplied in order. Later folders replace
earlier takes of matching shots after a retake.
"""
from pathlib import Path
import argparse
import json
import os
import re
import subprocess
import tempfile
import cv2
import imageio_ffmpeg
import numpy as np
from elevation import CACHE

CHAPTERS={'ridge':'山海线','cross':'涩谷站前','breeze':'风庭公园','sanctum':'林苑',
          'sunhill':'南丘','circle':'乐园与滨海','ruri':'双坡花园','hama':'浜町与海风','torii':'潮见岛','yacht':'归帆','gold':'灯火初上','wet':'雨夜'}
# Keep the edit list in one place. A partial re-take may omit earlier scenes.
_shots=Path(__file__).with_name('film.gd').read_text(encoding='utf8').split('const SHOTS := [',1)[1].split('\n]',1)[0]
ORDER=re.findall(r'^\s*\["([a-z0-9_]+)",',_shots,re.M)
assert len(ORDER)==len(set(ORDER))==_shots.count('Vector3(')//4
assert set(CHAPTERS).issubset(ORDER)


def collect(folders):
    sources={}
    for folder in folders:
        index=json.loads((folder/'index.json').read_bytes())
        assert index['fps']==30 and not index['proof']
        assert sum(q['count'] for q in index['cuts'])==index['frames']
        for item in index['cuts']:
            assert item['id'] in ORDER
            sources[item['id']]=(folder,item)
    return sources


def inspect(sources):
    # Flag unexpected scene cuts, a camera inside a surface, or a stalled readback
    # within a take. Rank the largest changes for visual review.
    result=[]
    for key in ORDER:
        if key not in sources:continue
        folder,shot=sources[key]
        last=None
        score=[]
        spread=[]
        for n in range(shot['first'],shot['first']+shot['count']):
            frame=folder/f'frame_{n:05}.jpg'
            small=cv2.imdecode(np.fromfile(frame,dtype=np.uint8),cv2.IMREAD_REDUCED_GRAYSCALE_8)
            assert small is not None and small.size>3000,frame
            gray=cv2.resize(small,(144,81),interpolation=cv2.INTER_AREA)
            if last is not None:
                score.append(float(np.mean(cv2.absdiff(last,gray))))
            last=gray
            spread.append(float(gray.std()))
        rec=dict(shot=key,frames=shot['count'],first=shot['first'],file=str(folder.name),
                 min_sd=round(min(spread),2),peak_step=int(np.argmax(score))+1,
                 median=float(np.round(np.median(score),3)),peak=round(max(score),3),
                 repeated=sum(v==0 for v in score))
        result.append(rec)
        if rec['peak']>rec['median']*3 or rec['min_sd']<9 or rec['repeated']:
            print('Check',rec)
    (CACHE/'motion-review.json').write_text(json.dumps(result,indent=1),encoding='utf8')
    print('Reviewed',len(result),'cuts',sum(r['frames'] for r in result),'frames')


def encode(sources):
    cmd=[imageio_ffmpeg.get_ffmpeg_exe(),'-hide_banner','-loglevel','error','-nostdin','-nostats',
         '-f','image2pipe','-framerate','30','-c:v','mjpeg','-i','pipe:0',
         '-c:v','libx264','-pix_fmt','yuv420p','-threads','6','-preset','medium','-crf','16',
         '-vf','scale=in_range=pc:out_range=tv:out_color_matrix=bt709',
         '-color_trc','bt709','-color_primaries','bt709','-colorspace','bt709','-g','60',
         '-movflags','+faststart','-an','-metadata','title=Shibuya / Harumi Bay']
    assert set(sources)==set(ORDER)
    sz={tuple(t['size']) for _,t in sources.values()}
    assert len(sz)==1 and all(w*9==h*16 and w%2==h%2==0 and w>=1600 for w,h in sz),sz
    total=0
    chapters=[]
    for key in ORDER:
        if key in CHAPTERS:chapters.append(dict(t=round(total/30,4),title=CHAPTERS[key]))
        total+=sources[key][1]['count']
    # Write first to a new folder on the same volume as the approved preview.
    with tempfile.TemporaryDirectory(prefix='encode-',dir=CACHE) as work:
        target=Path(work)/'Shibuya.mp4'
        with subprocess.Popen(cmd+['-force_key_frames',','.join(str(t['t']) for t in chapters),str(target)],
                         stdin=subprocess.PIPE,creationflags=getattr(subprocess,'CREATE_NO_WINDOW',0)) as proc:
            for key in ORDER:
                folder,q=sources[key]
                print(key,q['count'],flush=True)
                for n in range(q['first'],q['first']+q['count']):
                    proc.stdin.write((folder/f'frame_{n:05}.jpg').read_bytes())
            proc.stdin.close()
            assert proc.wait(timeout=180)==0
        video=cv2.VideoCapture(str(target))
        assert video.isOpened() and int(video.get(cv2.CAP_PROP_FRAME_COUNT))==total
        assert (int(video.get(cv2.CAP_PROP_FRAME_WIDTH)),int(video.get(cv2.CAP_PROP_FRAME_HEIGHT))) in sz
        assert abs(video.get(cv2.CAP_PROP_FPS)-30)<.01
        for i in [0]+[int(q['t']*30) for q in chapters]+[total-1]:
            video.set(cv2.CAP_PROP_POS_FRAMES,i)
            ok,img=video.read()
            assert ok and img.std()>5,i
        video.release()
        subprocess.run([cmd[0],'-v','error','-xerror','-threads','4','-i',str(target),'-f','null','-'],
                       check=True,timeout=400)
        print(total,'frames',sz,'duration',total/30,target.stat().st_size,'bytes')
        os.replace(target,CACHE/'Shibuya.mp4')
        (CACHE/'shots.json').write_text(json.dumps(chapters,indent=2,ensure_ascii=False),encoding='utf8')


if __name__=='__main__':
    parser=argparse.ArgumentParser()
    parser.add_argument('folders',nargs='+',type=Path)
    parser.add_argument('--check',action='store_true')
    parser.add_argument('--encode',action='store_true')
    options=parser.parse_args()
    selected=collect(options.folders)
    if options.check or not options.encode:inspect(selected)
    if options.encode:encode(selected)
