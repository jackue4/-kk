// Local listening cut. This is a montage of the new files, not a gameplay capture.
const {stage,fs,read,convert}=require('./inventory.cjs')
let rate=44100,samples=new Float32Array(rate*2*48)
function overlay(path,t,len,amp=1,off=0,music=false){
 let src=read(stage+'assets/audio/'+path,2),start=Math.round(t*rate),from=Math.round(off*rate)
 let count=Math.min(Math.round(len*rate),src.length/2-from,samples.length/2-start)
 for(let i=0;i<count;i++)for(let c=0;c<2;c++){
  let fade=music?Math.min(1,i/12000,(count-i)/23500):Math.min(1,(count-1-i)/650)
  samples[(start+i)*2+c]+=amp*fade*src[(from+i)*2+c]
 }
}
for(let [key,t,d,v,offset] of [['hub',0,6.5,.42,0],['hub_night',6,5,.46,12],['gacha',10.5,5.5,.4,3],['explore',15.5,7,.4,20],['duel',22,5,.4,14],['battle',26.5,7,.4,15],['boss_city',33,6,.41,16],['boss_dragon',38.5,9.5,.44,28]])overlay('bgm/'+key+'.mp3',t,d,v,offset,true)
for(let [at,n,v=.47,d=4] of [
 [1,'ui_click'],[1.43,'ui_tab'],[1.83,'ui_confirm'],[2.6,'ui_page_open'],[3.35,'ui_equip'],[4.2,'ui_back'],[5.16,'hub_gate_enter'],
 [7,'step_hard',.33],[7.36,'step_hard_02',.33],[7.72,'step_hard_03',.33],[8.6,'pickup'],[9.42,'loot_rare'],
 [11,'inherit/card_flip.ogg'],[11.43,'inherit/reel_tick.ogg'],[11.57,'inherit/reel_tick.ogg'],[11.76,'inherit/reel_slow.ogg'],[12.1,'inherit/reveal_build.ogg',.38],[13.45,'inherit/reveal_4.ogg',.47],
 [16.3,'vehicle/start.wav'],[17.5,'vehicle/eng_meteor_mid.wav',.31],[18.26,'vehicle/shift.wav'],[18.37,'vehicle/eng_meteor_high.wav',.29],[19.1,'vehicle/nitro_on.wav'],[20,'fly_takeoff'],[20.62,'vehicle/air_jet.wav',.38,1.3],
 [22.38,'duel_start'],[23.52,'swing'],[23.66,'hit'],[23.92,'swing_02'],[24.05,'hit_02'],[24.32,'punch'],[24.71,'punch_heavy'],[25.33,'block'],[25.83,'perfect'],
 [27.1,'blade_draw'],[27.84,'sword_array'],[28.61,'sword_sea_fire'],[28.8,'sword_sea_stick'],[29.2,'ice_shatter'],[30.1,'mag_thunder'],[31.05,'inh_leishen_zeus_fin'],[32.05,'brk_glass',.35],
 [33.44,'boss_cg_roar',.36],[35.6,'boss_cg_step'],[36.51,'boss_cg_hammer'],[36.8,'brk_collapse',.27],
 [39.1,'boss_td_wing'],[40.03,'boss_td_roar_short'],[41.2,'inh_fozhang_fin'],[42.5,'hit_crit'],[43.4,'chest'],[44.3,'loot_common'],[44.6,'loot_rare'],[45.2,'loot_legend'],[46.05,'result_win']
])overlay(n.includes('/')?n:'sfx/'+n+'.mp3',at,d,v)
for(let i=0;i<samples.length;i++)samples[i]=.88*Math.tanh(samples[i]*1.33)
convert(['-y','-f','f32le','-ar','44100','-ac','2','-i','pipe:0','-b:a','192k',stage+'Academy-Mix.mp3'],Buffer.from(samples.buffer))

