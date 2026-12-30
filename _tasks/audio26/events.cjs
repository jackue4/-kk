const {Mix,osc,hz,R}=require('./render.cjs')
const {fs,root}=require('./inventory.cjs')
const peak=JSON.parse(fs.readFileSync(root+'scripts/sfx.gd','utf8').match(/const FIN_PEAK := (\{[^}]+\})/)[1])
const motifs={
 ui_click:[74],button:[77],ui_count:[76],ui_back:[74,67],ui_tab:[79,83],ui_buy:[71,76,83,88],
 ui_confirm:[74,81],ui_deny:[58,54],ui_enhance:[59,66,71,74,81],ui_equip:[62,69,74],
 ui_lesson_done:[62,66,69,73,74,81],ui_page_close:[71,62],ui_page_open:[66,71,78],
 ui_popup:[71,83],ui_slot_in:[72,79],ui_slot_out:[79,72],ui_step_done:[66,69,76],
 ui_toast:[74,78],ui_unequip:[74,69,62],ui_unlock:[57,64,71,73,76],ui_veil_in:[57,64,69],ui_veil_out:[69,64,57],
 loot_common:[79,86],loot_drop:[86,79],loot_rare:[79,86,90],loot_legend:[67,74,79,86,90,93],
 pickup:[74,81,85],xp_absorb:[76,88],loot_burst:[69,76,81,85],heal:[67,71,74,83],chest:[57,64,71,76,81],
 ascend:[59,66,71,78,83],levelup:[62,66,69,74,78],realm_up:[50,57,62,66,69,74,81,86],
 skill_ready:[78,81],ult_ready:[62,69,78],lock_on:[86,86],kill:[59,71],duel_count:[69],duel_found:[69,76,81],
 duel_start:[57,64,69,76],duel_win:[62,69,73,74,81],defeat:[62,57,53,50],result_lose:[65,64,60,57,50],
 result_win:[57,64,69,73,76,81],respawn:[57,61,64,71,76],horn:[50,57,62,69],zone_safe:[66,73,78],
 zone_danger:[66,60,66],vault_alarm:[74,67,74,67,74,67],fj_warn:[78,72,78],hub_gate_locked:[64,58],
 hub_npc_pop:[71,78],hub_ring_on:[57,64,76],tier:[64,71,76],
 fly_empty:[64,61,57],inh_eat:[59,66,71,74],inh_end:[74,71,66,59],fuse:[52,59,64,68,71,78,83],awaken:[50,57,62,69,74,78],
 reel_slow:[75],reel_tick:[82],dissolve_tink:[87,94]
}
function bake(row){
 const {p,name:n,secs:d}=row,m=new Mix(d,false,p),r=m.r
 const veh=p.includes('vehicle/'),has=re=>re.test(n),j=1+(r()-.5)*.22
 const tone=m.note.bind(m),noise=m.noise.bind(m)
 let db=-11.65,room=.08
 function crack(at,g=1,lower=710){
  noise(at,.045,g*1.65,lower,7600,5,.0004,.44)
  tone(at,.052,1650*j,g*.21,410*j,6,.0003,.46)
 }
 function ring(at,len,f,g,glass=false){
  let ratios=glass?[1,1.48,2.23,3.61,4.14]:[1,1.372,2.741,3.777,5.41,6.812]
  ratios.forEach((v,i)=>{if(v*f<13000)tone(at,len,f*v,g/(1+i*.83),f*v*(.995+r()*.01),3+i,.0012,.045)})
 }
 function grit(at,len,num,g,bright=false){
  for(let i=0;i<num;i++){
   const s=at+len*r()**1.8,a=(1-(s-at)/len)*g*(.32+.68*r()),f=bright?1180+r()*3150:98+r()*340
   noise(s,.019+.105*r(),a*1.8,bright?1800:170,bright?8400:2400,5,.0008,.58)
   tone(s,.04+r()*.16,f,a*.27,f*(bright?.999:.73),5,.0007,.15)
  }
 }
 function impact(at,g=1,size=1,punch=false){
  let len=Math.min(d-at,.33*size),f=82*j/Math.sqrt(size)
  tone(at,len*.65,f*3.8,g*.79,f,6,.0017,.32)
  tone(at+.012,len,f*1.5,g*.62,f*.63,4,.004,.19)
  crack(at,g*(punch?.57:1.13),punch?280:980)
  noise(at+.003,len,g*2.9,88,punch?930:2220,5,.001,.36)
  noise(at+.014,.088,g*1.3,270,4700,4,.0015,.54)
  if(!punch)ring(at+.002,len*.71,535*j,g*.107)
 }
 function rush(at,len,g=1,high=1){
  noise(at,len,g*2.5,90,1150*high,1.8,.32*len,2.15)
  noise(at+len*.11,len*.81,g*.74,900,5900,2.4,len*.21,.28)
  tone(at,len,98*j*high,g*.19,305*j*high,3,.19*len,.16)
 }
 function boom(at,len,g=1){
  impact(at,g,1.85)
  noise(at,len,g*4.2,36,475,4,.006,.39)
  noise(at,len*.81,g*.98,300,2350,6,.003,.3)
  tone(at,len,115*j,g*.64,33,4.7,.008,.34)
  grit(at,len*.8,Math.ceil(21*len),g*.55)
 }
 function charge(at,len,g=1){
  m.add(at,len,0,(t,x)=>{
   const p=t*(72*j+x*101+x*x*137)
   return g*(.12+.88*x*x)*Math.min(1,t/.008,(1-x)*26)*(.55+.32*osc((5+10*x)*t))*(osc(p)+.36*osc(2.01*p)+.18*osc(4*p))
  })
  noise(at,len,g,105,1780,.1,len*.95,2.6)
 }
 function melody(notes,span=.48,vol=.58){
  let step=d*span/Math.max(1,notes.length-1)
  notes.forEach((v,i)=>{
   let s=i*step,f=hz(v),len=Math.min(d-s,step*3+.068)
   tone(s,len,f*1.012,vol,f,4,.002,.11)
   tone(s,len*.66,f*2.001,vol*.21,f*2,5,.0012,.16)
   if(d>.8)tone(s,len,f/2,vol*.45,f/2,4,.007,.25)
  })
 }
 if(veh&&n==='horn'){
  for(let f of [345,437,521])tone(0,d,f*.94,.41,f,1.1,.014,.68)
 }else if(motifs[n]||has(/^reveal_\d/)){
  const tier=has(/^reveal_\d/)?+n.at(-1):-1
  let notes=tier>=0?[59,66,71,74,78,83,90].slice(0,tier+3):motifs[n]
  if(has(/^(ui_|button|reel|lock|skill_ready)/)){
   crack(0,.35,1120);tone(0,Math.min(.083,d),690*j,.43,221,5,.001,.16)
   if(has(/page|veil/))rush(0,d,.58)
   if(has(/equip|slot/))crack(.042,.68)
   db=has(/reel|count/)?-15:-12.8;room=.04
  }else if(has(/loot|pickup|chest/)){
   ring(0,d*.42,873*j,.22,true);crack(0,.35)
   if(has(/chest|burst/))grit(0,d*.46,11,.59,true)
   if(has(/legend/))rush(0,d*.53,.61)
  }else if(d>=1.1||tier>=0){
   impact(0,.46,1.22,true);rush(0,d*.6,.43);room=.22
   if(!has(/lose|defeat/))grit(.02,d*.82,21,.29,true)
   if(tier>=3||has(/realm|win|awaken/))for(let mul of [1,1.5,2])tone(.21,d-.21,hz(notes[0])*mul,.19,undefined,2,.092)
  }
  melody(notes,d<.3?.32:.5)
 }else if(has(/step_|^thud$|^jump$/)){
  let soft=has(/soft/),jump=n==='jump'
  tone(0,d,196*j,.46,77*j,5,.002,.18)
  noise(0,d,2.4,85,soft?720:1540,5,.001,.72)
  noise(.027,d*.72,soft?.98:.48,670,4100,4,.004,.35)
  if(!soft)crack(.006,.2)
  if(jump)rush(0,d,.95)
  db=-13.6;room=0
 }else if(has(/^(hit|punch|thud|bump|hurt|fly_bump|fist_clap|shift|pop|pg_snap)/)){
  let big=has(/heavy|crit|clap|snap/)
  impact(0,1,big?1.76:.78+j*.19,has(/punch|hurt|bump/))
  if(big){noise(.014,d,2.6,67,465,4,.005);crack(.037,.83)}
  if(has(/crit|snap/)){ring(.01,d,980,.25,true);grit(0,d,14,.41,true)}
  if(n==='shift')impact(.079,.54,.46,true)
 }else if(has(/^(swing|dodge|whoosh|blade|sheath|sword_|fj_cut|cut_burst|skill_sword|swap_|boss_.*(arrow|sweep|claw|tail|whip)|pg_tense)/)){
  let sword=has(/blade|sword|sheath|cut|claw|tense/),hard=has(/cut|stick|counter|burst|cleave|claw/)
  rush(0,Math.min(.56,d),1,has(/heavy|fist|tail/)?.56:1.19*j)
  if(sword){
   let f=has(/draw|swap|call/)?422:738
   ring(.005,d,f*j,.23);tone(0,d,has(/sheath/)?920:310,.25,has(/sheath/)?220:1060,4,.004,.13)
  }
  if(hard)impact(.016,.78,1.2)
  if(d>.7)for(let i=1;i<6;i++){
   let s=i*d*.114
   rush(s,d*.32,.43,1+i*.18);ring(s,d*.25,560+i*141,.17)
  }
 }else if(has(/block|clash|parry|perfect|shield_up|guard_break|chain|brk_metal/)){
  impact(0,.78,.91);ring(0,d,has(/perfect|parry/)?1090:624*j,.66)
  grit(.01,d*.62,12,.64,true)
  if(has(/perfect|parry/))tone(.02,d,492,.44,988,3,.02,.07)
 }else if(has(/^(brk_|rock_break|ice_|shatter|chip|frost|fist_frost|boss_.*(core_break|spikes|pillar|tower_fall))/)){
  let glass=has(/ice|glass|shatter|frost|core/)
  if(glass){ring(0,d,1420*j,.41,true);noise(0,d,.85,1200,8100,4,.002,.29)}
  else if(d>.8)boom(0,d,.88)
  else impact(0,.78,.68,true)
  grit(0,d,Math.ceil(d*82),1.2,glass)
  if(has(/collapse|tower_fall/))for(let i=1;i<=5;i++)boom(i*.13*d,d*.34,.72-i*.07)
 }else if(has(/^yl_|^pg_(box|harp|click|hum|drone)/)){
  if(has(/^yl/)){
   ring(0,d,has(/ring/)?1244:has(/toll/)?523:207,.78);room=.32
  }else if(has(/box|harp/)){
   let box=has(/box/),seq=box?[76,79,83,86,84,83,78,75,71,74,78,79,83,81,78,75]:[52,55,59,64,67,71,76,79,83,88,91,95]
   for(let k=0;k<(box?36:12);k++){
    let at=box?k*.342:k*.12
    ring(at,box?1.04:1.66,hz(seq[has(/dn/)?11-k:k%seq.length]),.41,true)
    crack(at,.09)
   }
   db=-16;room=.26
 }else if(has(/click/)){crack(0);ring(.01,d,1450,.36)}
  else{for(let f of [55,82,110.4,116,165.3,223])tone(0,d,f,.3,f*.95,1.7,.12,.3);db=-18}
 }else if(has(/^(page_|card_flip)/)){
  for(let i=0;i<(has(/riffle/)?8:1);i++){
   let at=i*.086
   noise(at,.18,1,440,6900,3,.028,.36);crack(at+.042,.32)
   tone(at,.21,392,.16,174,4,.007)
  }
 }else if(has(/^(mob_|boss_.*(roar|die|arrive|spawn|stagger))/)){
  let f=({bat:739,beast:106,crystal:390,gel:269,giant:66,human:147,mech:186,shell:132,void:95,elite:88,cg:54,sf:77,td:69})[n.split('_')[1]]||75
  let die=has(/die/),mech=has(/mech|crystal|cg/),attack=has(/attack|shot/)
  if(has(/^boss/))boom(0,d,.64)
  if(attack)rush(0,d,.83)
  let ph=0
  m.add(0,d,0,(t,x)=>{
   ph+=f*j*(1+.21*osc(3*x)+.08*osc(32*t))*(die?1.34-.87*x:1+.39*osc(.5*x))/R
   let a=Math.min(1,t/.014,(1-x)*3)*(.81+.17*osc(t*(mech?17:11)))
   return a*(osc(ph+.19*osc(ph*(mech?2.72:1.53)))+.36*osc(2*ph)+.18*osc(3.1*ph)+.17*osc(ph*5.8))
  })
  noise(0,d,1.9,112,mech?3800:1390,2,.028,.5)
  if(mech)ring(0,d,781*j,.36)
  if(has(/gel/))for(let i=0;i<4;i++)tone(i*.09,.12,178+i*51,.86,820,4)
  if(die)grit(.05,d*.87,29,.61,mech)
  db=-13.6
 }else{
  special(n,m,{tone,noise,ring,impact,crack,charge,grit,boom,rush,j})
 }
 if(room&&d>.16)m.room(room,false)
 m.finish(row,db)
}

