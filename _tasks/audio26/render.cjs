// Offline synthesis. Time in seconds, frequencies in Hz. No source audio is sampled.
const {fs,stage,scratch,file,convert}=require('./inventory.cjs')
const R=44100,T=2*Math.PI, sin=x=>Math.sin(T*x), hz=n=>440*2**((n-69)/12)
const table=Float64Array.from({length:65536},(_,i)=>sin(i/65536))
const osc=x=>table[(x*65536)&65535]
function random(str){
 let s=312897; for(let c of str)s=Math.imul(s^c.charCodeAt(0),16777619)
 return ()=>((s=Math.imul(s,1664525)+1013904223|0)>>>0)/4294967296
}
class Mix{
 constructor(seconds,stereo,name){
  this.n=Math.round(seconds*R); this.d=this.n/R; this.r=random(name)
  this.l=new Float32Array(this.n); this.b=stereo?new Float32Array(this.n):null
 }
 add(start,dur,pan,fn,wrap=false){
  let k=Math.round(start*R), n=Math.round(dur*R),len=this.n
  if(!wrap)n=Math.min(n,len-k)
  if(k<0)k+=len
  let l=this.l,b=this.b,a=b?Math.sqrt(1-pan):1,c=Math.sqrt(1+pan)
  for(let i=0;i<n;i++){
   let x=fn(i/R,i/n,i),j=k+i
   if(j>=len)j%=len
   l[j]+=x*a;if(b)b[j]+=x*c
  }
 }
 // Pitch sweep, resonant overtones, and shaped envelope
 note(at,d,f,g,end=f,decay=4,a=.002,bright=.18,pan=0,wrap=false){
  if(d<=0)return
  let k=.18*d, ph=0
  this.add(at,d,pan,(t,x)=>{
   ph+=(end+(f-end)*Math.exp(-t/k))/R
   return g*Math.min(1,t/a,(1-x)*24)*Math.exp(-decay*x)*(osc(ph)+bright*osc(ph*2.004)+.11*osc(3*ph))
  },wrap)
 }
 // Cascaded low/high pass. Modulation moves the noise band without pitch artifacts.
 noise(at,d,g,lo,hi,decay=3,attack=.002,sweep=1,pan=0,wrap=false){
  let h=0,l=0,v=0,w=0,r=this.r
  this.add(at,d,pan,(t,x)=>{
   let m=1+(sweep-1)*x,k=Math.min(.93,hi*.000128*m),q=Math.min(.91,lo*.000128*m)
   h+=k*(r()*2-1-h);v+=k*(h-v);l+=q*(v-l);w+=q*(l-w)
   return (v-w)*g*Math.min(1,t/attack,(1-x)*16)*Math.exp(-decay*x)
  },wrap)
 }
 // Feed the delay tails back across the bar line.
 room(amount,wrap){
  for(let [track,ms] of [[this.l,[71,179,289,413]],[this.b,[89,157,266,389]]]){
   if(!track)continue
   let src=track.slice(),v=amount
   for(let t of ms){
    let lag=Math.floor(R*t/1000),z=0
    for(let i=wrap?0:lag;i<this.n;i++){
     z+=.31*(src[i<lag?i+this.n-lag:i-lag]-z)
     track[i]+=z*v
    }
    v*=-.66
   }
  }
 }
 finish(row,db,loop=false){
  const ch=this.b?2:1,n=this.n,pcm=new Float32Array(n*ch)
  let peak=0,power=0,count=0,max=0,total=0
  for(let i=0;i<n;i++){
   let env=loop?1:Math.min(1,(n-1-i)/Math.min(650,n*.1),i/16)
   for(let j=0;j<ch;j++){
    let a=(j?this.b:this.l)[i]*env
    pcm[i*ch+j]=a;peak=Math.max(peak,Math.abs(a));power+=a*a;total+=a*a;count++
   }
   if(i%2205===2204||n<2205&&i===n-1){max=Math.max(max,power/count);power=0;count=0}
  }
  if(!(max>0&&Number.isFinite(peak)))throw Error(row.p)
  let gain=Math.min(10**(db/20)/Math.sqrt(ch===2?total/pcm.length:max),1.65/peak)
  for(let i=0;i<pcm.length;i++)pcm[i]=.80*Math.tanh(pcm[i]*gain/.80)
  const target=file(stage+row.p),master=file(scratch+'masters/'+row.p+'.wav')
  let enc=row.p.endsWith('.mp3')?['-c:a','libmp3lame','-b:a',ch===2?'192k':'128k']:row.p.endsWith('.ogg')?['-c:a','libvorbis','-q:a','5']:['-c:a','pcm_s16le']
  convert(['-y','-f','f32le','-ar','44100','-ac',String(ch),'-i','pipe:0','-c:a','pcm_s24le',master,...enc,target],Buffer.from(pcm.buffer))
 }
}
module.exports={Mix,R,sin,hz,osc,random}

