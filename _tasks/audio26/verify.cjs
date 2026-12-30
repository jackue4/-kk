const {fs,root,stage,scratch,read,convert,file,scan}=require('./inventory.cjs')
const list=require('./source.json')
const timing=JSON.parse(fs.readFileSync(root+'scripts/sfx.gd','utf8').match(/const FIN_PEAK := (\{[^}]+\})/)[1])
let stats=[],bad=[],dups=new Map(),oldBytes=0,bytes=0
if(JSON.stringify(scan())!==JSON.stringify(list.map(x=>x.p)))throw Error('Source list changed')
const digest=p=>require('node:crypto').createHash('sha256').update(fs.readFileSync(p)).digest('hex')
for(let row of list.slice().reverse()){
 const {p,name,secs}=row,f=stage+p,orig=scratch+'original/'+p, music=p.includes('/bgm/'),ch=music?2:1
 let sha=digest(f)
 if(sha===digest(orig))throw Error('Old file '+p)
 if(dups.has(sha))bad.push([name,'duplicate',dups.get(sha)])
 dups.set(sha,name)
 const a=read(f,ch)
 let max=0,sq=0,rms=0,at=0,first=-1,avg=0
 for(let i=0;i<a.length;i++){
  let v=a[i]
  if(first<0&&Math.abs(v)>.002)first=i
  max=Math.max(max,Math.abs(v));avg+=v*v;sq+=v*v
  if(i%(441*ch)===441*ch-1){if(sq>rms){rms=sq;at=Math.floor(i/(441*ch))*.01}sq=0}
 }
 const length=a.length/44100/ch,db=20*Math.log10(max),delay=first/44.1/ch
 if(!Number.isFinite(db)||db>-.98||db<-36||Math.abs(length-secs)>.028)bad.push([name,'level/time',db,length])
 let id=name.slice(4,-4),hit=name.endsWith('_fin')?Math.round((at-timing[id])*1000):null
 if(hit!==null&&Math.abs(hit)>50)bad.push([name,'impact offset ms',hit])
 bytes+=fs.statSync(f).size;oldBytes+=row.bytes
 stats.push({p,sha,seconds:length,db:+db.toFixed(2),rms:+(10*Math.log10(avg/a.length)).toFixed(2),delay:+delay.toFixed(2),hit,original:digest(orig)})
}
const report={bytes,oldBytes,count:stats.length,distinct:dups.size,bad,stats}
fs.writeFileSync(scratch+'verify.json',JSON.stringify(report,null,1))
console.log({bytes,oldBytes,count:stats.length,distinct:dups.size,bad,peak:Math.max(...stats.map(x=>x.db))})
if(bad.length)process.exitCode=1

