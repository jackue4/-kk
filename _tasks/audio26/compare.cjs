// Cut synchronized, un-normalized A/B from Godot 30 fps / 48 kHz captures.
const {stage,scratch,fs,convert}=require('./inventory.cjs')
const dir=scratch+'pass2/',test=process.argv.includes('--test')
const items=[
 ['sword',134,284,'剑术连段','出刀 / 连续命中 / 落剑'],
 ['sword',500,577,'无量剑海','密集落剑 / 爆发收尾'],
 ['fist',180,249,'拳套普攻','三次轻击 / 蓄力重击'],
 ['fist',536,606,'突进连拳','八连击 / 爆破尾音'],
 ['ui',44,139,'界面操作','打开 / 切换 / 返回'],
 ['ui',490,584,'卡片揭晓','翻面 / 品质提示'],
 ['ui',659,813,'掉落与拾取','落地 / 普通 / 稀有 / 传说']
]
const log=(n)=>fs.readFileSync(dir+n+'.console','utf8')
function marker(n,re){
 const result=log(n).match(re)
 if(!result)throw Error('Missing event in '+n+' '+re)
 return Number(result[1])
}
const clips=[]
let total=0
for(const [i,[file,start,end,label,note]] of items.entries()){
 for(const take of ['A','B']){
  if(test&&(i||take==='B'))continue
  // Anchor cuts to real cues. Scene loading and the card animation can vary between runs.
  const name=file==='ui'&&take==='B'?'ui2B':file+take
  let offset=0
  if(i===1)offset=marker(name,/\[cue\] (\d+) sword_sea_call /)-408
  if(i===5)offset=marker(name,/\[shotcue\] (\d+) end result/)-578
  if(i===6)offset=marker(name,/\[shotcue\] (\d+) drop/)-667
  const src=dir+name+'.avi',duration=test?1:(end-start)/30
  const path=dir+(test?'sample':('clip'+i+take))+'.mkv'
  let accent=take==='A'?'0xfac780':'0x7ef2d2'
  const draw=(x,y,s,c,txt)=>"drawtext=fontfile='C\\:/Windows/Fonts/msyhbd.ttc':fontsize="+s+":fontcolor="+c+":x="+x+":y="+y+":text='"+txt+"'"
  const style=['scale=1152:648:in_range=full:out_range=tv','format=yuv420p','pad=1152:720:0:0:0x101728',
   'drawbox=x=0:y=648:w=8:h=72:color='+accent+':t=fill',draw(26,667,28,accent,take==='A'?'A   第一版':'B   第二版'),
   draw(225,667,28,'white',label),draw(437,671,21,'0xbacbe1',note),draw(1000,672,19,'0x8ba9ca','0'+(i+1)+'  /  07')].join(',')
  convert(['-y','-threads','2','-ss',String((start+offset)/30),'-t',String(duration),'-i',src,'-vf',style,
   '-af','afade=t=in:d=0.008,afade=t=out:st='+(duration-.025)+':d=0.025','-c:v','libx264','-preset','veryfast','-threads','3','-crf','19','-c:a','pcm_s16le',path])
  clips.push("file '"+path.split('/').at(-1)+"'")
  console.log(path,duration)
  total+=duration
 }
}
if(test){
 convert(['-y','-i',dir+'sample.mkv','-frames:v','1','-q:v','2',dir+'style.jpg'])
}else{
 fs.writeFileSync(dir+'clips.txt',clips.join('\n')+'\n')
 convert(['-y','-f','concat','-safe','1','-i',dir+'clips.txt','-c:v','copy','-c:a','aac','-b:a','224k','-movflags','+faststart',stage+'Academy-AB.mp4'])
 console.log('Expected duration',total)
}
