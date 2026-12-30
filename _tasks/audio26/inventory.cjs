const fs = require('node:fs'), path = require('node:path'), cp = require('node:child_process')
process.chdir(path.resolve(__dirname,'../../..'))
const root='游戏源码/', scratch='artifacts/audio26/', stage='美术资源/06_音频/学院混音/'
const ff=process.env.FFMPEG || 'C:/Program Files/eggitor/bin/ffmpeg.exe'
function file(p){fs.mkdirSync(path.dirname(p),{recursive:true});return p}
function convert(args,input){return cp.execFileSync(ff,['-v','error','-nostdin', ...args],{input,maxBuffer:96000000,windowsHide:true})}
function read(p,ch=1){let b=convert(['-i',p,'-f','f32le','-ar','44100','-ac',String(ch),'pipe:1']);return new Float32Array(b.buffer,b.byteOffset,b.length/4)}
// 清单和美术备份沿用原曲名，仅在读写工程文件时转到独立内容包。
const packed = ['battle','boss_city','boss_dragon','duel','explore','gacha']
const bgmPaths = new Map(packed.map(k=>['assets/audio/bgm/'+k+'.mp3','content/common_bgm_'+k+'/audio/'+k+'.mp3']))
function projectFile(p){return root+(bgmPaths.get(p)||p)}
function scan(){return fs.readdirSync(root+'assets',{recursive:true}).filter(x=>/\.(mp3|wav|ogg)$/i.test(x)).map(x=>'assets/'+x.replaceAll('\\','/')).concat([...bgmPaths.keys()].filter(p=>fs.existsSync(projectFile(p)))).sort()}
if (require.main===module){
 const all=scan()
 if(all.length!==406)throw Error('Check inventory: '+all.length)
 let rows=[]
 for(let p of all){
  let src=projectFile(p),bak=file(scratch+'original/'+p)
  if(!fs.existsSync(bak))fs.copyFileSync(src,bak,fs.constants.COPYFILE_EXCL)
  let secs=read(bak).length/44100
  rows.push({p,name:path.parse(p).name,secs:+secs.toFixed(4),bytes:fs.statSync(bak).size})
 }
 fs.writeFileSync(__dirname+'/source.json',JSON.stringify(rows,null,1)+'\n')
 console.log(rows.length,rows.reduce((a,b)=>a+b.bytes,0))
}
module.exports={fs,path,root,scratch,stage,file,convert,read,scan,projectFile}

