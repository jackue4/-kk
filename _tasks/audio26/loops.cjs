const {Mix,R,osc}=require('./render.cjs')
const engines={meteor:[4,1800,4600,8400],cat:[2,1700,4200,7200],wild:[3,900,2200,3900],wolf:[4,1100,2900,5200]}
function bake(row){
 const {name:n,secs:d}=row,m=new Mix(d,false,n),r=m.r,has=s=>n.includes(s)
 // Periodic modulations and pitched layers. Overlap a preroll of filtered wind at the seam.
 const periodic=f=>Math.round(f*m.d)/m.d
 function bed(g,lo,hi,rate=2,depth=.33){
  const pad=.18,h=new Mix(d+pad,false,n+'-'+hi)
  h.noise(0,d+pad,g,lo,hi,0,.001,1)
  let cut=h.n-m.n
  for(let i=0;i<m.n;i++){
   let u=i/m.n,q=Math.min(1,i/cut),a=h.l[i+cut],b=h.l[i]
   m.l[i]+=(q===1?a:q*a+(1-q)*b)*(1+depth*(.63*osc(rate*u)+.37*osc(3*u)))
  }
 }
 function hum(f,g,v=1,mod=0,am=.19){
  f=periodic(f)
  m.add(0,d,0,(t,x)=>g*(1+am*osc(v*x))*osc(t*f+mod*osc(x*(v+1))))
 }
 function ping(at,len,f,g,to=f,decay=4){m.note(at,len,f,g,to,decay,.005,.14,0,true)}
 function puff(at,len,g,lo,hi){m.noise(at,len,g,lo,hi,4,.009,1,0,true)}
 let db=-16
 if(has('eng_')){
  let [,model,b]=n.split('_'),e=engines[model],factor=['low','mid','high'].indexOf(b)
  let f=periodic(e[factor+1]/60*e[0]),hp=[.8,1,1.24][factor]
  for(let k=1;k<=10;k++){
   let amp=(k===1?1:k===2?.65:1/k**.95)*(model==='cat'&&k%2?.74:1)
   hum(f*k,amp,3,.035*k,.036)
  }
  hum(f/2,model==='wild'?.8:.33,2,.07)
  hum(f*1.5,model==='wolf'?.5:.15,2,.023)
  if(model==='meteor')hum(f*2.47,.16,5,.03)
  bed(1.2*hp,40,1100+factor*780,9,.17)
  bed(.46,1400,4800,11,.2)
  db=-13.8
 }else if(has('amb_')){
  let city=/nyc|tokyo|shibuya|sf/.test(n),night=has('night')
  bed(1.7,42,475,4,.46);bed(.26,290,2410,7,.37);bed(.047,2250,8000,13)
  db=-21
  if(city){
   for(let j=0;j<6;j++){
    let s=j*4+r()*2, f=89+70*r()
    m.noise(s,4.4,1,230,1400,1.3,1.82,.43,0,true)
    m.note(s,3.6,f*1.4,.042,f*.66,1.2,1.45,.4,0,true)
   }
   if(has('sf')){
    for(let i=0;i<5;i++)m.noise(i*5,5.4,1.35,165,1580,1.9,2.2,.76,0,true)
    ping(7,2.4,116,.06);ping(7.04,2.45,174,.044)
   }else if(has('shibuya')){
    for(let k=0;k<6;k++)ping(6+k*.67,.28,k%2?792:990,.016)
   }else if(has('nyc')){
    for(let at of [3.1,3.52,17.1])for(let f of [329,414])ping(at,.39,f,.028)
   }else{hum(94,.043,7,.2);hum(139,.025,3,.7);bed(.36,55,950,8,.9)}
  }else if(has('hub')){
   for(let i=0;i<(night?24:9);i++){
    let at=r()*d,f=night?3570+r()*50:1500+r()*980
    for(let k=0;k<3;k++)ping(at+k*(night?.06:.128),night?.055:.16,f,(night?.01:.022)*r(),night?f:f*(k%2?.73:1.22))
   }
   if(!night)for(let i=0;i<16;i++)puff(3+.41*i,.14,.12,310,1700)
  }else if(has('brawl')){
   for(let i=0;i<32;i++)m.noise(r()*d,4,.12,480,1200+r()*800,1,1.6,1.4,0,true)
  }else{hum(147,.062,6,.07);hum(221,.034,3,.14)}
 }else if(has('low_hp')){
  for(let i of [0,1]){ping(i,.3,113,.88,47);ping(i+.19,.26,94,.62,51);puff(i,.18,.63,50,370)}
 }else if(has('search_')){
  let id=['junk','safe','med','pod','vault'].findIndex(has)
  bed(.55,120,1200)
  for(let i=0;i<8+id*2;i++){
   let s=i*d/(8+id*2)
   puff(s,.07+r()*.1,.9,660,id===2?7100:3750)
   ping(s,.12,[415,880,1510,243,570][id]*(i%4===0?1.5:1),.18,330+id*119)
  }
  if(id>=3)hum(89,.08,6,.52,.55)
 }else if(/fly_|wind|nitro|scrape|skid|air_|fire|breath/.test(n)){
  let jet=has('jet')||has('nitro')||has('burn'),fire=has('fire')||has('breath')
  bed(2.4,54,jet?1270:600,5,.29);bed(jet?.58:.22,670,5000,7,.3)
  if(fire||has('burn'))for(let k=0;k<54;k++)puff(d*r(),.068,.55,150,4100)
  if(has('rotor')){
   let f=periodic(22)
   m.add(0,d,0,t=>.48*(.52+.48*osc(f*t))**4*(osc(4*f*t)+.61*osc(7*f*t)))
  }else if(has('sword')){hum(219,.12,4,.34);hum(329,.087,2,.12);hum(439,.04,5,.12)}
  else if(has('kite')){hum(132,.087,7,.51);bed(.4,300,2700,19,.75)}
  else if(jet){hum(133,.105,3,.3);hum(has('jet')?837:426,.054,5,.8)}
  else if(has('skid')){hum(827,.26,13,2.6,.46);hum(918,.17,23,3.1);bed(.66,930,5200)}
  else if(has('scrape')){for(let k=0;k<58;k++)puff(d*r(),.09,1.3,860,7800);hum(382,.095,31,1.2)}
 }else{
  const f=({boss_cg_ult_loop:46,boss_td_hole_loop:37,duel_match_loop:220,elem_bolt_loop:110,elem_ghost_loop:155,extract_loop:294,hub_core_loop:98,hub_gate_loop:147,hub_warp_loop:73,mag_field_loop:165,sword_shield_loop:196})[n]
  if(!f)throw Error(n)
  bed(.62,80,1220,4,.7);hum(f,.18,3,.28);hum(1.5*f,.083,2,.32);hum(2.005*f,.08,5,.16)
  if(has('bolt'))for(let k=0;k<40;k++)puff(r()*d,.053,.72,730,8700)
  else if(has('boss')){bed(2,32,375,3,.76);hum(f*3.03,.16,11,.5)}
  else for(let j=0;j<6;j++)ping(j*d/6,.38,f*(j%2?3:2),has('extract')?.21:.06)
  db=-19
 }
 m.finish(row,db,true)
}
for(let row of require('./source.json')){
 if(row.p.includes('sfx/')&&row.p.endsWith('.ogg')||/^(eng_|air_(?!burst)|skid$|wind$|scrape$|nitro$)/.test(row.name))bake(row)
}

