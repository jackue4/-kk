const {stage,fs,scratch}=require('./inventory.cjs')
const source=fs.readFileSync('docs/音频需求/2026-12-15-超能学院音频需求文档.md','utf8').split('## 六、')[0]
const labels={}
for(const line of source.split('\n')){
 if(!line.startsWith('|'))continue
 let cells=line.split('|').slice(1,-1).map(v=>v.replaceAll(String.fromCharCode(96),'').trim())
 if(/^inh_.*_sig$/.test(cells[2])){
  labels[cells[2]]=cells[0]+' · 起手';labels[cells[4]]=cells[0]+' · 终结'
 }else if(/^[a-z_0-9]+$/.test(cells[0]))labels[cells[0]]=/秒/.test(cells[3])?cells[2]:cells[1]
}
Object.assign(labels,{hub:'学院白天',hub_night:'学院夜晚',duel:'擂台与乱斗',battle:'交战',gacha:'抽卡与图鉴',explore:'都市探索',boss_city:'涩谷巨像',boss_dragon:'铁塔火龙'})
const categories=[['背景音乐',/\/bgm\//],['载具飞行',/\/vehicle\/|\/fly_/],['界面抽卡',/\/ui_|audio\/inherit\//],['场景环境',/\/amb_|\/hub_/],['搜刮奖励',/\/(search_|pickup|loot_|chest|extract_|xp_|levelup|realm_|result_)/],['首领怪物',/\/(boss_|mob_|pg_)/],['传承',/\/(inh_|yl_)/],['战斗与其他',/./]]
// Embed only the 90 first takes for instant A/B. The assets folder stays a clean v2 bank.
const history={}
const prev=scratch+'pass2/'
if(fs.existsSync(prev+'detail.json'))for(let p of JSON.parse(fs.readFileSync(prev+'detail.json'))){
 const ext=p.split('.').pop(), mime={ogg:'ogg',mp3:'mpeg',wav:'wav'}[ext]
 history[p]='data:audio/'+mime+';base64,'+fs.readFileSync(prev+'before/'+p).toString('base64')
}
const rows=require('./source.json').map(({name,p,secs})=>[categories.find(x=>x[1].test(p))[0],p,labels[name]||name,secs])
const html='<!doctype html><html lang="zh"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>超能学院 · 声音库</title>'
const template=fs.readFileSync(__dirname+'/listen.tpl','utf8')
fs.writeFileSync(stage+'Listen.html',html+template.replace('PREV_JSON',()=>JSON.stringify(history)).replace('ROWS_JSON',JSON.stringify(rows).replaceAll('<','\\u003c')))

