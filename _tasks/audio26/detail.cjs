// AU-26 take 2. Override selected events after events.cjs. All layers generated at 44.1 kHz.
const {Mix,osc,hz,R}=require('./render.cjs')
const {fs,scratch}=require('./inventory.cjs')
const rows=require('./source.json')
const changes=[]
function render(names,fn){
 for(const name of names.split(' ')){
  const matches=rows.filter(r=>r.name===name)
  if(matches.length!==1)throw Error(name)
  const row=matches[0], m=new Mix(row.secs,false,'academy2/'+row.p)
  const db=fn(m,name)
  m.finish(row,db)
  changes.push(row.p)
 }
}
// Free decay of struck bars, thin steel or glass. Excite partials individually.
function ring(m,t,f,g,d,ratios=[1,2.73,4.79,6.63],hard=.48){
 ratios.forEach((k,j)=>{
  if(f*k>14600)return
  let amp=g*(j?hard/(j**1.19):1),freq=f*k*(.998+.004*m.r()),dur=d/(1+.36*j)
  m.add(t,dur,0,(s,x)=>amp*osc(freq*s)*Math.min(1,s/.0014,(1-x)*12)*Math.exp(-5.2*x))
 })
}
function flecks(m,t,d,n,g,f){
 for(let j=0;j<n;j++){
  let x=m.r()**1.7, a=t+d*x, k=.55+.9*m.r(),v=g*(1-x*.73)*(.6+.4*m.r())
  m.noise(a,.009+.034*m.r(),v*2.1,600*k,4100*k,5,.0004,.53)
  ring(m,a,f*k,v*.61,.03+.065*m.r())
 }
}
// A short air pressure wave. Pitch settles quickly, preserving an audible second harmonic on phones.
function body(m,t,d,g,start,end,k){
 let phase=0
 m.add(t,d,0,(s,x)=>{
  phase+=(end+(start-end)*Math.exp(-s/k))/R
  let w=osc(phase)+.29*osc(phase*2.01)+.12*osc(phase*3.02)
  return g*Math.tanh(1.21*w)*Math.exp(-4.85*x)*Math.min(1,s/.0019,(1-x)*18)
 })
}
function arc(m,t,d,g,a,b){
 let ph=0,y=0
 m.add(t,d,0,(s,x)=>{
  let env=Math.sin(Math.PI*x**.71)**2
  ph+=(a+(b-a)*x)/R
  y+=.014*(2*m.r()-1-y)
  return g*env*(osc(ph)*(.45+2*y)+.11*osc(2.01*ph))
 })
 m.noise(t,d,g*4.3,220,1670,3.6,d*.31,.24)
 m.noise(t+.11*d,d*.65,g*.9,1500,5800,3.5,d*.17,.31)
}
render('punch punch_02 punch_03 punch_heavy hit hit_02 hit_03 hit_heavy hit_crit hurt thud', (m,n)=>{
 const fist=n.startsWith('punch'), h=/heavy|crit/.test(n), k=n.endsWith('02')?1.14:n.endsWith('03')?.9:1
 const low=n==='thud'||n==='hurt'
 const f=(fist?88:123)*k*(h?.74:1)
 body(m,.001,h?.315:.151,.84,f*(fist?3.7:4.5),f*.87,.011)
 m.noise(0,h?.12:.074,2.9,190*k,1420*k,5,.00042,.28)
 m.noise(.001,.022,low?.21:.98,1850,7200,4,.00035,.65)
 m.noise(.009,.061,1.7,485,2230,5,.00063,.4)
 ring(m,.004,353*k,.25,.052,[1,1.51,2.05,3.6],.72)
 if(fist||low){
  m.noise(.014,.084,1.38,135,680,5,.002,.24)
  flecks(m,.003,.025,5,.23,620)
 }else{
  ring(m,.006,1320*k,.18,.115,[1,1.47,2.16,3.73])
  flecks(m,.006,.056,6,.155,2100)
 }
 if(h){
  m.noise(.028,.325,2.4,100,1060,5,.009,.22)
  flecks(m,.032,.19,11,.19,760)
  m.room(.093,false)
 }
 if(n==='hit_crit')ring(m,.025,1760,.24,.34,[1,1.5,2.042])
 return low?-15.7:h?-13.2:fist?-13.4:-14.3
})
render('swing swing_02 swing_03 swing_heavy whoosh_fist dodge warp fist_sonic_dash sword_qi sword_sea_fire', (m,n)=>{
 const fist=n==='whoosh_fist', blade=n.startsWith('sword'),quick=n==='sword_sea_fire'
 const k=n.endsWith('02')?1.18:n.endsWith('03')?.82:1
 let d=fist?.134:quick?.1:n==='swing_heavy'?.265:n==='fist_sonic_dash'?.31:.178/k
 arc(m,0,d,1,(fist?265:blade?1030:465)*k,(fist?50:blade?190:88)*k)
 m.noise(.012,d*.8,1.4,830,4210,2.6,d*.26,.2)
 if(!fist&&!n.startsWith('dodge')){
  arc(m,.022,d*.62,.37,blade?2290:1420,blade?650:360)
  m.noise(.032,d,.44,3200,8000,3,d*.19,.6)
 }
 if(n==='fist_sonic_dash'||n==='warp'){
  body(m,.021,.22,.63,281,58,.017)
  m.noise(.042,m.d*.81,1.6,160,1500,5,.017,.1)
  m.room(.15,false)
 }
 return quick?-17.4:n.startsWith('swing')?-16.4:-15.6
})
render('slam fist_boom quake cut_burst rock_break guard_break fist_clap',(m,n)=>{
 const g=n==='slam'||n==='quake'||n==='rock_break',steel=n==='cut_burst'||n==='guard_break'
 // The punch already carries the leading attack. Follow it with the blast's pressure tail.
 const t=n==='fist_boom'?.038:n==='slam'?.017:.005
 m.noise(.0005,.056,.74,630,4350,5,.001,.4)
 body(m,t,.47,.9,g?183:265,g?51:65,.025)
 m.noise(t,.55,3.6,98,1320,5,.004,.18)
 m.noise(t+.023,m.d*.89,2.9,62,516,4,.044,.31)
 m.noise(t+.009,.11,1.22,520,2820,6,.001,.33)
 flecks(m,t+.007,.32,g?49:21,.225,steel?1790:590)
 if(steel)for(let f of [815,1209,2484])ring(m,t+.003,f,.139,.43)
 if(n==='fist_clap')arc(m,0,.37,.24,600,93)
 if(g)for(let i=0;i<6;i++)m.noise(.108+i*.056,.146,1.1-i*.12,117,749,5,.004,.32)
 m.room(.135,false)
 return n==='fist_boom'?-15.6:n==='slam'?-14.9:-14.1
})
render('blade_cut blade_draw sheath sword_sea_stick sword_qi_end block clash fj_cut fj_block fj_clash fj_clash_big fj_parry sword_cleave sword_counter', (m,n)=>{
 let short=/stick|blade_cut|fj_cut/.test(n), draw=/blade_draw|sheath/.test(n)
 let f=(short?1660:draw?1175:809)*(.88+m.r()*.23)
 m.noise(0,.016,1.4,1390,6800,4,.00042,.71)
 m.noise(.002,short?.076:.14,2,390,3160,4,.001,.4)
 ring(m,.003,f,.31,short?.107:m.d*.78,[1,1.509,2.74,4.31])
 ring(m,.01,f*1.033,.162,short?.086:m.d*.63,[1,1.48,2.5])
 if(draw){
  arc(m,0,.19,.35,n==='sheath'?1300:451,n==='sheath'?380:1671)
  m.noise(.01,.24,.6,1800,7170,3,.027,.52)
  if(n==='sheath')body(m,.115,.142,.46,545,129,.009)
 }else{
  body(m,.001,short?.085:.23,.44,530,short?171:97,.0046)
  flecks(m,.008,short?.052:.156,short?5:14,.156,2270)
 }
 if(!short)m.room(.112,false)
 return short?-16.7:-14.6
})
render('sword_array skill_sword sword_sea_call perfect ice_form ice_shatter frost_wave ice_spike fist_charge', (m,n)=>{
 const ice=n.startsWith('ice')||n==='frost_wave', sh=n==='ice_shatter', hand=n==='fist_charge'
 const d=m.d,k=ice?1.27:hand?.25:1
 m.noise(0,d*.77,1.31,260,2240,3.1,.031,1.87)
 arc(m,0,Math.min(.26,d),.48,186*k,690*k)
 if(sh){
  m.noise(.001,.101,1.38,1380,6200,5,.0009,.33)
  flecks(m,.007,.33,41,.27,1950)
  body(m,.011,.21,.53,355,107,.013)
 }else{
  for(let i=0;i<7;i++){
   let t=i*.043*(d<1?.73:1),f=k*[440,660,881,1176,1318,1760,2217][i]
   ring(m,t,f,.22-i*.015,d*.56,[1,1.501,2.042,3.61])
   m.noise(t,.08,.36,2100,6010,4,.006,.5)
  }
  if(d>=1.0)arc(m,.21,d*.69,.18,278*k,902*k)
 }
 m.room(.19,false)
 return n==='perfect'||sh?-16.4:-15.5
})
// Common UI timbre. Microscopic detent plus a damped tuned key, two sizes.
function key(m,t,f,g,d=.085){
 m.noise(t,.012,g*.85,1040,5640,5,.00028,.61)
 m.noise(t+.004,.021,g*.79,540,2500,5,.0006,.42)
 body(m,t,.045,g*.37,845,290,.0041)
 ring(m,t+.002,f,g*.38,d,[1,2.03,3.83,5.4],.35)
}
function bell(m,t,f,g,d){
 ring(m,t,f,g,d,[1,2.001,3.008,4.13],.36)
 ring(m,t+.002,f*1.005,g*.32,d*.97,[1,2.51,3.83],.48)
 m.noise(t,.039,.26*g,1700,7900,5,.001,.46)
}
const keys={ui_click:77,ui_confirm:81,ui_back:69,ui_tab:74,ui_count:82,ui_toast:86,ui_deny:59,ui_popup:79,ui_equip:76,ui_unequip:67,ui_slot_in:79,ui_slot_out:72,ui_buy:81,ui_page_close:67,ui_page_open:74,button:78,reel_tick:85,reel_slow:79,lock_on:88,skill_ready:86}
render(Object.keys(keys).join(' '),(m,n)=>{
 const f=hz(keys[n]),d=m.d
 key(m,0,f,1,Math.min(d,.124))
 if(/equip|slot|deny|buy|page|confirm|popup|ready/.test(n)){
  let down=/unequip|out|close|deny/.test(n)
  const t=d*.22
  bell(m,t,f*(down?.75:1.499),n==='ui_deny'?.19:.24,d*.86)
  if(n==='ui_buy')bell(m,.124,2*f,.215,.264)
  if(/page|slot/.test(n))arc(m,.003,d*.63,.109,down?541:250,down?152:638)
  if(n==='ui_deny')key(m,.072,f*.95,.66,.098)
 }
 return /reel|count/.test(n)?-20.5:/tab|click|button/.test(n)?-16.7:-16.3
})
render('card_flip page_flip page_riffle ui_veil_in ui_veil_out', (m,n)=>{
 const veil=n.startsWith('ui'),flip=n==='card_flip', c=n==='page_riffle'?7:1,d=m.d/c
 for(let i=0;i<c;i++){
  let t=i*d
  arc(m,t,d*.73,.37,veil&&n.endsWith('in')?130:496,veil&&n.endsWith('in')?651:114)
  m.noise(t,d*.54,.75,1040,5650,3,d*.16,.31)
  if(!veil){
   flecks(m,t+.014,d*.48,10,.088,850)
   key(m,t+d*.43,flip?966:685,.53)
  }
 }
 m.room(.109,false)
 return -17.2
})
render('loot_drop loot_common loot_rare loot_legend loot_burst pickup xp_absorb chest',(m,n)=>{
 const drop=n==='loot_drop',burst=n==='loot_burst'||n==='chest'
 if(drop||burst){
  const c=burst?6:1
  for(let i=0;i<c;i++){
   let t=i*.038+m.r()*.004
   key(m,t,645+m.r()*180,.81,.054)
   body(m,t,.113,.57,456,142,.007)
   flecks(m,t+.003,.089,7,.185,1280)
  }
  if(burst)arc(m,0,.39,.32,180,581)
  return drop?-18.3:-15.3
 }
 const notes={loot_common:[81],loot_rare:[81,88],loot_legend:[81,88,93,97],pickup:[76,81],xp_absorb:[88]}[n]
 key(m,0,hz(notes[0])*.5,.498,.079)
 for(let i=0;i<notes.length;i++){
  const t=[.002,.062,.131,.229][i]
  bell(m,t,hz(notes[i]),.45-i*.053,Math.min(m.d-t,.415+i*.106))
 }
 if(n==='loot_legend'){
  m.noise(0,.74,.194,1200,6500,3,.074,1.25)
  for(let i=0;i<9;i++)bell(m,.23+i*.043,hz([93,97,100][i%3])*2,.038,.21)
 }
 m.room(.123,false)
 return -15.3
})
render('reveal_build reveal_0 reveal_1 reveal_2 reveal_3 reveal_4', (m,n)=>{
 if(n==='reveal_build'){
  // The reveal animation retriggers the build cue at increasing speed.
  arc(m,0,.24,.44,196,393)
  m.noise(.015,.52,.52,751,4500,5,.05,1.7)
  bell(m,.018,587,.158,.36)
  bell(m,.063,880,.068,.62)
  m.room(.11,false)
  return -19.4
 }
 const tier=Number(n.at(-1)),d=m.d
 body(m,0,.41,.7,197,73,.019)
 m.noise(0,d*.74,.89,300,3816,4,.012,.42)
 let chord=[62,69,76,78,81,88,90]
 for(let i=0;i<3+tier;i++){
  let t=.01+.059*i
  bell(m,t,hz(chord[i]),.37-i*.025,Math.min(d-t,d*.78))
  if(tier>=2)bell(m,t+.157,hz(chord[i])*.5,.138,Math.min(d*.86,1.4))
 }
 if(tier>=3)for(let j=0;j<17;j++)bell(m,.397+j*.049,hz(chord[j%7]+12),.068*(1-j/22),.65)
 m.room(.238,false)
 return -15-tier*.4
})
console.log('Rendered',changes.length)
fs.writeFileSync(scratch+'pass2/detail.json',JSON.stringify(changes,null,1)+'\n')