function special(n,m,fx){
 const {tone,noise,ring,impact,crack,charge,grit,boom,rush,j}=fx,d=m.d,r=m.r
 const has=re=>re.test(n),id=n.slice(4,-4)
 if(n==='brawl_gather'){
  for(let i=0;i<4;i++){
   const at=[0,.18,.35,.56][i]
   rush(at,.42,.56,1+i*.26)
   tone(at,.4,145+i*32,.39,392+i*80,3,.016,.22)
   impact(at+.12,.64,.83,true)
  }
  ring(.73,.45,740,.12,true)
 }else if(has(/^inh_.*_(fin|sig)$/)){
  const fin=n.endsWith('fin'),at=fin?peak[id]:.012,len=d-at,idx=Object.keys(peak).indexOf(id)
  if(idx<0)throw Error(n)
  const f=hz(42+(idx*7)%26)
  if(fin){
   charge(0,at,.47)
   for(let i=0;i<5;i++)tone(at*i*.16,at*.24,f*(1+i*.5),.078,undefined,3,.009)
   boom(at,len,1.42)
  }else{impact(at,.65,.95);rush(0,.63,.92,j)}
  if(has(/leishen|benlei|zidian|pilidan/)){
   for(let k=0;k<18;k++){
    let s=at+len*.63*r()**2
    crack(s,.67);tone(s,.089,1300*r()+220,.21,54,5,.001,.61)
   }
  }else if(has(/feipu|liuli|yinhun|jinmang|tianyu|hongxian|yinsi/)){
   for(let i=0;i<6;i++)ring(at+i*.049,len*.65,f*(2+i*.5),.21,true)
   grit(at,len*.72,27,.37,true)
  }else if(has(/fozhang|zhenyue|hualong|rongyan|lihuo|chiji/)){
   for(let i=0;i<4;i++)impact(at+len*i*.142,.65-i*.092,1.22,true)
   noise(at,len,1.77,114,1640,3,.017,.48)
  }else if(has(/xukong|baiyou|youzhang|zhuying/)){
   for(let i=0;i<4;i++)tone(at,len,f*(i+1),.33,f*.42,3,.014,.57)
   noise(at,len,1.2,370,4700,4,.011,.24)
  }else{
   for(let i=0;i<6;i++){
    rush(at+i*len*.095,len*.34,.55,.65+.21*i)
    tone(at+i*len*.095,len*.43,f*(1+i*.5),.22,f*(1.27+i*.5),3,.008)
   }
  }
 }else if(has(/reveal_build|charge|gather|inhale|sun_rise|dissolve_form/)){
  charge(0,d);grit(0,d,26,.25,true)
 }else if(has(/^start$/)){
  impact(0,.58,1.2,true)
  for(let k=1;k<7;k++)tone(.06,d*.94,29*k,1/k,109*k,1.2,.17,.42)
  noise(0,d,2,87,1110,2,.08)
 }else if(has(/portal|warp|glitch|extract_|hub_gate_enter|scan|blink|dissolve/)){
  rush(0,d,.89,j);tone(0,d,671*j,.27,136,3,.018,.22)
  let count=has(/glitch/)?31:11
  for(let i=0;i<count;i++){
   let at=d*i*.81/count,f=has(/glitch/)?r()*1420+220:220*2**(i/5)
   tone(at,d*.187,f,.24,f*j,4,.004,.33)
   if(has(/glitch|burn/))crack(at,.43)
  }
 }else if(has(/fly_|fist_rush|sonic|air_burst|blowoff|nitro_on|boss_.*(wing|feather|dive|flyby|leap)/)&&!has(/smash|land/)){
  let dive=has(/dive|brake|blowoff/)
  rush(0,d,1.2,dive?.73:1.39)
  tone(0,d,dive?438:76,.27,dive?61:294,3,.01,.41)
  if(has(/sonic|burst|takeoff|ignite|nitro/))boom(0,d,.7)
  if(has(/wing|feather/))for(let i=0;i<4;i++)noise(i*d*.15,d*.38,.8,440,3950,2,.01,.5)
 }else if(has(/^(elem_|mag_|boss_sf_.*|boss_td_(laser|fire)|fist_beam|thunder)/)){
  let f=hz(44+Math.floor(r()*27))
  rush(0,d,.82,j)
  if(has(/fire|flame|earth|thunder|burst|storm|giant/)){
   boom(0,d,.82);grit(.018,d*.92,37,.88)
  }else if(has(/bolt|laser|beam|hit|cast$|shot/)&&!has(/petal|ghost|water|thread|light|void|wind/)){
   for(let k=1;k<=3;k++)tone(0,d,f*k*3,.44/k,f*.36,4,.001,.46)
   crack(0);noise(0,d,.93,430,4200,3,.006,.3)
  }else if(has(/water|venom|wood|petal/)){
   for(let k=0;k<24;k++){
    let s=d*r()*.74,ff=f*(.79+3*r())
    tone(s,d*.23,ff,.21,ff*1.93,4,.004)
   }
   noise(0,d,1.4,520,4400,2,.009,.39)
  }else{
   for(let k=1;k<5;k++)tone(0,d,k*f,.32/k,f*k*(has(/void|ghost/)?.49:1.69),3,.009,.25)
   ring(0,d,f*3,.16,true)
  }
 }else{
  boom(0,d,1)
  if(has(/ult|execute|meteor|hammer|fist|fall|quake|crash/)){
   impact(d*.094,.65,1.48);ring(.014,d,246*j,.21);grit(0,d*.65,26,.45,true)
  }
 }
}
for(let row of require('./source.json')){
 if(row.p.includes('/bgm/')||row.p.includes('sfx/')&&row.p.endsWith('.ogg')||/^(eng_|air_(?!burst)|skid$|wind$|scrape$|nitro$)/.test(row.name))continue
 if(!process.argv[2]||process.argv[2]===row.name)bake(row)
}

