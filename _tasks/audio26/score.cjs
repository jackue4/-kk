// Timeline uses scale degrees in the parent major key (0 = I, 5 = vi).
// A/B sections, bridges and turnarounds are scored separately. Tail sends wrap.
const {Mix,R,hz,osc}=require('./render.cjs')
const songs={
 // tonic, bars, chords, lead phrases (eighth notes, dot holds and dash rests), rhythm
 hub:[62,40,'34155024 30142514 31502044','245.7.65 4.2.1.-2 024.54.2 1..-0.12 457.9.87 5.42.4.- 245.4.21 0...-012',0],
 hub_night:[60,32,'34155024 30142514 31502044','245.7.65 4.2.1.-2 024.54.2 1..-0.12 457.9.87 5.42.4.- 245.4.21 0...-012',1],
 explore:[65,48,'53241304 50362431 23543514','5.-.24.5 7...65.- 4.-2.0.1 2...-4.2 0.-.24.5 9..7.5.4 2.1.0..- 1...-214',2],
 gacha:[63,20,'30251344 32513024 0534','7...4..- 2..1.0.- 5..7.9.. 8..4...- 2...5..7 9...8..- 7..5..4. 1...2..-',3],
 duel:[64,44,'55345402 35143024 5524','5.5-7.85 9.8-75-4 5.2-4.57 4...-212 55-79.87 5.2.1.21 024.57.4 2..-1.24',4],
 battle:[63,52,'53450234 35142455 23345524','5.245.78 9..87.54 7.421.24 5..4.2.4 5.7.9.87 5..24.57 879.7.54 2..-4.21',5],
 boss_city:[60,56,'55315232 53120342 53523512','5...5.62 3..2.0.- 1..0.15. 2...-162 5..56.97 8..6.32. 1..6.52. 3...2..-',6],
 boss_dragon:[62,88,'53543524 30543452 11324552','52.45.79 8.7.52.4 57.89.75 4.212.45 79.87.54 5.2.4.57 9..87.54 2..4.215',7]
}
function score(row){
 const key=row.name,[tonic,bars,chart,theme,style]=songs[key]
 const m=new Mix(row.secs,true,key),beat=m.d/(4*bars),r=m.r
 const minor=style>=4,night=style===1,space=style===3,heavy=style>=5
 const chords=chart.split(' '),phrases=theme.split(' ')
 const midi=i=>tonic+[0,2,4,5,7,9,11][(i%7+7)%7]+Math.floor(i/7)*12
 function voice(type,t,d,n,g,pan){
  const f=hz(n),len=d*beat,tail=[.36,.08,.31,.16,.28,.12,.09][type]
  const atk=[.19,.005,.004,.009,.014,.003,.038][type]
  const det=1+(r()-.5)*.003,mod=type===2?(night?1:2.2):.5
  let ph=0
  m.add(t*beat,len+tail,pan,(s,x)=>{
   let e=Math.min(1,s/atk,Math.max(0,(len+tail-s)/tail)),p=s*f,v=0
   switch(type){
    case 0: v=.45*osc(p)+.26*osc(p*1.004)+.23*osc(p*.997)+.12*osc(2*p+.06*osc(.6*s));break
    case 1: v=osc(p+.065*osc(2*p))+.32*osc(p*2)+.17*osc(p*3);e*=.65+.35*Math.exp(-9*s);break
    case 2: v=osc(p+mod*.12*Math.exp(-s*8)*osc(2.003*p))+.27*osc(2.002*p)+.12*osc(4*p);e*=Math.exp(-s*(space?2.2:4.2));break
    case 3: {
     // Pick transient, driven fifths and a low-passed cabinet.
     let q=p+.011*osc(s*4.2),grit=Math.exp(-s*20)
     let a=osc(q)+.71*osc(1.5*q*det)+.36*osc(2*q)+.24*osc(3*q)+.14*osc(4.5*q)+grit*.32*osc(7.04*q)
     ph+=.43*(Math.tanh(4.4*a)-ph);v=ph+.11*osc(5*q)
     e*=.54+.46*grit;break
    }
    case 4: ph+=f/R*(1+.004*osc(5.6*s)*Math.min(1,s*3));v=osc(ph)+.36*osc(ph*det)+.23*osc(2*ph)+.1*osc(3*ph);e*=.71+.29*Math.exp(-s*7);break
    case 5: v=osc(p+.15*osc(3*p)*Math.exp(-s*17))+.24*osc(2*p)+.19*osc(p*3);e*=Math.exp(-s*8);break
    case 6: v=osc(p)+.45*osc(p*1.006)+.35*osc(p*2.002)+.22*osc(3*p)+.15*osc(4*p);break
   }
   return g*e*v
  },true)
 }
 function drums(t,kind,g){
   let s=t*beat
   if(kind==='K'){
    if(heavy)m.note(s,.16,332,g*.56,82,5,.0005,.54,0,true)
    m.note(s,.31,171,g,night?61:48,5,.001,.28,0,true)
    m.noise(s,.032,g*.52,1300,7000,6,.0003,.4,0,true)
   }else if(kind==='S'){
    m.note(s,.19,324,.55*g,179,5,.0008,.3,0,true)
    for(let i=0;i<3;i++)m.noise(s+i*.009,i===2?.21:.026,g*(i===2?1.08:.76),950,night?4400:8200,4,.0006,.77,.08-i*.07,true)
   }else{
    let open=kind==='O',crash=kind==='C'
    m.noise(s,crash?1.95:open?.29:.083,g,night?2700:4900,11000,4,.001,.88,crash?-.45:.34,true)
   }
 }
 for(let bar=0;bar<bars;bar++){
  let t=bar*4,j=bar%8,section=bar>>3,last=bar>=bars-4
  let bridge=section%4===2&&!last, chorus=section%2===1||last
  let deg=Number(chords[bridge?2:chorus?1:0][j]??chords[0][j])
  let bass=midi(deg)-24
  if(bass<34)bass+=12
  const root=midi(deg)-(deg>=4?12:0),chord=[root,root+midi(deg+2)-midi(deg),root+7,root+midi(deg+6)-midi(deg)]
  if(minor&&deg===2)chord[1]++
  if(style===6&&deg===1)chord[0]--
  let breakdown=bridge&&j<4, drop=(j===7||bar===bars-1)
  let drive=space?.23:night?.55:breakdown?.48:chorus?1:.82
  for(let i=0;i<4;i++){
    let n=chord[i]+(i===0&&style===6?-12:0)
    voice(0,t,4.04,n,(minor?.085:.12)*(i===3?.68:1),[-.45,.6,-.73,.38][i])
    if(!minor&&(!bridge||night)){
      for(let off of (space?[0]:style===2?[0,1.75,3.5]:[0,1.5,2.75]))
       voice(2,t+off+i*.014,night?1.5:.85,n,.087+(i===3?.026:0),.24-i*.14)
    }
    if(heavy&&(chorus||bridge)&&i<3)voice(6,t+.04*i,3.86,n+12,.049,-.5+i*.51)
  }
  let groove=minor?[0,.75,1.5,2,2.5,3.25,3.5]:style===2?[0,.75,1.75,2.5,3.5]:night?[0,1.56,2.5]:[0,1.5,2,2.75,3.5]
  if(space||breakdown)groove=[0,2.5]
  for(let [i,off] of groove.entries()){
   let dur=(groove[i+1]??4)-off
   let n=bass+((i===2&&j%2===1)?7:i>0&&off===3.5?12:0)
   voice(1,t+off,dur*.84,n,space?.13:.32,0)
   if(minor&&!breakdown){
    for(let side of [-1,1])voice(3,t+off+.005*side,dur*(chorus?.83:.57),n+(heavy?0:12)+side*.055,heavy?.197:.137,side*.78)
   }
  }
  if(style===6 || (style===7&&chorus)){
    for(let h of [0,2.5]){
     let low=bass-(bass>41?12:0)
     voice(6,t+h,1.18,low+12,.19,.06)
     voice(6,t+h,1.28,low+19,.12,-.35)
     m.note((t+h)*beat,.81,129,.44,38,4,.002,.45,.05,true)
    }
  }
  if(!space||bar>=4&&bar<16){
   let kicks=breakdown?[0]:[[0,1.5,2.5],[0,1.65,2.5],[0,1.5,2,3.5],[0,2],[0,1,2,3],[0,.75,1.5,2,2.75],[0,.5,1.75,2.5],[0,.5,1.5,2,2.5,3.5]][style]
   for(let off of kicks)drums(t+off,'K',drive*.81)
   for(let off of (style===6||breakdown?[2]:[1,3]))drums(t+off,'S',drive*(heavy?.52:.424))
   for(let i=0;i<8;i++)drums(t+i*.5+(i%2&&night?.085:0),i===5&&chorus?'O':'H',drive*(i%2?.29:.14)*(.86+r()*.25))
   if(drop&&!night&&!space)for(let i=1;i<4;i++)drums(t+3+i*.25,'S',drive*(.12+.084*i))
   if(!j&&!night)drums(t,'C',.48*drive)
  }
  let arp=style===2?[0,2,1,3,2,1,0,2]:heavy?[0,0,2,1,0,3,1,2]:[0,1,2,3,2,1,3,2]
  if(chorus||space||style===2||heavy)for(let i=0;i<8;i++){
   if((space||night)&&i%2===1)continue
   voice(heavy?6:5,t+.5*i,heavy?.29:.49,chord[arp[(i+section)%8]]+12,heavy?.075:.078,i%2?-.5:.44)
  }
  let phrase=phrases[(j+(chorus?4:0))%8]
  if(!breakdown&&(!space||j%2===0)&&(style!==2||j<5||chorus))for(let i=0;i<8;i++){
    if(!/\d/.test(phrase[i]))continue
    let di=+phrase[i],hold=1
    while(phrase[i+hold]==='.')hold++
    let n=midi(di)+(style===6?-12:0)
    let at=t+.5*i+(night&&i%2?.078:0),vol=(space?.108:night?.147:.164)*(i%2?.84:1)
    voice(night||space||(!minor&&!chorus)?2:4,at,.46*hold,n,vol,-.09)
    voice(2,at+.75,.36*hold,n,.23*vol,.55)
    if(chorus&&minor)voice(6,at,.43*hold,n-12,.095,.26)
  }
  if(drop){
   m.noise((t+1)*beat,beat*3,.23*drive,380,5100,0,beat*3,1.35,-.2,true)
   if(heavy)for(let k=0;k<3;k++)m.note((t+3+k*.3)*beat,.27,204-29*k,.39,88-11*k,4,.002,.22,k*.35-.35,true)
  }
 }
 m.room(space?.32:night?.2:.114,true)
 m.finish(row,minor?-15.7:space?-18.2:-16.5,true)
 console.log(key,Math.round(60/beat),'bpm',row.secs)
}
for(let row of require('./source.json'))if(songs[row.name]&&row.p.includes('/bgm/'))score(row)

