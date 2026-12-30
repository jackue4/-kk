// Measure actual stereo PCM. Ranges use movie frames [from,to).
const {scratch,convert,fs}=require('./inventory.cjs'),dir=scratch+'pass2/'
const db=x=>+(20*Math.log10(x)).toFixed(2)
const results=[]
for(const movie of process.argv.slice(2)){
 const log=fs.readFileSync(dir+movie+'.console','utf8')
 const offset=Number(log.match(/\[shotcue\] (\d+) drop/)?.[1]||667)-667
 const ranges={sword:[[138,270],[190,205],[230,263]],fist:[[183,249],[544,600]],ui:[[50,138],[182,577],[665+offset,810+offset]]}[movie.replace(/\d*[AB]$/,'')]
 const raw=convert(['-i',dir+movie+'.avi','-vn','-ac','2','-ar','48000','-f','s16le','pipe:1'])
 let a=new Int16Array(raw.buffer,raw.byteOffset,raw.length/2)
 for(const [start,end] of [[0,Math.floor(a.length/3200)],...ranges]){
  let max=0,sq=0,clips=0,at=-1,n=0,rms=0,frame=0
  for(let i=start*3200;i<Math.min(a.length,3200*end);i++){
   let s=Math.abs(a[i])/32768
   max=Math.max(s,max);if(s>=32767/32768)clips++
   sq+=s*s;n++;frame+=s*s
   if(n%3200===0){if(frame>rms){rms=frame;at=Math.floor(i/3200)}frame=0}
  }
  results.push({movie,start,end,peak:db(max),rms:db(Math.sqrt(sq/n)),maxFrame:db(Math.sqrt(rms/3200)),at,clips})
 }
}
console.table(results)
fs.writeFileSync(dir+'meter'+process.argv[2].slice(-1)+'.json',JSON.stringify(results,null,2)+'\n')
